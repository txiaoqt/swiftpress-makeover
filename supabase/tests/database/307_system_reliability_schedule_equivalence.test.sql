-- Current-schema fairness vectors and exact retained-baseline comparison; rollback only.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(43);

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'), 43::bigint, 'read correction adds no application table');
SELECT is((SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version = '20260929230000'), 1::bigint, 'projection migration is applied once');
SELECT has_function('public', 'get_branch_standard_queue_schedule', ARRAY[]::text[], 'protected schedule function exists');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid = 'public.get_branch_standard_queue_schedule()'::regprocedure), true, 'schedule is SECURITY DEFINER');
SELECT is((SELECT proconfig[1] FROM pg_proc WHERE oid = 'public.get_branch_standard_queue_schedule()'::regprocedure), 'search_path=pg_catalog', 'schedule fixes pg_catalog search path');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid = 'public.get_branch_standard_queue_schedule()'::regprocedure), 'swiftpress_registered_order_owner', 'schedule uses established protected owner');
SELECT ok(has_function_privilege('authenticated', 'public.get_branch_standard_queue_schedule()', 'EXECUTE'), 'authenticated may call bounded schedule');
SELECT ok(NOT has_function_privilege('anon', 'public.get_branch_standard_queue_schedule()', 'EXECUTE'), 'anon cannot execute schedule');
SELECT ok(NOT EXISTS (SELECT 1 FROM pg_proc AS p,
  pg_catalog.aclexplode(COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))) AS acl
  WHERE p.oid = 'public.get_branch_standard_queue_schedule()'::regprocedure
    AND acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'), 'PUBLIC cannot execute schedule');
SELECT ok(NOT has_function_privilege('service_role', 'public.get_branch_standard_queue_schedule()', 'EXECUTE'), 'service_role receives no new execution grant');
SELECT ok(pg_get_functiondef('public.get_branch_standard_queue_schedule()'::regprocedure) NOT LIKE '%p_branch_id%' AND pg_get_functiondef('public.get_branch_standard_queue_schedule()'::regprocedure) NOT LIKE '%priority_override%', 'schedule has no branch parameter or manual priority control');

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
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_reliability_old_schedule_307()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_in_use integer;
  v_streak integer := 0;
  v_recent record;
  v_entry record;
  v_remaining integer;
  v_scheduled uuid[] := ARRAY[]::uuid[];
  v_items jsonb := '[]'::jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard queue requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id AND branch_record.is_active = true;
  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard queue requires an active branch'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*) INTO v_in_use
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing' AND order_record.closed_at IS NULL;

  FOR v_recent IN
    SELECT order_record.order_type
    FROM public.orders AS order_record
    WHERE order_record.branch_id = v_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.processing_started_at IS NOT NULL
    ORDER BY order_record.processing_started_at DESC, order_record.id DESC
    LIMIT 5
  LOOP
    EXIT WHEN v_recent.order_type <> 'walk_in';
    v_streak := v_streak + 1;
  END LOOP;

  SELECT pg_catalog.count(*) INTO v_remaining
  FROM public.queue_entries AS queue_record
  JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
  WHERE queue_record.branch_id = v_branch_id
    AND queue_record.queue_lane = 'standard'
    AND queue_record.removed_at IS NULL
    AND order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print');

  FOR v_position IN 1..v_remaining LOOP
    IF v_streak >= 5 AND EXISTS (
      SELECT 1 FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL AND order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
    ) THEN
      SELECT queue_record.order_id, order_record.service_code, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL AND order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY queue_record.position, queue_record.id LIMIT 1;
    ELSE
      SELECT queue_record.order_id, order_record.service_code, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL AND order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
        queue_record.position, queue_record.id LIMIT 1;
    END IF;

    IF v_entry.order_id IS NULL THEN
      RAISE EXCEPTION 'SwiftPress Standard queue schedule is incomplete' USING ERRCODE = '22023';
    END IF;
    v_scheduled := pg_catalog.array_append(v_scheduled, v_entry.order_id);
    v_items := v_items || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'order_id', v_entry.order_id,
      'service_code', v_entry.service_code,
      'order_type', v_entry.order_type,
      'effective_position', v_position,
      'can_start_now', v_position = 1 AND v_in_use < v_capacity,
      'start_block_reason', CASE WHEN v_position > 1 THEN 'waiting_turn'
        WHEN v_in_use >= v_capacity THEN 'capacity_full' ELSE NULL END
    ));
    IF v_entry.order_type = 'walk_in' THEN
      v_streak := v_streak + 1;
    ELSE
      v_streak := 0;
    END IF;
  END LOOP;

  RETURN pg_catalog.jsonb_build_object(
    'capacity', v_capacity, 'in_use', v_in_use,
    'available_slots', GREATEST(0, v_capacity - v_in_use),
    'items', v_items
  );
END;
$function$;


