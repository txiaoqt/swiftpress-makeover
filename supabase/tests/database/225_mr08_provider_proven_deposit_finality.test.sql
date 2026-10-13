BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_225_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_225_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_225_branches,capacity_225_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_225_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 225 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 225 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_225_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_225_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_225_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000225099';
  END IF;
  INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,
      service_code,order_type,status,paper_size,quantity,total_pages,
      subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
    VALUES(v_submission,v_branch,v_customer,v_guest,p_service,p_type,
      CASE WHEN p_type='registered' THEN 'converted'::public.submission_status ELSE 'payment_pending'::public.submission_status END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      1,CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,10,'{}',now()-interval '1 hour');
  INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,
      guest_session_id,service_code,order_type,status,queue_lane,quantity,
      paper_size,total_pages,total_amount,customer_display_name_snapshot,
      service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,
      processing_started_at,ready_at)
    VALUES(v_order,'MR08-225-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 225 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_225_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000225099','authenticated','authenticated','customer@capacity-225.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000225099','Capacity 225 Customer','customer',true);
SELECT pg_temp.capacity_225_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_225_branches WHERE label='A');



SELECT pg_temp.capacity_225_branch('B');
SELECT pg_temp.capacity_225_order('A','confirmed','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.capacity_225_order('A','processing','book_binding','registered','standard','processing',2,now()-interval '1 minute');
SELECT pg_temp.capacity_225_order('A','ready','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_225_order('A','cash','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_225_order('A','counter','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_225_order('A','closure','book_binding','registered','standard','confirmed',3);
SELECT pg_temp.capacity_225_order('A','pending','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_225_order('A','unattached','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
CREATE TEMP TABLE ids225(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON ids225 TO authenticated,service_role;
ALTER TABLE public.payments DISABLE TRIGGER USER;
UPDATE public.order_submissions SET quantity=10,payment_arrangement='installments',calculation_snapshot=jsonb_build_object('locked_total_amount',total_amount::text)
 WHERE id IN(SELECT submission_id FROM public.orders WHERE id IN(SELECT order_id FROM capacity_225_orders));
UPDATE public.orders SET quantity=10 WHERE id IN(SELECT order_id FROM capacity_225_orders);
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key,paid_at,installment_kind,metadata)
 SELECT o.submission_id,o.id,o.branch_id,'gcash_online','successful',5,'paymongo','cs_225deposit'||f.label,'deposit225:'||f.label,now(),'deposit',
 jsonb_build_object('provider_api_version','v2','provider_payment_id','pay_225deposit'||f.label,'provider_event_id','evt_225'||f.label,'livemode',false,'verified_at',now())
 FROM capacity_225_orders f JOIN public.orders o ON o.id=f.order_id;
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key,installment_kind,metadata,failed_at)
 SELECT o.submission_id,o.id,o.branch_id,'gcash_online',CASE f.label WHEN 'pending' THEN 'failed'::public.payment_status ELSE 'pending'::public.payment_status END,5,'paymongo',CASE WHEN f.label='pending' THEN 'cs_225unresolved' ELSE NULL END,'unsafe225:'||f.label,'deposit','{}',CASE WHEN f.label='pending' THEN now() ELSE NULL END
 FROM capacity_225_orders f JOIN public.orders o ON o.id=f.order_id WHERE f.label IN('pending','unattached');
INSERT INTO ids225 SELECT f.label||'-submission',o.submission_id FROM capacity_225_orders f JOIN public.orders o ON o.id=f.order_id;
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_mr08_attempt_is_terminal(public.payments)','EXECUTE'),'browser cannot invoke finality helper');
SELECT ok(NOT has_function_privilege('service_role','public.swiftpress_mr08_attempt_is_terminal(public.payments)','EXECUTE'),'gateway has no new helper capability');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000225099","role":"authenticated"}',true);
SELECT ok(public.swiftpress_mr08_attempt_is_terminal(p),'canonical signed deposit is terminal without staff evidence') FROM public.payments p WHERE idempotency_key='deposit225:ready';
SELECT ok(NOT public.swiftpress_mr08_attempt_is_terminal(p),'actual unresolved attempt is not terminal') FROM public.payments p WHERE idempotency_key='unsafe225:pending';
SELECT ok(NOT public.swiftpress_mr08_attempt_is_terminal(p),'unattached checkout is not terminal') FROM public.payments p WHERE idempotency_key='unsafe225:unattached';
SELECT ok(NOT public.swiftpress_mr08_attempt_is_terminal(jsonb_populate_record(p,jsonb_build_object('metadata',p.metadata-'provider_event_id'))),'missing signed receipt evidence is not terminal') FROM public.payments p WHERE idempotency_key='deposit225:ready';
SELECT ok(NOT public.swiftpress_mr08_attempt_is_terminal(jsonb_populate_record(p,jsonb_build_object('amount',4.99))),'wrong quoted installment cannot prove finality') FROM public.payments p WHERE idempotency_key='deposit225:ready';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000225099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_mr08_order_financial_state((SELECT order_id FROM capacity_225_orders WHERE label='ready'))->>'unsafe_attempts')::boolean,false,'verified successful deposit no longer shows unsafe');
SELECT is((public.get_mr08_order_financial_state((SELECT order_id FROM capacity_225_orders WHERE label='ready'))->'attempts'->0->>'resolved')::boolean,true,'successful deposit uses the same terminal projection');
SELECT throws_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM ids225 WHERE label='confirmed-submission')),'55000','SwiftPress balance is not collectible','Confirmed still cannot initiate balance');
SELECT throws_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM ids225 WHERE label='processing-submission')),'55000','SwiftPress balance is not collectible','Processing still cannot initiate balance');
SELECT throws_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM ids225 WHERE label='pending-submission')),'55000','All earlier PayMongo attempts require documented noncollectible resolution','genuinely unresolved failed attempt still blocks');
SELECT throws_ok(format('SELECT public.get_or_create_registered_customer_paymongo_payment(%L)',(SELECT id FROM ids225 WHERE label='unattached-submission')),'55000','All earlier PayMongo attempts require documented noncollectible resolution','unattached attempt still blocks');
INSERT INTO ids225 SELECT 'balance',(public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM ids225 WHERE label='ready-submission'))->>'payment_id')::uuid;
SELECT is((public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM ids225 WHERE label='ready-submission'))->>'amount_centavos')::bigint,500::bigint,'separate balance checkout uses exact remainder');
SELECT is((public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM ids225 WHERE label='ready-submission'))->>'payment_id')::uuid,(SELECT id FROM ids225 WHERE label='balance'),'matching pending balance is reused');
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM ids225 WHERE label='balance'),'cs_225balance','https://checkout.paymongo.com/225balance'),'new distinct balance checkout attaches');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_225_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_225_orders WHERE label='ready'),'cash',gen_random_uuid()),'pending online balance permits legitimate counter collection');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_225_orders WHERE label='cash'),'cash',gen_random_uuid()),'Cash balance accepts proven deposit without fabricated evidence');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_225_orders WHERE label='counter'),'gcash_counter',gen_random_uuid()),'Counter GCash balance accepts proven deposit without fabricated evidence');
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_225_orders WHERE label='closure'),'Abandoned order'),'independent closure accepts proven deposit without fabricated evidence');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM ids225 WHERE label='balance'),'cs_225balance','pay_225balance','evt_225balance'),'late genuine online balance is accounted for after counter settlement');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM ids225 WHERE label='balance'),'cs_225balance','pay_225balance','evt_225repeat'),'same provider payment remains idempotent');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM ids225 WHERE label='balance'),'cs_225balance','pay_225extra','evt_225extra'),'distinct genuine funds remain exceptional');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE metadata->>'provider_payment_id'='pay_225balance'),1::bigint,'repeated provider confirmation retains exactly one actual provider receipt');
SELECT ok((SELECT exceptional_receipt FROM public.payments WHERE metadata->>'provider_payment_id'='pay_225extra'),'excess receipt preserved');
SELECT ok((SELECT exceptional_receipt FROM public.payments WHERE metadata->>'provider_payment_id'='pay_225balance'),'late provider balance remains exceptional, not another legitimate balance');
SELECT is((SELECT count(*) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_225_orders WHERE label='ready') AND status='successful' AND installment_kind='balance' AND NOT exceptional_receipt),1::bigint,'exactly one legitimate successful balance');
SELECT is((SELECT sum(amount) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_225_orders WHERE label='ready') AND status='successful' AND NOT exceptional_receipt),10::numeric,'legitimate settlement equals the locked order amount');
SELECT is((SELECT count(*) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_225_orders WHERE label='ready') AND status='successful'),4::bigint,'four distinct genuine receipts retained');
SELECT is((SELECT sum(amount) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_225_orders WHERE label='ready') AND status='successful'),20::numeric,'gross retains four distinct five-peso receipts: deposit, counter balance and two exceptional provider receipts');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id=(SELECT id FROM ids225 WHERE label='ready-submission')),1::bigint,'no additional canonical order');
SELECT is((SELECT count(*) FROM public.payments WHERE metadata ? 'noncollectible_resolution_reference' AND submission_id IN(SELECT id FROM ids225 WHERE label LIKE '%-submission')),0::bigint,'no fabricated manual resolution was inserted');
SELECT * FROM finish();
ROLLBACK;
