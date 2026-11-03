-- Test 218 assertions preserved verbatim; current Ready-state fixture only.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_218_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_218_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_218_branches,capacity_218_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_218_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 218 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 218 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_218_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_218_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_218_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000218099';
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
    VALUES(v_order,'MR08-218-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 218 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_218_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000218099','authenticated','authenticated','customer@capacity-218.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000218099','Capacity 218 Customer','customer',true);
SELECT pg_temp.capacity_218_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_218_branches WHERE label='A');



CREATE TEMP TABLE finance_218_ids(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON finance_218_ids TO authenticated,service_role;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,
 subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
 SELECT '00000000-0000-0000-0000-000000218010',branch_id,'00000000-0000-0000-0000-000000218099',
 'book_binding','registered','payment_pending','a4',10,20,1000.01,1000.01,
 '{"locked_total_amount":"1000.01","copies":10,"locked_at":"2026-10-12T01:00:00Z"}',now()
 FROM capacity_218_branches WHERE label='A';
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000218099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000218010','installments')$$,'eligible arrangement selected');
INSERT INTO finance_218_ids SELECT 'failed',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000218010')->>'payment_id')::uuid;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_218_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.resolve_mr08_paymongo_attempt(%L,%L,true)',(SELECT id FROM finance_218_ids WHERE label='failed'),'Synthetic proof'),'55000',NULL,'unattached in-flight creation cannot be certified terminal');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000218099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_218_ids WHERE label='failed'),'cs_MR08retry','https://checkout.paymongo.com/MR08retry'),'first checkout attaches');
RESET ROLE;
UPDATE public.payments SET status='failed',failed_at=now() WHERE id=(SELECT id FROM finance_218_ids WHERE label='failed');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000218010')$$,'55000','All earlier PayMongo attempts require documented noncollectible resolution','local failure alone cannot authorize retry');
SELECT throws_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000218010','full')$$,'55000','All earlier PayMongo attempts require documented noncollectible resolution','local failure alone cannot authorize switching');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_218_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.resolve_mr08_paymongo_attempt(%L,%L,false)',(SELECT id FROM finance_218_ids WHERE label='failed'),'Synthetic proof'),'22023',NULL,'resolution requires explicit confirmation covering all attempts');
SELECT lives_ok(format('SELECT public.resolve_mr08_paymongo_attempt(%L,%L,true)',(SELECT id FROM finance_218_ids WHERE label='failed'),'Synthetic all-attempt terminal proof'),'documented failed-session resolution recorded');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000218099","role":"authenticated"}',true); SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000218010','full')$$,'safe arrangement switching after terminal proof');
SELECT lives_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000218010','installments')$$,'eligible optional arrangement can be selected again before payment');
INSERT INTO finance_218_ids SELECT 'deposit',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000218010')->>'payment_id')::uuid;
SELECT isnt((SELECT id FROM finance_218_ids WHERE label='deposit'),(SELECT id FROM finance_218_ids WHERE label='failed'),'retry creates a distinct local attempt');
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_218_ids WHERE label='deposit'),'cs_MR08retry2','https://checkout.paymongo.com/MR08retry2'),'safe new checkout attaches');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true); SET LOCAL ROLE service_role;
INSERT INTO finance_218_ids SELECT 'order',(public.confirm_paymongo_payment((SELECT id FROM finance_218_ids WHERE label='deposit'),'cs_MR08retry2','pay_MR08retry2',50001,now(),'evt_MR08retry2',false)->>'order_id')::uuid;
SELECT throws_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,NULL)',(SELECT id FROM finance_218_ids WHERE label='deposit'),'cs_MR08retry2','pay_MR08null','evt_MR08null'),'22023',NULL,'NULL live-mode provider input remains rejected');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_218_branches WHERE label='A'),'role','authenticated')::text,true); SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.resolve_mr08_paymongo_attempt(%L,%L,true)',(SELECT id FROM finance_218_ids WHERE label='deposit'),'Synthetic paid-session terminal proof'),'paid deposit checkout resolved before counter collection');
-- Current collection contract: an explicit business rejection precedes Ready.
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_218_ids WHERE label='order'),'gcash_counter','00000000-0000-0000-0000-000000265019'),'55000','SwiftPress balance is not collectible','pre-Ready balance collection remains rejected');
RESET ROLE;
-- Same finance-only production-state fixture as unchanged Test 216.
ALTER TABLE public.orders DISABLE TRIGGER USER;
UPDATE public.orders SET status='ready_for_claiming',processing_started_at=confirmed_at,ready_at=confirmed_at WHERE id=(SELECT id FROM finance_218_ids WHERE label='order');
ALTER TABLE public.orders ENABLE TRIGGER USER;
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_218_ids WHERE label='order'),'gcash_counter','00000000-0000-0000-0000-000000218020'),'assigned Branch Admin records the full counter GCash balance');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_218_ids WHERE label='order'),'gcash_counter','00000000-0000-0000-0000-000000218020'),'same GCash counter request is idempotent');
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_218_ids WHERE label='order'),'cash','00000000-0000-0000-0000-000000218021'),'55000',NULL,'settled order blocks a second collection channel');
SELECT ok(NOT has_table_privilege('authenticated','public.payments','INSERT') AND NOT has_table_privilege('authenticated','public.orders','UPDATE'),'browser cannot bypass protected financial routines');
SELECT throws_ok($$SELECT public.get_mr08_payment_state('00000000-0000-0000-0000-000000218999')$$,'42501',NULL,'unknown customer submission fails closed');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000218010' AND installment_kind='balance'),1::bigint,'one complete balance receipt only');
SELECT is((SELECT amount FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000218010' AND installment_kind='balance'),500::numeric,'counter amount is exact authoritative remainder');
SELECT ok((SELECT metadata->>'collector_id'=(SELECT admin_id::text FROM capacity_218_branches WHERE label='A') AND paid_at IS NOT NULL AND method='gcash_counter' FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000218010' AND installment_kind='balance'),'collector, paid time and channel retained');
SELECT throws_ok($$UPDATE public.payments SET amount=1 WHERE submission_id='00000000-0000-0000-0000-000000218010' AND installment_kind='balance'$$,'55000','SwiftPress Walk-in payment identity is immutable','existing receipt identity guard prevents repricing');
SELECT throws_ok($$UPDATE public.order_submissions SET total_amount=1 WHERE id='00000000-0000-0000-0000-000000218010'$$,'55000',NULL,'locked quote cannot be reduced after deposit');
SELECT * FROM finish(); ROLLBACK;
