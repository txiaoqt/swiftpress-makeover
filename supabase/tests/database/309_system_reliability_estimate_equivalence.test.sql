BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(25);
SELECT has_function('public','swiftpress_recalculate_standard_estimates_at',ARRAY['uuid','timestamp with time zone'],'Protected estimate routine remains');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)','EXECUTE'),'Authenticated cannot bypass protected mutation entry');
SELECT ok(NOT has_function_privilege('service_role','public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)','EXECUTE'),'Service role gains no execution authority');
SELECT ok((SELECT prosecdef AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner' FROM pg_proc WHERE oid='public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)'::regprocedure),'Original owner, volatility and search path preserved');
SELECT ok((SELECT prosrc LIKE '%pg_advisory_xact_lock%' FROM pg_proc WHERE oid='public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)'::regprocedure),'Existing branch mutation lock retained');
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
CREATE OR REPLACE FUNCTION public.swiftpress_reliability_old_estimates_309(p_branch_id uuid, p_now timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_paused boolean;
  v_active boolean;
  v_capacity integer;
  v_now timestamptz := p_now;
  v_slots timestamptz[];
  v_slot_index integer := 0;
  v_slot_at timestamptz;
  v_processing record;
  v_entry record;
  v_duration integer;
  v_ready_at timestamptz;
  v_wait integer;
  v_walk_in_streak integer := 0;
  v_recent record;
  v_scheduled uuid[] := ARRAY[]::uuid[];
  v_remaining integer;
  v_iteration integer;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_branch_id::text || ':standard', 0)
  );

  SELECT queue_paused, is_active, standard_processing_capacity
  INTO v_paused, v_active, v_capacity
  FROM public.branches
  WHERE id = p_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress branch is unavailable' USING ERRCODE = 'P0002';
  END IF;

  -- Inactive branches have no productive opening; preserve existing estimates.
  IF NOT v_active THEN RETURN; END IF;

  v_slots := pg_catalog.array_fill(public.swiftpress_branch_next_opening(p_branch_id,v_now), ARRAY[v_capacity]);

  FOR v_processing IN
    SELECT order_record.id, order_record.processing_started_at,
      pg_catalog.row_number() OVER (
        ORDER BY order_record.processing_started_at, order_record.id
      )::integer AS slot_number
    FROM public.orders AS order_record
    WHERE order_record.branch_id = p_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.status = 'processing' AND order_record.closed_at IS NULL
    ORDER BY order_record.processing_started_at, order_record.id
  LOOP
    v_slot_index := v_processing.slot_number;
    v_duration := public.swiftpress_order_duration_seconds(v_processing.id);
    IF v_slot_index <= v_capacity THEN
      IF v_duration IS NULL OR v_processing.processing_started_at IS NULL THEN
        v_slots[v_slot_index] := NULL;
        v_ready_at := NULL;
      ELSE
        v_ready_at := public.swiftpress_branch_advance_productive_seconds(p_branch_id,v_processing.processing_started_at,v_duration);
        v_slots[v_slot_index] := public.swiftpress_branch_next_opening(p_branch_id,greatest(v_now,v_ready_at));
      END IF;
    END IF;

    INSERT INTO public.order_estimates (
      order_id, branch_id, queue_lane, calculation_mode, status,
      queue_wait_seconds, job_duration_seconds,
      earliest_ready_at, latest_ready_at, unavailable_reason,
      calculation_snapshot, calculated_at
    ) VALUES (
      v_processing.id, p_branch_id, 'standard', 'queue_based',
      (CASE WHEN v_ready_at IS NULL THEN 'unavailable' ELSE 'available' END)::public.estimate_status,
      0, COALESCE(v_duration, 0), v_ready_at, v_ready_at,
      CASE WHEN v_ready_at IS NULL THEN 'missing_etc_baseline' END,
      pg_catalog.jsonb_build_object(
        'standard_processing_capacity', v_capacity,
        'virtual_slot', v_processing.slot_number,
        'processing_started_at', v_processing.processing_started_at,
        'job_duration_seconds', COALESCE(v_duration, 0)
      ),
      v_now
    )
    ON CONFLICT (order_id) DO UPDATE SET
      status = EXCLUDED.status,
      queue_wait_seconds = EXCLUDED.queue_wait_seconds,
      job_duration_seconds = EXCLUDED.job_duration_seconds,
      earliest_ready_at = EXCLUDED.earliest_ready_at,
      latest_ready_at = EXCLUDED.latest_ready_at,
      unavailable_reason = EXCLUDED.unavailable_reason,
      calculation_snapshot = EXCLUDED.calculation_snapshot,
      calculated_at = EXCLUDED.calculated_at;
  END LOOP;

  FOR v_recent IN
    SELECT order_record.order_type
    FROM public.orders AS order_record
    WHERE order_record.branch_id = p_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.processing_started_at IS NOT NULL
    ORDER BY order_record.processing_started_at DESC, order_record.id DESC
    LIMIT 5
  LOOP
    EXIT WHEN v_recent.order_type <> 'walk_in';
    v_walk_in_streak := v_walk_in_streak + 1;
  END LOOP;

  SELECT pg_catalog.count(*)
  INTO v_remaining
  FROM public.queue_entries AS queue_record
  JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
  WHERE queue_record.branch_id = p_branch_id
    AND queue_record.queue_lane = 'standard'
    AND queue_record.removed_at IS NULL
    AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print');

  FOR v_iteration IN 1..v_remaining LOOP
    IF v_walk_in_streak >= 5 AND EXISTS (
      SELECT 1
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = p_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
    ) THEN
      SELECT queue_record.order_id, queue_record.position, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = p_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY queue_record.position, queue_record.id
      LIMIT 1;
    ELSE
      SELECT queue_record.order_id, queue_record.position, order_record.order_type
      INTO v_entry
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = p_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed' AND order_record.closed_at IS NULL
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
        AND NOT (queue_record.order_id = ANY(v_scheduled))
      ORDER BY
        CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
        queue_record.position,
        queue_record.id
      LIMIT 1;
    END IF;

    EXIT WHEN v_entry.order_id IS NULL;
    v_scheduled := pg_catalog.array_append(v_scheduled, v_entry.order_id);
    IF v_entry.order_type = 'walk_in' THEN
      v_walk_in_streak := v_walk_in_streak + 1;
    ELSE
      v_walk_in_streak := 0;
    END IF;

    SELECT slot.slot_number, slot.available_at
    INTO v_slot_index, v_slot_at
    FROM pg_catalog.unnest(v_slots) WITH ORDINALITY AS slot(available_at, slot_number)
    WHERE slot.available_at IS NOT NULL
    ORDER BY slot.available_at, slot.slot_number
    LIMIT 1;

    IF v_slot_at IS NOT NULL THEN v_slot_at := public.swiftpress_branch_next_opening(p_branch_id,v_slot_at); END IF;
    v_duration := public.swiftpress_order_duration_seconds(v_entry.order_id);
    v_wait := CASE WHEN v_slot_at IS NULL THEN 0 ELSE
      greatest(extract(epoch FROM (v_slot_at - v_now))::integer, 0)
    END;

    IF v_paused OR v_duration IS NULL OR v_slot_at IS NULL THEN
      INSERT INTO public.order_estimates (
        order_id, branch_id, queue_lane, calculation_mode, status,
        queue_wait_seconds, job_duration_seconds,
        unavailable_reason, calculation_snapshot, calculated_at
      ) VALUES (
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'unavailable'::public.estimate_status,
        v_wait, COALESCE(v_duration, 0),
        CASE WHEN v_paused THEN 'branch_queue_paused' ELSE 'missing_etc_baseline' END,
        pg_catalog.jsonb_build_object(
          'standard_processing_capacity', v_capacity,
          'virtual_slot', v_slot_index,
          'queue_position', v_entry.position,
          'queue_wait_seconds', v_wait,
          'job_duration_seconds', COALESCE(v_duration, 0)
        ),
        v_now
      )
      ON CONFLICT (order_id) DO UPDATE SET
        status = EXCLUDED.status,
        queue_wait_seconds = EXCLUDED.queue_wait_seconds,
        job_duration_seconds = EXCLUDED.job_duration_seconds,
        earliest_ready_at = NULL,
        latest_ready_at = NULL,
        unavailable_reason = EXCLUDED.unavailable_reason,
        calculation_snapshot = EXCLUDED.calculation_snapshot,
        calculated_at = EXCLUDED.calculated_at;

      IF NOT v_paused AND v_duration IS NULL AND v_slot_index IS NOT NULL THEN
        v_slots[v_slot_index] := NULL;
      END IF;
    ELSE
      v_ready_at := public.swiftpress_branch_advance_productive_seconds(p_branch_id,v_slot_at,v_duration);
      INSERT INTO public.order_estimates (
        order_id, branch_id, queue_lane, calculation_mode, status,
        queue_wait_seconds, job_duration_seconds,
        earliest_ready_at, latest_ready_at,
        calculation_snapshot, calculated_at
      ) VALUES (
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'available'::public.estimate_status,
        v_wait, v_duration, v_ready_at, v_ready_at,
        pg_catalog.jsonb_build_object(
          'standard_processing_capacity', v_capacity,
          'virtual_slot', v_slot_index,
          'queue_position', v_entry.position,
          'queue_wait_seconds', v_wait,
          'job_duration_seconds', v_duration
        ),
        v_now
      )
      ON CONFLICT (order_id) DO UPDATE SET
        status = EXCLUDED.status,
        queue_wait_seconds = EXCLUDED.queue_wait_seconds,
        job_duration_seconds = EXCLUDED.job_duration_seconds,
        earliest_ready_at = EXCLUDED.earliest_ready_at,
        latest_ready_at = EXCLUDED.latest_ready_at,
        unavailable_reason = NULL,
        calculation_snapshot = EXCLUDED.calculation_snapshot,
        calculated_at = EXCLUDED.calculated_at;

      v_slots[v_slot_index] := public.swiftpress_branch_next_opening(p_branch_id,v_ready_at);
    END IF;

    v_entry := NULL;
    v_slot_index := NULL;
    v_slot_at := NULL;
  END LOOP;
