-- Eliminate repeated waiting-queue scans inside protected estimate mutation.
-- Existing branch lock, durations, productive hours, fairness and all writes remain.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
CREATE TEMP TABLE estimates_reliability_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE estimates_reliability_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE estimates_reliability_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR (SELECT md5(replace(prosrc,chr(13),'')) FROM pg_proc WHERE oid='public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)'::regprocedure)<>'16552a3f8b2e6b33e5cc4eb2ed74fa06'
 OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR (SELECT array_agg(enumlabel::text ORDER BY enumlabel) FROM pg_enum WHERE enumtypid='public.order_type'::regtype)<>ARRAY['registered','walk_in']::text[]
 THEN RAISE EXCEPTION 'Estimate correction baseline requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_recalculate_standard_estimates_at(p_branch_id uuid, p_now timestamp with time zone)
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
  v_walkins jsonb;
  v_registered jsonb;
  v_walkin_index integer := 0;
  v_registered_index integer := 0;
  v_selected jsonb;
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

  -- The branch advisory lock above serializes queue mutations. Estimate writes
  -- do not change queue membership; capture the two FIFO lists once.
  SELECT coalesce(jsonb_agg(jsonb_build_object('order_id',q.order_id,'position',q.position,'order_type',o.order_type)
      ORDER BY q.position,q.id) FILTER(WHERE o.order_type='walk_in'),'[]'::jsonb),
    coalesce(jsonb_agg(jsonb_build_object('order_id',q.order_id,'position',q.position,'order_type',o.order_type)
      ORDER BY q.position,q.id) FILTER(WHERE o.order_type='registered'),'[]'::jsonb)
  INTO v_walkins,v_registered
  FROM public.queue_entries q JOIN public.orders o ON o.id=q.order_id
  WHERE q.branch_id=p_branch_id AND q.queue_lane='standard' AND q.removed_at IS NULL
    AND o.status='confirmed' AND o.closed_at IS NULL
    AND o.service_code IN ('bw_print','colored_print','book_binding','photo_print');
  v_remaining:=jsonb_array_length(v_walkins)+jsonb_array_length(v_registered);
  FOR v_iteration IN 1..v_remaining LOOP
    IF v_walk_in_streak>=5 AND v_registered_index<jsonb_array_length(v_registered) THEN
      v_selected:=v_registered->v_registered_index;v_registered_index:=v_registered_index+1;
    ELSIF v_walkin_index<jsonb_array_length(v_walkins) THEN
      v_selected:=v_walkins->v_walkin_index;v_walkin_index:=v_walkin_index+1;
    ELSE
      v_selected:=v_registered->v_registered_index;v_registered_index:=v_registered_index+1;
    END IF;
    SELECT (v_selected->>'order_id')::uuid AS order_id,(v_selected->>'position')::integer AS position,
      (v_selected->>'order_type')::public.order_type AS order_type INTO v_entry;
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
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM estimates_reliability_members) UNION ALL (SELECT * FROM estimates_reliability_members EXCEPT SELECT * FROM pg_auth_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM estimates_reliability_schema)
 OR EXISTS(SELECT 1 FROM estimates_reliability_functions old JOIN pg_proc p USING(oid)
   WHERE CASE WHEN p.oid='public.swiftpress_recalculate_standard_estimates_at(uuid,timestamptz)'::regprocedure
     THEN old.metadata-'prosrc' IS DISTINCT FROM to_jsonb(p)-'prosrc'
     ELSE old.metadata IS DISTINCT FROM to_jsonb(p) END)
 THEN RAISE EXCEPTION 'Estimate correction changed protected authority or unrelated function' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
