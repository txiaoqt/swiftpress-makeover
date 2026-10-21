BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
CREATE TEMP TABLE capacity_215_branches(label text PRIMARY KEY,branch_id uuid NOT NULL,admin_id uuid NOT NULL);
CREATE TEMP TABLE capacity_215_orders(label text PRIMARY KEY,order_id uuid NOT NULL,branch_id uuid NOT NULL);
GRANT SELECT ON capacity_215_branches,capacity_215_orders TO authenticated;
ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;
CREATE FUNCTION pg_temp.capacity_215_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id,name,address,is_active)
    VALUES(v_branch,'Capacity 215 ' || p_label,'Test Address',true);
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
      raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
    VALUES(v_admin,'authenticated','authenticated',p_label || '@queue-190.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
    VALUES(v_admin,'Capacity 215 Admin ' || p_label,'branch_admin',v_branch,true);
  INSERT INTO capacity_215_branches VALUES(p_label,v_branch,v_admin);
END;$f$;

CREATE FUNCTION pg_temp.capacity_215_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM capacity_215_branches WHERE label=p_branch;
  IF p_type='walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
      VALUES(v_guest,v_branch,'queue-190-' || p_label,'open',now()+interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000215099';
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
    VALUES(v_order,'MR08-215-' || p_label,v_submission,v_branch,v_customer,
      v_guest,p_service,p_type,p_status,p_lane,1,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service='tarpaulin_printing' THEN NULL ELSE 1 END,
      10,'Capacity 215 Customer',p_service,'{}',now()-interval '1 hour',
      now()-interval '59 minutes',p_started,
      CASE WHEN p_status='ready_for_claiming' THEN p_started+interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at)
      VALUES(v_order,v_branch,p_lane,p_position,now()-interval '59 minutes');
  END IF;
  INSERT INTO capacity_215_orders VALUES(p_label,v_order,v_branch);
  RETURN v_order;
END;$f$;


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000215099','authenticated','authenticated','customer@capacity-215.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000215099','Capacity 215 Customer','customer',true);
SELECT pg_temp.capacity_215_branch('A');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day)
WHERE id=(SELECT branch_id FROM capacity_215_branches WHERE label='A');
SELECT pg_temp.capacity_215_order('A','processing-'||n,'bw_print',CASE WHEN n%2=0 THEN 'registered'::public.order_type ELSE 'walk_in'::public.order_type END,'standard','processing',NULL,now()-interval '10 minutes') FROM generate_series(1,10) n;
SELECT pg_temp.capacity_215_order('A','eleventh','colored_print','registered','standard','confirmed',1);
SELECT pg_temp.capacity_215_order('A','tarp','tarpaulin_printing','registered','tarpaulin','confirmed',7);
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;
SELECT is((SELECT count(*) FROM public.orders WHERE branch_id=(SELECT branch_id FROM capacity_215_branches WHERE label='A') AND queue_lane='standard' AND status='processing'),10::bigint,'Registered and Walk-in share ten slots');
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM capacity_215_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM capacity_215_orders WHERE label='eleventh')),'55000','SwiftPress Standard production capacity is full','protected Start rejects the eleventh Standard order');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM capacity_215_orders WHERE label='eleventh')),'confirmed','rejected Start preserves Confirmed');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM capacity_215_orders WHERE label='eleventh') AND removed_at IS NULL),1,'rejected Start preserves queue position');
-- Synthetic state setup only: this test does not exercise a service Ready/release transition.
ALTER TABLE public.orders DISABLE TRIGGER USER;
UPDATE public.orders SET status='ready_for_claiming',ready_at=now() WHERE id=(SELECT order_id FROM capacity_215_orders WHERE label='processing-1');
ALTER TABLE public.orders ENABLE TRIGGER USER;
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.start_next_standard_colored_print_order(%L)',(SELECT order_id FROM capacity_215_orders WHERE label='eleventh')),'effective Queue 1 starts after a slot is freed');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE branch_id=(SELECT branch_id FROM capacity_215_branches WHERE label='A') AND queue_lane='standard' AND status='processing'),10::bigint,'Start fills only the available tenth slot');
SELECT is((SELECT status::text FROM public.orders WHERE id=(SELECT order_id FROM capacity_215_orders WHERE label='eleventh')),'processing','selected order enters Processing');
SELECT is((SELECT count(*) FROM public.queue_entries WHERE order_id=(SELECT order_id FROM capacity_215_orders WHERE label='eleventh') AND removed_at IS NULL),0::bigint,'selected Standard order leaves waiting queue exactly once');
SELECT is((SELECT position FROM public.queue_entries WHERE order_id=(SELECT order_id FROM capacity_215_orders WHERE label='tarp') AND removed_at IS NULL),7,'Tarpaulin lane remains unchanged');
SELECT * FROM finish();
ROLLBACK;
