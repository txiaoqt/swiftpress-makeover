BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_216_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_216_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_216_branches,capacity_216_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_216_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 216 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 216 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_216_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_216_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_216_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000216099';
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
    VALUES(v_order,'MR08-216-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 216 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_216_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000216099','authenticated','authenticated','customer@capacity-216.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000216099','Capacity 216 Customer','customer',true);
SELECT pg_temp.capacity_216_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_216_branches WHERE label='A');



CREATE TEMP TABLE finance_216_ids(label text PRIMARY KEY,id uuid NOT NULL);
GRANT SELECT,INSERT ON finance_216_ids TO authenticated,service_role;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,
 subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
 SELECT '00000000-0000-0000-0000-000000216010',branch_id,'00000000-0000-0000-0000-000000216099',
 'book_binding','registered','payment_pending','a4',10,20,1000.01,1000.01,
 '{"locked_total_amount":"1000.01","copies":10,"locked_at":"2026-10-12T01:00:00Z"}',now()
 FROM capacity_216_branches WHERE label='A';
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000216099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_mr08_payment_state('00000000-0000-0000-0000-000000216010')->>'bulk_eligible')::boolean,true,'ten configured Book Binding copies are eligible');
SELECT is(public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000216010','installments')->>'arrangement','installments','customer selects installments after locking');
SELECT is((public.get_mr08_payment_state('00000000-0000-0000-0000-000000216010')->>'deposit_centavos')::bigint,50001::bigint,'odd centavo belongs to deposit');
SELECT is((public.get_mr08_payment_state('00000000-0000-0000-0000-000000216010')->>'balance_due')::boolean,false,'pre-payment installment read has a definite false balance-due flag');
INSERT INTO finance_216_ids SELECT 'deposit',(public.get_or_create_registered_customer_paymongo_payment('00000000-0000-0000-0000-000000216010')->>'payment_id')::uuid;
SELECT lives_ok(format('SELECT public.attach_registered_customer_paymongo_checkout(%L,%L,%L)',(SELECT id FROM finance_216_ids WHERE label='deposit'),'cs_MR08deposit','https://checkout.paymongo.com/MR08deposit'),'deposit checkout attaches');
SELECT throws_ok($$SELECT public.select_mr08_payment_arrangement('00000000-0000-0000-0000-000000216010','full')$$,'55000','All earlier PayMongo attempts require documented noncollectible resolution','pending attempt blocks switching');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO finance_216_ids SELECT 'order',(public.confirm_paymongo_payment((SELECT id FROM finance_216_ids WHERE label='deposit'),'cs_MR08deposit','pay_MR08deposit',50001,now(),'evt_MR08deposit',false)->>'order_id')::uuid;
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,false)',(SELECT id FROM finance_216_ids WHERE label='deposit'),'cs_MR08deposit','pay_MR08deposit','evt_MR08repeat'),'repeated provider identity is idempotent');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000216010'),1::bigint,'deposit creates one canonical order');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT id FROM finance_216_ids WHERE label='order')),1::bigint,'deposit admits queue once');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT id FROM finance_216_ids WHERE label='order')),1::bigint,'deposit notifies once');
SELECT is((SELECT total_amount FROM public.orders WHERE id=(SELECT id FROM finance_216_ids WHERE label='order')),1000.01::numeric,'canonical quote remains full amount');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_216_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_216_ids WHERE label='order'),'cash','00000000-0000-0000-0000-000000216020'),'55000','All earlier PayMongo attempts require documented noncollectible resolution','counter requires every provider attempt resolved');
SELECT throws_ok(format('SELECT public.release_book_binding_order(%L,%L,%L)',(SELECT id FROM finance_216_ids WHERE label='order'),'123456','pin_entry'),'55000','SwiftPress release requires a fully settled open order','release rejects underpaid Book Binding');
SELECT lives_ok(format('SELECT public.resolve_mr08_paymongo_attempt(%L,%L,true)',(SELECT id FROM finance_216_ids WHERE label='deposit'),'MR08 synthetic proof for all provider attempts'),'assigned Branch Admin records documented provider resolution');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_216_ids WHERE label='order'),'cash','00000000-0000-0000-0000-000000216020'),'one complete cash balance collected');
SELECT lives_ok(format('SELECT public.collect_mr08_counter_balance(%L,%L,%L)',(SELECT id FROM finance_216_ids WHERE label='order'),'cash','00000000-0000-0000-0000-000000216020'),'same counter request is idempotent');
SELECT is((public.get_mr08_payment_state('00000000-0000-0000-0000-000000216010')->>'remaining_centavos')::bigint,0::bigint,'two legitimate receipts fully settle one order');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000216010' AND status='successful'),2::bigint,'exactly two legitimate receipts');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-0000-0000-000000216010'),1::bigint,'counter balance does not duplicate order');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,false)',(SELECT id FROM finance_216_ids WHERE label='deposit'),'cs_MR08deposit','pay_MR08distinct','evt_MR08distinct'),'distinct late provider funds preserved as excess');
SELECT lives_ok(format('SELECT public.confirm_paymongo_payment(%L,%L,%L,50001,now(),%L,false)',(SELECT id FROM finance_216_ids WHERE label='deposit'),'cs_MR08deposit','pay_MR08distinct','evt_MR08distinctAgain'),'same excess identity is idempotent');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000216010' AND exceptional_receipt),1::bigint,'one excess receipt preserved independently');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_216_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_mr08_payment_state('00000000-0000-0000-0000-000000216010')->>'settled')::boolean,true,'excess does not negate legitimate full settlement');
SELECT is((public.get_mr08_payment_state('00000000-0000-0000-0000-000000216010')->>'excess_centavos')::bigint,50001::bigint,'excess clearly projected');
SELECT lives_ok(format('SELECT public.close_mr08_order(%L,%L,false)',(SELECT id FROM finance_216_ids WHERE label='order'),'MR08 synthetic external approval'),'administrator closes original unreleased order');
SELECT lives_ok(format('SELECT public.close_mr08_order(%L,%L,false)',(SELECT id FROM finance_216_ids WHERE label='order'),'MR08 synthetic external approval'),'same closure is idempotent');
SELECT throws_ok(format('SELECT public.start_next_book_binding_order(%L)',(SELECT id FROM finance_216_ids WHERE label='order')),'55000','Only the next eligible Standard order may start Processing','closed order cannot start');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT id FROM finance_216_ids WHERE label='order') AND removed_at IS NULL),0::bigint,'closure removes queue entry');
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT id FROM finance_216_ids WHERE label='order')),'confirmed','closure preserves actual historical production status');
SELECT is((SELECT count(*) FROM public.payments WHERE submission_id='00000000-0000-0000-0000-000000216010' AND status='successful'),3::bigint,'closure preserves every collected receipt');
SELECT * FROM finish();
ROLLBACK;