END;
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_reliability_old_estimates_309(uuid,timestamptz) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
CREATE FUNCTION pg_temp.compare_estimates_309(branch uuid,at_time timestamptz) RETURNS boolean LANGUAGE plpgsql AS $compare$
DECLARE expected jsonb; actual jsonb;
BEGIN
 BEGIN
  PERFORM public.swiftpress_reliability_old_estimates_309(branch,at_time);
  SELECT coalesce(jsonb_agg(to_jsonb(e)-'id'-'created_at'-'updated_at' ORDER BY order_id),'[]'::jsonb) INTO expected FROM public.order_estimates e WHERE branch_id=branch;
  RAISE EXCEPTION 'Rollback baseline estimate writes' USING ERRCODE='P0099';
 EXCEPTION WHEN SQLSTATE 'P0099' THEN NULL; END;
 PERFORM public.swiftpress_recalculate_standard_estimates_at(branch,at_time);
 SELECT coalesce(jsonb_agg(to_jsonb(e)-'id'-'created_at'-'updated_at' ORDER BY order_id),'[]'::jsonb) INTO actual FROM public.order_estimates e WHERE branch_id=branch;
 RETURN expected IS NOT DISTINCT FROM actual;
END $compare$;
GRANT EXECUTE ON FUNCTION pg_temp.compare_estimates_309(uuid,timestamptz) TO swiftpress_registered_order_owner;
GRANT SELECT ON queue_307_branches TO swiftpress_registered_order_owner;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='A'),'2026-12-07 01:00:00+00'),'Exact estimate parity branch A at 2026-12-07 01:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='B'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='B'),'2026-12-07 01:00:00+00'),'Exact estimate parity branch B at 2026-12-07 01:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='C'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='C'),'2026-12-07 01:00:00+00'),'Exact estimate parity branch C at 2026-12-07 01:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='D'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='D'),'2026-12-07 01:00:00+00'),'Exact estimate parity branch D at 2026-12-07 01:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='E'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='E'),'2026-12-07 01:00:00+00'),'Exact estimate parity branch E at 2026-12-07 01:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='F'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='F'),'2026-12-07 01:00:00+00'),'Exact estimate parity branch F at 2026-12-07 01:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='A'),'2026-12-07 04:30:00+00'),'Exact estimate parity branch A at 2026-12-07 04:30:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='B'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='B'),'2026-12-07 04:30:00+00'),'Exact estimate parity branch B at 2026-12-07 04:30:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='C'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='C'),'2026-12-07 04:30:00+00'),'Exact estimate parity branch C at 2026-12-07 04:30:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='D'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='D'),'2026-12-07 04:30:00+00'),'Exact estimate parity branch D at 2026-12-07 04:30:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='E'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='E'),'2026-12-07 04:30:00+00'),'Exact estimate parity branch E at 2026-12-07 04:30:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='F'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='F'),'2026-12-07 04:30:00+00'),'Exact estimate parity branch F at 2026-12-07 04:30:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='A'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='A'),'2026-12-07 13:00:00+00'),'Exact estimate parity branch A at 2026-12-07 13:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='B'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='B'),'2026-12-07 13:00:00+00'),'Exact estimate parity branch B at 2026-12-07 13:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='C'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='C'),'2026-12-07 13:00:00+00'),'Exact estimate parity branch C at 2026-12-07 13:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='D'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='D'),'2026-12-07 13:00:00+00'),'Exact estimate parity branch D at 2026-12-07 13:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='E'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='E'),'2026-12-07 13:00:00+00'),'Exact estimate parity branch E at 2026-12-07 13:00:00+00');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='F'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='F'),'2026-12-07 13:00:00+00'),'Exact estimate parity branch F at 2026-12-07 13:00:00+00');
RESET ROLE;
ALTER TABLE public.branches DISABLE TRIGGER USER;
UPDATE public.branches SET queue_paused=true,queue_paused_at=now(),queue_paused_by=(SELECT admin_id FROM queue_307_branches WHERE label='B') WHERE id=(SELECT branch_id FROM queue_307_branches WHERE label='B');
ALTER TABLE public.branches ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='B'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='B'),'2026-12-07 01:00:00+00'),'Exact estimate parity with queue_paused=true');
RESET ROLE;
ALTER TABLE public.branches DISABLE TRIGGER USER;
UPDATE public.branches SET is_active=false WHERE id=(SELECT branch_id FROM queue_307_branches WHERE label='C');
ALTER TABLE public.branches ENABLE TRIGGER USER;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT admin_id FROM queue_307_branches WHERE label='C'),'role','authenticated')::text,true);
SET LOCAL ROLE swiftpress_registered_order_owner;
SELECT ok(pg_temp.compare_estimates_309((SELECT branch_id FROM queue_307_branches WHERE label='C'),'2026-12-07 01:00:00+00'),'Exact estimate parity with is_active=false');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
