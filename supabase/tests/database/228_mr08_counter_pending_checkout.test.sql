BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_228_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_228_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_228_branches,capacity_228_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_228_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 228 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 228 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_228_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_228_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_228_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000228099';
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
      processing_started_at,ready_at,completed_at)
    VALUES(v_order,'MR08-228-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 228 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status IN ('ready_for_claiming','completed') THEN p_started+interval '1 second' END,
      CASE WHEN p_status='completed' THEN p_started+interval '2 seconds' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_228_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000228099','authenticated','authenticated','customer@capacity-228.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000228099','Capacity 228 Customer','customer',true);
SELECT pg_temp.capacity_228_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_228_branches WHERE label='A');



SELECT pg_temp.capacity_228_branch('B');
SELECT pg_temp.capacity_228_order('A','confirmed','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.capacity_228_order('A','processing','book_binding','registered','standard','processing',2,now()-interval '1 minute');
SELECT pg_temp.capacity_228_order('A','ready','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_228_order('A','cash','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_228_order('A','counter','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_228_order('A','closure','book_binding','registered','standard','confirmed',3);
SELECT pg_temp.capacity_228_order('A','pending','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_228_order('A','unattached','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_228_order('A','missing','book_binding','registered','standard','ready_for_claiming',NULL,now()-interval '1 minute');
SELECT pg_temp.capacity_228_order('A','completed','book_binding','registered','standard','completed',NULL,now()-interval '1 minute');
CREATE TEMP TABLE ids228(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON ids228 TO authenticated,service_role;
ALTER TABLE public.payments DISABLE TRIGGER USER;
UPDATE public.order_submissions SET quantity=10,payment_arrangement='installments',calculation_snapshot=jsonb_build_object('locked_total_amount',total_amount::text)
 WHERE id IN(SELECT submission_id FROM public.orders WHERE id IN(SELECT order_id FROM capacity_228_orders));
UPDATE public.orders SET quantity=10 WHERE id IN(SELECT order_id FROM capacity_228_orders);
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,provider,provider_reference,idempotency_key,paid_at,installment_kind,metadata)
 SELECT o.submission_id,o.id,o.branch_id,'gcash_online','successful',5,'paymongo','cs_228deposit'||f.label,'deposit228:'||f.label,now(),'deposit',
 jsonb_build_object('provider_api_version','v2','provider_payment_id','pay_228deposit'||f.label,'provider_event_id','evt_228'||f.label,'livemode',false,'verified_at',now())
 FROM capacity_228_orders f JOIN public.orders o ON o.id=f.order_id;
DELETE FROM public.payments WHERE idempotency_key='deposit228:missing';
INSERT INTO ids228 SELECT f.label||'-submission',o.submission_id FROM capacity_228_orders f JOIN public.orders o ON o.id=f.order_id;
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;

-- All fixtures are synthetic, rollback-only; production triggers are enabled for every action.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000228099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO ids228 SELECT 'ready-attempt',(public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM ids228 WHERE label='ready-submission'))->>'payment_id')::uuid;
SELECT public.attach_registered_customer_paymongo_checkout((SELECT id FROM ids228 WHERE label='ready-attempt'),'cs_228ready','https://checkout.paymongo.com/228ready');
INSERT INTO ids228 SELECT 'cash-attempt',(public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM ids228 WHERE label='cash-submission'))->>'payment_id')::uuid;
SELECT public.attach_registered_customer_paymongo_checkout((SELECT id FROM ids228 WHERE label='cash-attempt'),'cs_228cash','https://checkout.paymongo.com/228cash');
INSERT INTO ids228 SELECT 'counter-attempt',(public.get_or_create_registered_customer_paymongo_payment((SELECT id FROM ids228 WHERE label='counter-submission'))->>'payment_id')::uuid;
SELECT public.attach_registered_customer_paymongo_checkout((SELECT id FROM ids228 WHERE label='counter-attempt'),'cs_228counter','https://checkout.paymongo.com/228counter');
SELECT throws_ok(format('SELECT public.get_registered_customer_claim_token(%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash')),'P0002','SwiftPress claim token is unavailable','pending checkout cannot expose customer claim credentials');
SELECT is((public.get_mr08_order_financial_state((SELECT order_id FROM capacity_228_orders WHERE label='cash'))->>'paid_centavos')::bigint,500::bigint,'pending checkout has no legitimate balance credit');
SELECT ok(NOT (public.get_mr08_order_financial_state((SELECT order_id FROM capacity_228_orders WHERE label='cash'))->>'settled')::boolean,'pending checkout is unpaid');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'cash',gen_random_uuid()),'42501','SwiftPress balance collection requires the assigned active Branch Admin','customer cannot collect');
RESET ROLE;
INSERT INTO ids228 VALUES('cash-request',gen_random_uuid());
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_228_branches WHERE label='B'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'cash',gen_random_uuid()),'42501','SwiftPress balance collection requires the assigned active Branch Admin','wrong branch cannot collect');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_228_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='missing'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','missing cannot collect');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='confirmed'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','confirmed cannot collect');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='processing'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','processing cannot collect');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='completed'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','completed cannot collect');
SELECT lives_ok(format('SELECT public.close_mr08_order_with_reason(%L,%L,false)',(SELECT order_id FROM capacity_228_orders WHERE label='closure'),'Abandoned synthetic order'),'close fixture through protected path');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='closure'),'cash',gen_random_uuid()),'55000','SwiftPress further collection is blocked','closed cannot collect');
SELECT throws_ok(format('SELECT public.release_book_binding_order(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'unpaid-synthetic-token','pin_entry'),'55000','SwiftPress release requires a fully settled open order','pending checkout cannot bypass full-settlement release protection');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'cash',(SELECT id FROM ids228 WHERE label='cash-request')),'Cash succeeds with attached pending online balance');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='counter'),'gcash_counter',gen_random_uuid()),'Counter GCash succeeds with attached pending online balance');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='unattached'),'cash',gen_random_uuid()),'ordinary balance without online checkout succeeds');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'cash',(SELECT id FROM ids228 WHERE label='cash-request')),'same request retry is idempotent');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','distinct request cannot collect twice');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'gcash_counter',(SELECT id FROM ids228 WHERE label='cash-request')),'PT409','SwiftPress counter request differs from its receipt','same request cannot change method');
SELECT ok((public.get_mr08_order_financial_state((SELECT order_id FROM capacity_228_orders WHERE label='cash'))->>'settled')::boolean,'returned financial projection is settled');
SELECT ok((public.get_mr08_order_financial_state((SELECT order_id FROM capacity_228_orders WHERE label='cash'))->>'unsafe_attempts')::boolean,'pending provider evidence remains truthful after cash');
SELECT is((public.get_mr08_order_financial_state((SELECT order_id FROM capacity_228_orders WHERE label='ready'))->>'paid_centavos')::bigint,500::bigint,'unrelated order remains unpaid');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM ids228 WHERE label='ready-attempt'),'cs_228ready','pay_228ready','evt_228ready'),'online first wins');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM ids228 WHERE label='cash-attempt'),'cs_228cash','pay_228late','evt_228late'),'cash first routes genuine late online funds');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM ids228 WHERE label='cash-attempt'),'cs_228cash','pay_228late','evt_228repeat'),'same provider receipt remains idempotent');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,500,now(),%L,false)',(SELECT id FROM ids228 WHERE label='cash-attempt'),'cs_228cash','pay_228extra','evt_228extra'),'distinct genuine late funds retained');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_228_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='ready'),'cash',gen_random_uuid()),'55000','SwiftPress balance is not collectible','online settlement rejects stale counter request');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT order_id FROM capacity_228_orders WHERE label='cash'),'cash',gen_random_uuid()),'55000','SwiftPress further collection is blocked','excess safeguards retained');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_228_orders WHERE label='cash') AND installment_kind='balance' AND status='successful' AND NOT exceptional_receipt),1::bigint,'exactly one legitimate cash balance');
SELECT is((SELECT count(*) FROM public.payments WHERE metadata->>'provider_payment_id'='pay_228late'),1::bigint,'webhook retry creates one exceptional receipt');
SELECT ok((SELECT exceptional_receipt FROM public.payments WHERE metadata->>'provider_payment_id'='pay_228late'),'late funds are exceptional');
SELECT ok((SELECT exceptional_receipt FROM public.payments WHERE metadata->>'provider_payment_id'='pay_228extra'),'distinct late funds are exceptional');
SELECT is((SELECT sum(amount) FROM public.payments WHERE order_id=(SELECT order_id FROM capacity_228_orders WHERE label='cash') AND status='successful'),20::numeric,'gross preserves deposit cash and both late receipts');
SELECT is((SELECT status::text FROM public.payments WHERE id=(SELECT id FROM ids228 WHERE label='cash-attempt')),'pending','original pending attempt remains immutable');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id=(SELECT id FROM ids228 WHERE label='cash-submission')),1::bigint,'no additional order');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id IN(SELECT order_id FROM capacity_228_orders)),0::bigint,'receipt processing creates no release');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE order_id IN(SELECT order_id FROM capacity_228_orders)),0::bigint,'receipt processing creates no inventory movement');
SELECT is((SELECT metadata->>'collector_id' FROM public.payments WHERE idempotency_key='mr08-counter:'||(SELECT order_id FROM capacity_228_orders WHERE label='cash')::text||':'||(SELECT id FROM ids228 WHERE label='cash-request')::text),(SELECT admin_id::text FROM capacity_228_branches WHERE label='A'),'collector identity retained');
SELECT ok(NOT has_function_privilege('service_role','public.collect_mr08_counter_balance(uuid,public.payment_method,uuid)','EXECUTE'),'counter RPC remains browser-authenticated only');
SELECT ok(position('swiftpress_mr08_assert_attempts_terminal' IN pg_get_functiondef('public.close_mr08_order_with_reason(uuid,text,boolean)'::regprocedure))>0,'closure terminality consumer remains unchanged');
SELECT * FROM finish();
ROLLBACK;
