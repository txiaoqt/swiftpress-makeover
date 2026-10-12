BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_221_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_221_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_221_branches,capacity_221_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_221_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 221 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 221 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_221_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_221_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_221_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000221099';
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
    VALUES(v_order,'MR08-221-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 221 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_221_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000221099','authenticated','authenticated','customer@capacity-221.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000221099','Capacity 221 Customer','customer',true);
SELECT pg_temp.capacity_221_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_221_branches WHERE label='A');



CREATE TEMP TABLE finance_221_ids(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON finance_221_ids TO authenticated,service_role;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,
 subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
 SELECT '00000000-0000-0000-0000-000000221010',branch_id,'00000000-0000-0000-0000-000000221099',
 'book_binding','registered','payment_pending','a4',10,20,1000.01,1000.01,
 '{"locked_total_amount":"1000.01","copies":10,"locked_at":"2026-10-12T01:00:00Z"}',now()
 FROM capacity_221_branches WHERE label='A';
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

-- Three independent locked quotations: two installment orders and one full payment.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
SELECT v.id,s.branch_id,s.customer_id,s.service_code,s.order_type,s.status,s.paper_size,s.quantity,s.total_pages,s.subtotal_amount,s.total_amount,s.calculation_snapshot,s.configuration_locked_at FROM public.order_submissions s CROSS JOIN (VALUES('00000000-0000-0000-0000-000000221011'::uuid),('00000000-0000-0000-0000-000000221012'::uuid)) v(id) WHERE s.id='00000000-0000-0000-0000-000000221010';
SELECT ok((SELECT with_check LIKE '%o.submission_id = payments.submission_id%' AND with_check NOT LIKE '%o.submission_id = o.submission_id%' FROM pg_policies WHERE schemaname='public' AND tablename='payments' AND policyname='mr08_counter_receipt_insert'),'compiled counter INSERT policy compares order and payment submission identities');
CREATE FUNCTION pg_temp.counter_221_policy(p_order uuid,p_submission uuid) RETURNS boolean LANGUAGE plpgsql AS $f$
DECLARE expression text; matched boolean; branch uuid;
BEGIN
 SELECT pg_get_expr(polwithcheck,polrelid) INTO expression FROM pg_policy WHERE polrelid='public.payments'::regclass AND polname='mr08_counter_receipt_insert';
 SELECT branch_id INTO branch FROM capacity_221_branches WHERE label='A';
 EXECUTE 'SELECT '||expression||' FROM (VALUES ($1,$2,$3,$4,$5,$6,$7)) AS payments(installment_kind,exceptional_receipt,status,method,branch_id,order_id,submission_id)'
 INTO matched USING 'balance'::text,false,'successful'::public.payment_status,'cash'::public.payment_method,branch,p_order,p_submission;
 RETURN matched;
END $f$;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000221099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000221010','installments')$$,'first deposit arrangement selected');
SELECT lives_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000221011','installments')$$,'second deposit arrangement selected');
INSERT INTO finance_221_ids SELECT 'a-payment',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000221010')->>'payment_id')::uuid;
INSERT INTO finance_221_ids SELECT 'b-payment',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000221011')->>'payment_id')::uuid;
INSERT INTO finance_221_ids SELECT 'full-payment',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000221012')->>'payment_id')::uuid;
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_221_ids WHERE label='a-payment'),'cs_fix221a','https://checkout.paymongo.com/fix221a'),'first deposit checkout attaches');
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_221_ids WHERE label='b-payment'),'cs_fix221b','https://checkout.paymongo.com/fix221b'),'second deposit checkout attaches');
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_221_ids WHERE label='full-payment'),'cs_fix221full','https://checkout.paymongo.com/fix221full'),'full payment checkout attaches');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
INSERT INTO finance_221_ids SELECT 'a-order',(public.confirm_paymongo_payment((SELECT id FROM finance_221_ids WHERE label='a-payment'),'cs_fix221a','pay_fix221a',50001,now(),'evt_fix221a',false)->>'order_id')::uuid;
INSERT INTO finance_221_ids SELECT 'b-order',(public.confirm_paymongo_payment((SELECT id FROM finance_221_ids WHERE label='b-payment'),'cs_fix221b','pay_fix221b',50001,now(),'evt_fix221b',false)->>'order_id')::uuid;
INSERT INTO finance_221_ids SELECT 'full-order',(public.confirm_paymongo_payment((SELECT id FROM finance_221_ids WHERE label='full-payment'),'cs_fix221full','pay_fix221full',100001,now(),'evt_fix221full',false)->>'order_id')::uuid;
SELECT lives_ok($$SELECT public.confirm_paymongo_payment((SELECT id FROM finance_221_ids WHERE label='a-payment'),'cs_fix221a','pay_fix221a',50001,now(),'evt_repeat221a',false)$$,'repeat deposit event retains idempotent behavior');
SELECT lives_ok($$SELECT public.confirm_paymongo_payment((SELECT id FROM finance_221_ids WHERE label='full-payment'),'cs_fix221full','pay_fix221full',100001,now(),'evt_repeat221full',false)$$,'repeat full event retains idempotent behavior');
RESET ROLE;
SELECT is((SELECT body FROM public.notifications WHERE order_id=(SELECT id FROM finance_221_ids WHERE label='a-order') AND type='confirmed'),format('Your down payment for the %s order was verified, and your order was added to the Standard queue. The remaining balance is payable when Ready for Claiming.',(SELECT display_name FROM public.services WHERE code='book_binding')),'deposit notification explicitly verifies down payment and retains payable balance');
SELECT is((SELECT body FROM public.notifications WHERE order_id=(SELECT id FROM finance_221_ids WHERE label='full-order') AND type='confirmed'),format('Your %s order has been paid and added to the Standard queue.',(SELECT display_name FROM public.services WHERE code='book_binding')),'full-payment notification retains exact existing wording');
SELECT ok((SELECT customer_id='00000000-0000-0000-0000-000000221099'::uuid AND title='Order confirmed' AND type='confirmed' FROM public.notifications WHERE order_id=(SELECT id FROM finance_221_ids WHERE label='a-order')),'deposit recipient, type and title unchanged');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT id FROM finance_221_ids WHERE label='a-order')),1::bigint,'repeat deposit creates no duplicate notification');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT id FROM finance_221_ids WHERE label='full-order')),1::bigint,'repeat full payment creates no duplicate notification');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT id FROM finance_221_ids WHERE label='a-order')),1::bigint,'deposit queue admission remains once');
SELECT is((SELECT total_amount FROM public.orders WHERE id=(SELECT id FROM finance_221_ids WHERE label='a-order')),1000.01::numeric,'deposit order retains full locked price');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_221_branches WHERE label='A'),'role','authenticated')::text,true);
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT SELECT ON finance_221_ids,capacity_221_branches TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT is(pg_temp.counter_221_policy((SELECT id FROM finance_221_ids WHERE label='a-order'),'00000000-0000-0000-0000-000000221010'),true,'compiled RLS permits same-order same-submission authorized counter row');
SELECT is(pg_temp.counter_221_policy((SELECT id FROM finance_221_ids WHERE label='a-order'),'00000000-0000-0000-0000-000000221011'),false,'compiled RLS rejects same-branch cross-submission row independently of triggers');
SELECT throws_ok($$INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,paid_at,installment_kind,metadata) SELECT '00000000-0000-0000-0000-000000221011',id,branch_id,'cash','successful',500,now(),'balance',jsonb_build_object('collector_id',public.current_profile_id()) FROM public.orders WHERE id=(SELECT id FROM finance_221_ids WHERE label='a-order')$$,'55000','SwiftPress receipt order scope is inconsistent','cross-submission insertion is denied with all production guards enabled');
RESET ROLE;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000221011' AND order_id=(SELECT id FROM finance_221_ids WHERE label='a-order')),0::bigint,'rejected cross-submission payment leaves no row');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.resolve_mr08_paymongo_attempt((SELECT id FROM finance_221_ids WHERE label='a-payment'),'Synthetic all-attempt proof221',true)$$,'documented provider resolution remains required');
SELECT lives_ok($$SELECT public.collect_mr08_counter_balance((SELECT id FROM finance_221_ids WHERE label='a-order'),'cash','00000000-0000-0000-0000-000000221020')$$,'correct same-submission counter balance still succeeds');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT id FROM finance_221_ids WHERE label='a-order')),1::bigint,'balance creates no additional confirmation notification');
SELECT * FROM finish(); ROLLBACK;
