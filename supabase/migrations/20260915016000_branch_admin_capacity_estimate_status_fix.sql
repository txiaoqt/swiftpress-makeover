-- Correct only enum typing for values written to public.order_estimates.status.
-- Capacity, fairness, virtual-slot scheduling, duration formulas, and snapshots are unchanged.

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_recalculate_standard_estimates(p_branch_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_paused boolean;
  v_capacity integer;
  v_now timestamptz := pg_catalog.clock_timestamp();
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

  SELECT queue_paused, standard_processing_capacity
  INTO v_paused, v_capacity
  FROM public.branches
  WHERE id = p_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress branch is unavailable' USING ERRCODE = 'P0002';
  END IF;

  v_slots := pg_catalog.array_fill(v_now, ARRAY[v_capacity]);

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
        v_ready_at := v_processing.processing_started_at
          + pg_catalog.make_interval(secs => v_duration);
        v_slots[v_slot_index] := greatest(v_now, v_ready_at);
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
      v_ready_at := v_slot_at + pg_catalog.make_interval(secs => v_duration);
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

      v_slots[v_slot_index] := v_ready_at;
    END IF;

    v_entry := NULL;
    v_slot_index := NULL;
    v_slot_at := NULL;
  END LOOP;
END;
$function$;

RESET ROLE;

ALTER FUNCTION public.swiftpress_recalculate_standard_estimates(uuid)
  OWNER TO swiftpress_registered_order_owner;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

NOTIFY pgrst, 'reload schema';

