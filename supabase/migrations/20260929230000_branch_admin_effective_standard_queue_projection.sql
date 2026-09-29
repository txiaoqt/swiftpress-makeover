-- Branch Admin read authority for the effective Standard production sequence.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE FUNCTION public.get_branch_standard_queue_schedule()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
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
    AND order_record.status = 'processing';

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
    AND order_record.status = 'confirmed'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print');

  FOR v_position IN 1..v_remaining LOOP
    IF v_streak >= 5 AND EXISTS (
      SELECT 1 FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL AND order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed'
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
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed'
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
        AND order_record.queue_lane = 'standard' AND order_record.status = 'confirmed'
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

REVOKE ALL ON FUNCTION public.get_branch_standard_queue_schedule()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_standard_queue_schedule() TO authenticated;
COMMENT ON FUNCTION public.get_branch_standard_queue_schedule() IS
  'Branch-scoped effective Standard production order and immediate start eligibility for staff reads.';

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