REVOKE ALL ON FUNCTION public.swiftpress_reliability_old_schedule_307() FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_reliability_old_schedule_307() TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='A'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_standard_queue_schedule(),public.swiftpress_reliability_old_schedule_307(),'Exact old/new schedule equivalence for fixture A');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='B'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_standard_queue_schedule(),public.swiftpress_reliability_old_schedule_307(),'Exact old/new schedule equivalence for fixture B');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='C'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_standard_queue_schedule(),public.swiftpress_reliability_old_schedule_307(),'Exact old/new schedule equivalence for fixture C');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='D'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_standard_queue_schedule(),public.swiftpress_reliability_old_schedule_307(),'Exact old/new schedule equivalence for fixture D');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='E'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_standard_queue_schedule(),public.swiftpress_reliability_old_schedule_307(),'Exact old/new schedule equivalence for fixture E');
RESET ROLE;
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='F'),true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_branch_standard_queue_schedule(),public.swiftpress_reliability_old_schedule_307(),'Exact old/new schedule equivalence for fixture F');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='A'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->>'capacity')::integer, 10, 'admin A sees current assigned branch capacity');
SELECT is((public.get_branch_standard_queue_schedule()->>'in_use')::integer, 0, 'admin A sees no processing Standard jobs');
SELECT is((public.get_branch_standard_queue_schedule()->>'available_slots')::integer, 10, 'schedule includes available slots');
SELECT is(jsonb_array_length(public.get_branch_standard_queue_schedule()->'items'), 8, 'admin A sees eight Standard jobs from own branch only');
SELECT ok(NOT (public.get_branch_standard_queue_schedule()->'items') @> jsonb_build_array(jsonb_build_object('order_id',(SELECT order_id FROM queue_307_orders WHERE label='a-tarp'))), 'Tarpaulin is excluded');
SELECT is((SELECT count(DISTINCT item->>'service_code') FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item), 4::bigint, 'all four Standard services share one schedule');
SELECT is((SELECT string_agg(x.label, ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item
  JOIN queue_307_orders AS x ON x.order_id = (item->>'order_id')::uuid),
  'a-w1,a-w2,a-w3,a-w4,a-w5,a-r1,a-w6,a-r2', 'five Walk-ins then earliest Registered then Walk-in priority resumes');
SELECT is((SELECT string_agg(item->>'order_type', ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item),
  'walk_in,walk_in,walk_in,walk_in,walk_in,registered,walk_in,registered', 'Walk-in priority and within-type FIFO are preserved');
SELECT is((SELECT array_agg((item->>'effective_position')::integer ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item),
  ARRAY[1,2,3,4,5,6,7,8], 'effective positions are contiguous');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item WHERE item->>'can_start_now'='true'), 1::bigint, 'only effective number one is startable with ten free slots');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'start_block_reason'), NULL::text, 'eligible first item has no block reason');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->1->>'start_block_reason'), 'waiting_turn', 'later items wait their turn');
SELECT throws_ok(format('SELECT public.start_next_photo_print_order(%L)', (SELECT order_id FROM queue_307_orders WHERE label='a-w6')), '55000', NULL, 'out-of-order candidate is rejected by protected Start Processing');
SELECT lives_ok(format('SELECT public.start_next_photo_print_order(%L)', (SELECT order_id FROM queue_307_orders WHERE label='a-w1')), 'effective number one starts through existing wrapper');
SELECT is((SELECT array_agg((item->>'effective_position')::integer ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item),
  ARRAY[1,2,3,4,5,6,7], 'remaining positions normalize after first start');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='B'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid, (SELECT order_id FROM queue_307_orders WHERE label='b-w'), 'historical four-Walk-in streak selects one Walk-in');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->1->>'order_id')::uuid, (SELECT order_id FROM queue_307_orders WHERE label='b-r'), 'four-streak then gives Registered turn');
SELECT ok(NOT (public.get_branch_standard_queue_schedule()->'items') @> jsonb_build_array(jsonb_build_object('order_id',(SELECT order_id FROM queue_307_orders WHERE label='a-w2'))), 'another Branch Admin cannot see branch A');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='C'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'order_id')::uuid, (SELECT order_id FROM queue_307_orders WHERE label='c-r'), 'historical five-Walk-in streak selects Registered first');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='D'), true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT string_agg(x.label, ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item
  JOIN queue_307_orders AS x ON x.order_id = (item->>'order_id')::uuid), 'd-w1,d-w2', 'Walk-ins continue FIFO without Registered work');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='E'), true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT string_agg(x.label, ',' ORDER BY (item->>'effective_position')::integer)
  FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item
  JOIN queue_307_orders AS x ON x.order_id = (item->>'order_id')::uuid), 'e-r1,e-r2', 'Registered work proceeds FIFO without Walk-ins');
RESET ROLE;

SELECT set_config('request.jwt.claims', (SELECT jsonb_build_object('sub',admin_id,'role','authenticated')::text FROM queue_307_branches WHERE label='F'), true);
SET LOCAL ROLE authenticated;
SELECT is((public.get_branch_standard_queue_schedule()->>'capacity')::integer, 10, 'full branch retains current fixed capacity');
SELECT is((public.get_branch_standard_queue_schedule()->>'in_use')::integer, 10, 'full branch has ten processing Standard jobs');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_branch_standard_queue_schedule()->'items') AS item WHERE item->>'can_start_now'='true'), 0::bigint, 'full capacity advertises no startable job');
SELECT is((public.get_branch_standard_queue_schedule()->'items'->0->>'start_block_reason'), 'capacity_full', 'first item reports capacity full');
RESET ROLE;

SELECT set_config('request.jwt.claims', jsonb_build_object('sub','00000000-0000-0000-0000-000000307099','role','authenticated')::text, true);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_branch_standard_queue_schedule()', '42501', NULL, 'customer cannot call Branch Admin schedule successfully');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
