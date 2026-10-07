BEGIN;

-- Unapplied parallel compatibility delta: direct final state, no temporary table.
-- Preserve canonical protected owner metadata and Supabase ADMIN-only membership.
DO $preflight$
BEGIN
  IF pg_catalog.to_regprocedure('public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)') IS NOT NULL
     OR EXISTS (SELECT 1 FROM pg_catalog.pg_attribute
       WHERE attrelid='public.branches'::regclass AND attname='operating_hours' AND NOT attisdropped) THEN
    RAISE EXCEPTION 'Branch hours contract already exists' USING ERRCODE='55000';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_proc
    WHERE oid='public.swiftpress_recalculate_standard_estimates(uuid)'::regprocedure
      AND (proowner<>'swiftpress_registered_order_owner'::regrole OR NOT prosecdef
        OR provolatile<>'v' OR proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog'])) THEN
    RAISE EXCEPTION 'Standard scheduler metadata differs from canonical' USING ERRCODE='55000';
  END IF;
  IF pg_catalog.has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
     OR EXISTS (SELECT 1 FROM pg_catalog.pg_auth_members
       WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole
         AND (grantor='postgres'::regrole OR inherit_option OR set_option)) THEN
    RAISE EXCEPTION 'Standard scheduler owner authority differs from canonical' USING ERRCODE='55000';
  END IF;
END;
$preflight$;

CREATE FUNCTION public.swiftpress_valid_branch_operating_hours(p_hours jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $function$
DECLARE day integer; entry jsonb; n integer;
BEGIN
  IF pg_catalog.jsonb_typeof(p_hours) IS DISTINCT FROM 'object' THEN RETURN false; END IF;
  SELECT count(*) INTO n FROM pg_catalog.jsonb_object_keys(p_hours);
  IF n<>7 THEN RETURN false; END IF;
  FOR day IN 1..7 LOOP
    IF NOT p_hours ? day::text THEN RETURN false; END IF;
    entry:=p_hours->day::text;
    IF pg_catalog.jsonb_typeof(entry)='null' THEN CONTINUE; END IF;
    IF pg_catalog.jsonb_typeof(entry) IS DISTINCT FROM 'object'
       OR NOT entry ? 'open' OR NOT entry ? 'close'
       OR pg_catalog.jsonb_typeof(entry->'open') IS DISTINCT FROM 'string'
       OR pg_catalog.jsonb_typeof(entry->'close') IS DISTINCT FROM 'string'
       OR entry->>'open' !~ '^(([01][0-9]|2[0-3]):[0-5][0-9]|24:00)$'
       OR entry->>'close' !~ '^(([01][0-9]|2[0-3]):[0-5][0-9]|24:00)$'
       OR (entry->>'open')::time >= (entry->>'close')::time
    THEN RETURN false; END IF;
    SELECT count(*) INTO n FROM pg_catalog.jsonb_object_keys(entry);
    IF n<>2 THEN RETURN false; END IF;
  END LOOP;
  RETURN true;
EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN false;
END;
$function$;
REVOKE ALL ON FUNCTION public.swiftpress_valid_branch_operating_hours(jsonb)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_valid_branch_operating_hours(jsonb)
  TO swiftpress_super_admin_branch_owner,swiftpress_function_owner;

ALTER TABLE public.branches ADD COLUMN operating_hours jsonb NOT NULL DEFAULT
  '{"1":{"open":"08:00","close":"18:00"},"2":{"open":"08:00","close":"18:00"},"3":{"open":"08:00","close":"18:00"},"4":{"open":"08:00","close":"18:00"},"5":{"open":"08:00","close":"18:00"},"6":{"open":"08:00","close":"18:00"},"7":null}'::jsonb;
ALTER TABLE public.branches ADD CONSTRAINT branches_operating_hours_valid_check
  CHECK (public.swiftpress_valid_branch_operating_hours(operating_hours));
COMMENT ON COLUMN public.branches.operating_hours IS
  'Authoritative ISO weekday schedule; null is closed. Times are local Asia/Manila and intervals are [open,close).';

CREATE OR REPLACE FUNCTION public.swiftpress_branch_is_open(p_branch_id uuid,p_at timestamptz)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
  SELECT COALESCE((
    SELECT b.is_active AND pg_catalog.jsonb_typeof(
      b.operating_hours->EXTRACT(isodow FROM pg_catalog.timezone('Asia/Manila',p_at))::integer::text)='object'
      AND pg_catalog.timezone('Asia/Manila',p_at)::time >=
        (b.operating_hours->EXTRACT(isodow FROM pg_catalog.timezone('Asia/Manila',p_at))::integer::text->>'open')::time
      AND pg_catalog.timezone('Asia/Manila',p_at)::time <
        (b.operating_hours->EXTRACT(isodow FROM pg_catalog.timezone('Asia/Manila',p_at))::integer::text->>'close')::time
    FROM public.branches b WHERE b.id=p_branch_id
  ),false);
$function$;

CREATE OR REPLACE FUNCTION public.swiftpress_branch_next_opening(p_branch_id uuid,p_at timestamptz)
RETURNS timestamptz LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE
  local_day date := pg_catalog.timezone('Asia/Manila',p_at)::date;
  offset_day integer;
  hours jsonb;
  entry jsonb;
  opening timestamptz;
  closing timestamptz;
BEGIN
  SELECT operating_hours INTO hours FROM public.branches WHERE id=p_branch_id AND is_active;
  IF p_at IS NULL OR hours IS NULL OR NOT EXISTS(
    SELECT 1 FROM pg_catalog.jsonb_each(hours) x WHERE pg_catalog.jsonb_typeof(x.value)='object')
  THEN RAISE EXCEPTION 'Branch operating schedule unavailable' USING ERRCODE='55000'; END IF;
  FOR offset_day IN 0..7 LOOP
    entry:=hours->EXTRACT(isodow FROM local_day+offset_day)::integer::text;
    IF pg_catalog.jsonb_typeof(entry)='object' THEN
      opening:=((local_day+offset_day)+(entry->>'open')::time) AT TIME ZONE 'Asia/Manila';
      closing:=((local_day+offset_day)+(entry->>'close')::time) AT TIME ZONE 'Asia/Manila';
      IF p_at<opening THEN RETURN opening; END IF;
      IF p_at<closing THEN RETURN p_at; END IF;
    END IF;
  END LOOP;
  RAISE EXCEPTION 'Branch next opening unavailable' USING ERRCODE='55000';
END;
$function$;

CREATE OR REPLACE FUNCTION public.swiftpress_branch_advance_productive_seconds(
  p_branch_id uuid,p_at timestamptz,p_seconds integer)
RETURNS timestamptz LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE
  cursor_at timestamptz:=p_at;
  remaining numeric:=p_seconds;
  closing timestamptz;
  entry jsonb;
  hours jsonb;
  available numeric;
  iterations integer:=0;
BEGIN
  IF p_seconds IS NULL OR p_seconds<0 THEN
    RAISE EXCEPTION 'Invalid productive duration' USING ERRCODE='22023'; END IF;
  SELECT operating_hours INTO hours FROM public.branches WHERE id=p_branch_id AND is_active;
  cursor_at:=public.swiftpress_branch_next_opening(p_branch_id,cursor_at);
  IF remaining=0 THEN RETURN cursor_at; END IF;
  LOOP
    iterations:=iterations+1;
    IF iterations>100000 THEN RAISE EXCEPTION 'Productive duration exceeds scheduling limit' USING ERRCODE='22023'; END IF;
    entry:=hours->EXTRACT(isodow FROM pg_catalog.timezone('Asia/Manila',cursor_at))::integer::text;
    closing:=(pg_catalog.timezone('Asia/Manila',cursor_at)::date+(entry->>'close')::time)
      AT TIME ZONE 'Asia/Manila';
    available:=EXTRACT(epoch FROM closing-cursor_at);
    IF remaining<=available THEN
      RETURN cursor_at+pg_catalog.make_interval(secs=>remaining::double precision); END IF;
    remaining:=remaining-available;
    cursor_at:=public.swiftpress_branch_next_opening(p_branch_id,closing);
  END LOOP;
END;
$function$;

-- Guards apply when a Guest session, Walk-in draft or Walk-in order is created.
-- A previously placed pending order may still complete payment after closing.
CREATE FUNCTION public.swiftpress_guard_new_walk_in_during_hours()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $function$
DECLARE branch uuid;
BEGIN
  IF TG_TABLE_NAME='guest_sessions' THEN branch:=NEW.branch_id;
  ELSIF NEW.order_type='walk_in' THEN branch:=NEW.branch_id;
  ELSE RETURN NEW; END IF;
  IF NOT public.swiftpress_branch_is_open(branch,pg_catalog.clock_timestamp()) THEN
    RAISE EXCEPTION 'SwiftPress Guest ordering is unavailable outside branch operating hours'
      USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.swiftpress_guard_new_walk_in_during_hours() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER guard_guest_session_operating_hours
BEFORE INSERT ON public.guest_sessions FOR EACH ROW
EXECUTE FUNCTION public.swiftpress_guard_new_walk_in_during_hours();
CREATE TRIGGER guard_walk_in_submission_operating_hours
BEFORE INSERT ON public.order_submissions FOR EACH ROW
EXECUTE FUNCTION public.swiftpress_guard_new_walk_in_during_hours();
CREATE TRIGGER guard_walk_in_order_operating_hours
BEFORE INSERT ON public.orders FOR EACH ROW
EXECUTE FUNCTION public.swiftpress_guard_new_walk_in_during_hours();

-- New helpers/guard retain reference migration executor ownership and fixed
-- search paths. None is callable by browser or service roles.
REVOKE ALL ON FUNCTION public.swiftpress_branch_is_open(uuid,timestamptz),
  public.swiftpress_branch_next_opening(uuid,timestamptz),
  public.swiftpress_branch_advance_productive_seconds(uuid,timestamptz,integer)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_branch_next_opening(uuid,timestamptz),
  public.swiftpress_branch_advance_productive_seconds(uuid,timestamptz,integer)
  TO swiftpress_registered_order_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.swiftpress_recalculate_standard_estimates_at(p_branch_id uuid,p_now timestamptz)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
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
      AND order_record.status = 'processing'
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
    AND order_record.status = 'confirmed'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print');

  FOR v_iteration IN 1..v_remaining LOOP
    IF v_walk_in_streak >= 5 AND EXISTS (
      SELECT 1
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = p_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed'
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
        AND order_record.status = 'confirmed'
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
        AND order_record.status = 'confirmed'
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
REVOKE ALL ON FUNCTION public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)
  FROM PUBLIC,anon,authenticated,service_role;

-- CREATE OR REPLACE preserves canonical entry point ownership and existing ACL.
CREATE OR REPLACE FUNCTION public.swiftpress_recalculate_standard_estimates(p_branch_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $function$
BEGIN
  PERFORM public.swiftpress_recalculate_standard_estimates_at(p_branch_id,pg_catalog.clock_timestamp());
END;
$function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
NOTIFY pgrst, 'reload schema';
COMMIT;
