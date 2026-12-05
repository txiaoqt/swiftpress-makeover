BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(25);
SELECT has_function('public','get_branch_admin_dashboard_insights',ARRAY['date','date'],'Protected dashboard overview exists');
SELECT ok(NOT has_function_privilege('anon','public.get_branch_admin_dashboard_insights(date,date)','EXECUTE'),'Anon denied');
SELECT ok((SELECT prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner' FROM pg_proc WHERE oid='public.get_branch_admin_dashboard_insights(date,date)'::regprocedure),'Established owner and fixed statement snapshot');
CREATE TEMP TABLE queue_307_branches(label text PRIMARY KEY, branch_id uuid NOT NULL, admin_id uuid NOT NULL);
CREATE TEMP TABLE queue_307_orders(label text PRIMARY KEY, order_id uuid NOT NULL, branch_id uuid NOT NULL);
GRANT SELECT ON queue_307_branches, queue_307_orders TO authenticated;

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.queue_entries DISABLE TRIGGER USER;
ALTER TABLE public.order_status_history DISABLE TRIGGER USER;
ALTER TABLE public.order_estimates DISABLE TRIGGER USER;

CREATE FUNCTION pg_temp.queue_307_branch(p_label text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE v_branch uuid := gen_random_uuid(); v_admin uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.branches(id, name, address, is_active)
    VALUES(v_branch, 'Queue 307 ' || p_label, 'Test Address', true);
  INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
    VALUES(v_admin, 'authenticated', 'authenticated', p_label || '@queue-307.invalid', '', now(), '{}', '{}', now(), now());
  INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
    VALUES(v_admin, 'Queue 307 Admin ' || p_label, 'branch_admin', v_branch, true);
  INSERT INTO queue_307_branches VALUES(p_label, v_branch, v_admin);
END;$f$;

CREATE FUNCTION pg_temp.queue_307_order(
  p_branch text, p_label text, p_service text, p_type public.order_type,
  p_lane public.queue_lane, p_status public.order_status, p_position integer,
  p_started timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE
  v_branch uuid; v_submission uuid := gen_random_uuid(); v_order uuid := gen_random_uuid();
  v_guest uuid; v_customer uuid;
BEGIN
  SELECT branch_id INTO v_branch FROM queue_307_branches WHERE label = p_branch;
  IF p_type = 'walk_in' THEN
    v_guest := gen_random_uuid();
    INSERT INTO public.guest_sessions(id, branch_id, access_token_hash, status, submission_expires_at)
      VALUES(v_guest, v_branch, 'queue-307-' || p_label, 'open', now() + interval '1 hour');
  ELSE
    v_customer := '00000000-0000-0000-0000-000000307099';
  END IF;
  INSERT INTO public.order_submissions(id, branch_id, customer_id, guest_session_id,
      service_code, order_type, status, paper_size, quantity, total_pages,
      subtotal_amount, total_amount, calculation_snapshot, configuration_locked_at)
    VALUES(v_submission, v_branch, v_customer, v_guest, p_service, p_type,
      CASE WHEN p_type = 'registered' THEN 'converted'::public.submission_status ELSE 'payment_pending'::public.submission_status END,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      1, CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,
      10, 10, '{}', now() - interval '1 hour');
  INSERT INTO public.orders(id, order_reference, submission_id, branch_id, customer_id,
      guest_session_id, service_code, order_type, status, queue_lane, quantity,
      paper_size, total_pages, total_amount, customer_display_name_snapshot,
      service_display_name_snapshot, pricing_snapshot, created_at, confirmed_at, processing_started_at, ready_at)
    VALUES(v_order, 'BA-307-' || p_label, v_submission, v_branch, v_customer,
      v_guest, p_service, p_type, p_status, p_lane, 1,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 'a4'::public.paper_size END,
      CASE WHEN p_service IN ('photo_print','tarpaulin_printing') THEN NULL ELSE 1 END,
      10, 'Queue 307 Customer', p_service,
      CASE WHEN p_service = 'photo_print' THEN '{"service_code":"photo_print","photo_configuration":{"etc_seconds":30}}'::jsonb ELSE '{}'::jsonb END,
      now() - interval '1 hour', now() - interval '59 minutes', p_started,
      CASE WHEN p_status = 'ready_for_claiming' THEN p_started + interval '1 second' END);
  IF p_position IS NOT NULL THEN
    INSERT INTO public.queue_entries(order_id, branch_id, queue_lane, position, enqueued_at)
      VALUES(v_order, v_branch, p_lane, p_position, now() - interval '59 minutes');
  END IF;
  INSERT INTO queue_307_orders VALUES(p_label, v_order, v_branch);
  RETURN v_order;
END;$f$;

SELECT pg_temp.queue_307_branch('A');
SELECT pg_temp.queue_307_branch('B');
SELECT pg_temp.queue_307_branch('C');
SELECT pg_temp.queue_307_branch('D');
SELECT pg_temp.queue_307_branch('E');
SELECT pg_temp.queue_307_branch('F');
INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
  VALUES('00000000-0000-0000-0000-000000307099', 'authenticated', 'authenticated',
    'customer@queue-307.invalid', '', now(), '{}', '{}', now(), now());
INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
  VALUES('00000000-0000-0000-0000-000000307099', 'Queue 307 Customer', 'customer', NULL, true);

-- Admission positions deliberately interleave Registered and Walk-in orders.
SELECT pg_temp.queue_307_order('A','a-r1','bw_print','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('A','a-w1','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('A','a-w2','colored_print','walk_in','standard','confirmed',3);
SELECT pg_temp.queue_307_order('A','a-r2','book_binding','registered','standard','confirmed',4);
SELECT pg_temp.queue_307_order('A','a-w3','book_binding','walk_in','standard','confirmed',5);
SELECT pg_temp.queue_307_order('A','a-w4','bw_print','walk_in','standard','confirmed',6);
SELECT pg_temp.queue_307_order('A','a-w5','photo_print','walk_in','standard','confirmed',7);
SELECT pg_temp.queue_307_order('A','a-w6','photo_print','walk_in','standard','confirmed',8);
SELECT pg_temp.queue_307_order('A','a-tarp','tarpaulin_printing','registered','tarpaulin','confirmed',1);

SELECT pg_temp.queue_307_order('B','b-h1','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '50 minutes');
SELECT pg_temp.queue_307_order('B','b-h2','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '40 minutes');
SELECT pg_temp.queue_307_order('B','b-h3','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '30 minutes');
SELECT pg_temp.queue_307_order('B','b-h4','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_307_order('B','b-r','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('B','b-w','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('C','c-h1','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '50 minutes');
SELECT pg_temp.queue_307_order('C','c-h2','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '40 minutes');
SELECT pg_temp.queue_307_order('C','c-h3','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '30 minutes');
SELECT pg_temp.queue_307_order('C','c-h4','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '20 minutes');
SELECT pg_temp.queue_307_order('C','c-h5','photo_print','walk_in','standard','ready_for_claiming',NULL,now()-interval '10 minutes');
SELECT pg_temp.queue_307_order('C','c-r','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('C','c-w','photo_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('D','d-w1','photo_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_307_order('D','d-w2','bw_print','walk_in','standard','confirmed',2);
SELECT pg_temp.queue_307_order('E','e-r1','book_binding','registered','standard','confirmed',1);
SELECT pg_temp.queue_307_order('E','e-r2','colored_print','registered','standard','confirmed',2);
SELECT pg_temp.queue_307_order('F','f-w','photo_print','walk_in','standard','confirmed',1);
SELECT pg_temp.queue_307_order('F','f-processing','photo_print','walk_in','standard','processing',NULL,now()-interval '2 minutes');
SELECT pg_temp.queue_307_order('F','f-processing-'||n,'photo_print','walk_in','standard','processing',NULL,now()-interval '2 minutes') FROM generate_series(2,10) n;

UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id IN(SELECT branch_id FROM queue_307_branches);
ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.queue_entries ENABLE TRIGGER USER;
ALTER TABLE public.order_status_history ENABLE TRIGGER USER;
ALTER TABLE public.order_estimates ENABLE TRIGGER USER;


-- Current authoritative onboarding, not a forged active-profile shortcut.
ALTER TABLE queue_307_branches ADD COLUMN generation uuid DEFAULT gen_random_uuid();
ALTER TABLE queue_307_branches ADD COLUMN first_session uuid DEFAULT gen_random_uuid();
ALTER TABLE queue_307_branches ADD COLUMN second_session uuid DEFAULT gen_random_uuid();
GRANT SELECT ON queue_307_branches TO swiftpress_super_admin_branch_owner,service_role;
GRANT swiftpress_super_admin_branch_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
UPDATE public.branches b SET staff_onboarding=public.swiftpress_staff_onboarding_assignment(b.staff_onboarding,q.admin_id,q.generation)
 FROM queue_307_branches q WHERE b.id=q.branch_id;
RESET ROLE;
REVOKE swiftpress_super_admin_branch_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,first_session,'accepted') FROM queue_307_branches;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,first_session,'setup') FROM queue_307_branches;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,first_session,'signout') FROM queue_307_branches;
SELECT public.swiftpress_record_staff_onboarding(admin_id,branch_id,generation,second_session,'login') FROM queue_307_branches;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'daily_orders',(SELECT jsonb_agg(jsonb_build_object('date',d->'date','orders_received',d->'orders_received') ORDER BY d->>'date') FROM jsonb_array_elements(o->'daily_sales') d),'Daily trend exactly matches report for branch A') FROM reads;
SELECT is(public.get_branch_admin_dashboard_insights(current_date-6,current_date)->'status_counts',public.get_branch_admin_reports(current_date-6,current_date)->'order_operations'->'current_status_counts','Current status counts exactly match report A');
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'inventory_counts',(SELECT jsonb_build_object('total',count(*),'in_stock',count(*) FILTER(WHERE d->>'stock_status'='in_stock'),'low_stock',count(*) FILTER(WHERE d->>'stock_status'='low_stock'),'out_of_stock',count(*) FILTER(WHERE d->>'stock_status'='out_of_stock')) FROM jsonb_array_elements(o->'inventory_status') d),'Stock summary exactly matches report A') FROM reads;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='B'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'daily_orders',(SELECT jsonb_agg(jsonb_build_object('date',d->'date','orders_received',d->'orders_received') ORDER BY d->>'date') FROM jsonb_array_elements(o->'daily_sales') d),'Daily trend exactly matches report for branch B') FROM reads;
SELECT is(public.get_branch_admin_dashboard_insights(current_date-6,current_date)->'status_counts',public.get_branch_admin_reports(current_date-6,current_date)->'order_operations'->'current_status_counts','Current status counts exactly match report B');
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'inventory_counts',(SELECT jsonb_build_object('total',count(*),'in_stock',count(*) FILTER(WHERE d->>'stock_status'='in_stock'),'low_stock',count(*) FILTER(WHERE d->>'stock_status'='low_stock'),'out_of_stock',count(*) FILTER(WHERE d->>'stock_status'='out_of_stock')) FROM jsonb_array_elements(o->'inventory_status') d),'Stock summary exactly matches report B') FROM reads;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='C'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'daily_orders',(SELECT jsonb_agg(jsonb_build_object('date',d->'date','orders_received',d->'orders_received') ORDER BY d->>'date') FROM jsonb_array_elements(o->'daily_sales') d),'Daily trend exactly matches report for branch C') FROM reads;
SELECT is(public.get_branch_admin_dashboard_insights(current_date-6,current_date)->'status_counts',public.get_branch_admin_reports(current_date-6,current_date)->'order_operations'->'current_status_counts','Current status counts exactly match report C');
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'inventory_counts',(SELECT jsonb_build_object('total',count(*),'in_stock',count(*) FILTER(WHERE d->>'stock_status'='in_stock'),'low_stock',count(*) FILTER(WHERE d->>'stock_status'='low_stock'),'out_of_stock',count(*) FILTER(WHERE d->>'stock_status'='out_of_stock')) FROM jsonb_array_elements(o->'inventory_status') d),'Stock summary exactly matches report C') FROM reads;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='D'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'daily_orders',(SELECT jsonb_agg(jsonb_build_object('date',d->'date','orders_received',d->'orders_received') ORDER BY d->>'date') FROM jsonb_array_elements(o->'daily_sales') d),'Daily trend exactly matches report for branch D') FROM reads;
SELECT is(public.get_branch_admin_dashboard_insights(current_date-6,current_date)->'status_counts',public.get_branch_admin_reports(current_date-6,current_date)->'order_operations'->'current_status_counts','Current status counts exactly match report D');
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'inventory_counts',(SELECT jsonb_build_object('total',count(*),'in_stock',count(*) FILTER(WHERE d->>'stock_status'='in_stock'),'low_stock',count(*) FILTER(WHERE d->>'stock_status'='low_stock'),'out_of_stock',count(*) FILTER(WHERE d->>'stock_status'='out_of_stock')) FROM jsonb_array_elements(o->'inventory_status') d),'Stock summary exactly matches report D') FROM reads;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='E'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'daily_orders',(SELECT jsonb_agg(jsonb_build_object('date',d->'date','orders_received',d->'orders_received') ORDER BY d->>'date') FROM jsonb_array_elements(o->'daily_sales') d),'Daily trend exactly matches report for branch E') FROM reads;
SELECT is(public.get_branch_admin_dashboard_insights(current_date-6,current_date)->'status_counts',public.get_branch_admin_reports(current_date-6,current_date)->'order_operations'->'current_status_counts','Current status counts exactly match report E');
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'inventory_counts',(SELECT jsonb_build_object('total',count(*),'in_stock',count(*) FILTER(WHERE d->>'stock_status'='in_stock'),'low_stock',count(*) FILTER(WHERE d->>'stock_status'='low_stock'),'out_of_stock',count(*) FILTER(WHERE d->>'stock_status'='out_of_stock')) FROM jsonb_array_elements(o->'inventory_status') d),'Stock summary exactly matches report E') FROM reads;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='F'),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'daily_orders',(SELECT jsonb_agg(jsonb_build_object('date',d->'date','orders_received',d->'orders_received') ORDER BY d->>'date') FROM jsonb_array_elements(o->'daily_sales') d),'Daily trend exactly matches report for branch F') FROM reads;
SELECT is(public.get_branch_admin_dashboard_insights(current_date-6,current_date)->'status_counts',public.get_branch_admin_reports(current_date-6,current_date)->'order_operations'->'current_status_counts','Current status counts exactly match report F');
WITH reads AS MATERIALIZED(SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date) n,public.get_branch_admin_reports(current_date-6,current_date) o)
SELECT is(n->'inventory_counts',(SELECT jsonb_build_object('total',count(*),'in_stock',count(*) FILTER(WHERE d->>'stock_status'='in_stock'),'low_stock',count(*) FILTER(WHERE d->>'stock_status'='low_stock'),'out_of_stock',count(*) FILTER(WHERE d->>'stock_status'='out_of_stock')) FROM jsonb_array_elements(o->'inventory_status') d),'Stock summary exactly matches report F') FROM reads;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$SELECT public.get_branch_admin_dashboard_insights(current_date,current_date-1)$q$,'22023',NULL,'Inverted dates rejected');
SELECT throws_ok($q$SELECT public.get_branch_admin_dashboard_insights(current_date-31,current_date)$q$,'22023',NULL,'Unbounded dashboard ranges rejected');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000307099","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date)$q$,'42501',NULL,'Customer cannot read staff summaries');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT throws_ok($q$SELECT public.get_branch_admin_dashboard_insights(current_date-6,current_date)$q$,'42501',NULL,'Missing identity denied');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
