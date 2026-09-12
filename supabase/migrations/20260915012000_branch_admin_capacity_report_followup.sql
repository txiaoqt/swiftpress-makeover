-- SwiftPress BA-HQA continuation: capacity-aware Standard operations and safe order reads.
-- Additive only: no application table is introduced and service duration functions are unchanged.

ALTER TABLE public.branches
  ADD COLUMN standard_processing_capacity smallint NOT NULL DEFAULT 3;

ALTER TABLE public.branches
  ADD CONSTRAINT branches_standard_processing_capacity_check
  CHECK (standard_processing_capacity >= 1);

GRANT SELECT (standard_processing_capacity) ON public.branches
  TO swiftpress_registered_order_owner;

CREATE FUNCTION public.swiftpress_start_next_standard_order(
  p_order_id uuid,
  p_service_code text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_processing integer;
  v_expected_order_id uuid;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR p_service_code NOT IN ('bw_print','colored_print','book_binding','photo_print') THEN
    RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_branch_id::text || ':standard', 0)
  );

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id
    AND branch_record.is_active = true
  FOR SHARE;

  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress branch is unavailable' USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_processing
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing';

  IF v_processing >= v_capacity THEN
    RAISE EXCEPTION 'SwiftPress Standard production capacity is full'
      USING ERRCODE = '55000';
  END IF;

  IF public.swiftpress_standard_lane_requires_registered(v_branch_id) THEN
    SELECT queue_record.order_id
    INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
    WHERE queue_record.branch_id = v_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
      AND order_record.status = 'confirmed'
      AND order_record.order_type = 'registered'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    ORDER BY queue_record.position, queue_record.id
    LIMIT 1
    FOR UPDATE OF queue_record;
  ELSE
    SELECT queue_record.order_id
    INTO v_expected_order_id
    FROM public.queue_entries AS queue_record
    JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
    WHERE queue_record.branch_id = v_branch_id
      AND queue_record.queue_lane = 'standard'
      AND queue_record.removed_at IS NULL
      AND order_record.status = 'confirmed'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    ORDER BY
      CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
      queue_record.position,
      queue_record.id
    LIMIT 1
    FOR UPDATE OF queue_record;
  END IF;

  IF v_expected_order_id IS NULL OR v_expected_order_id <> p_order_id THEN
    RAISE EXCEPTION 'Only the next eligible Standard order may start Processing'
      USING ERRCODE = '55000';
  END IF;

  PERFORM 1
  FROM public.orders AS order_record
  WHERE order_record.id = p_order_id
    AND order_record.branch_id = v_branch_id
    AND order_record.service_code = p_service_code
    AND order_record.queue_lane = 'standard'
    AND order_record.status = 'confirmed'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress Standard order is unavailable' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.orders
  SET status = 'processing', processing_started_at = v_now
  WHERE id = p_order_id;

  INSERT INTO public.order_status_history (
    order_id, from_status, to_status, actor_type, changed_by, reason, changed_at
  ) VALUES (
    p_order_id, 'confirmed', 'processing', 'admin',
    public.current_profile_id(), 'Production started', v_now
  );

  UPDATE public.queue_entries
  SET removed_at = v_now, removal_reason = 'processing_started'
  WHERE order_id = p_order_id AND removed_at IS NULL;

  UPDATE public.queue_entries
  SET position = position + 1000000
  WHERE branch_id = v_branch_id
    AND queue_lane = 'standard'
    AND removed_at IS NULL;

  WITH normalized AS (
    SELECT id,
      pg_catalog.row_number() OVER (ORDER BY position, id)::integer AS next_position
    FROM public.queue_entries
    WHERE branch_id = v_branch_id
      AND queue_lane = 'standard'
      AND removed_at IS NULL
  )
  UPDATE public.queue_entries AS queue_record
  SET position = normalized.next_position
  FROM normalized
  WHERE normalized.id = queue_record.id;

  PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id);

  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id,
    'status', 'processing'
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_start_next_standard_order(uuid,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_start_next_standard_order(uuid,text)
  TO swiftpress_registered_order_owner;

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.start_next_bw_print_order(p_order_id uuid)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT public.swiftpress_start_next_standard_order(p_order_id, 'bw_print');
$function$;

CREATE OR REPLACE FUNCTION public.start_next_book_binding_order(p_order_id uuid)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT public.swiftpress_start_next_standard_order(p_order_id, 'book_binding');
$function$;

CREATE OR REPLACE FUNCTION public.start_next_photo_print_order(p_order_id uuid)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT public.swiftpress_start_next_standard_order(p_order_id, 'photo_print');
$function$;

CREATE OR REPLACE FUNCTION public.start_next_colored_print_order(p_order_id uuid)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
  SELECT public.swiftpress_start_next_standard_order(p_order_id, 'colored_print');
$function$;

RESET ROLE;

CREATE OR REPLACE FUNCTION public.enforce_branch_admin_standard_processing_selection()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_capacity integer;
  v_processing integer;
  v_expected_order_id uuid;
BEGIN
  IF OLD.status = 'confirmed'
     AND NEW.status = 'processing'
     AND OLD.queue_lane = 'standard'
     AND NEW.queue_lane = 'standard'
     AND OLD.service_code IN ('bw_print','colored_print','book_binding','photo_print')
     AND public.current_user_role() = 'branch_admin' THEN
    v_branch_id := public.current_branch_id();

    IF v_branch_id IS NULL
       OR OLD.branch_id <> v_branch_id
       OR NEW.branch_id <> v_branch_id
       OR NEW.id <> OLD.id
       OR NEW.branch_id <> OLD.branch_id
       OR NEW.service_code <> OLD.service_code
       OR NEW.queue_lane <> OLD.queue_lane
       OR NEW.order_type <> OLD.order_type THEN
      RAISE EXCEPTION 'SwiftPress Standard Processing transition is unavailable'
        USING ERRCODE = '42501';
    END IF;

    PERFORM pg_catalog.pg_advisory_xact_lock(
      pg_catalog.hashtextextended(v_branch_id::text || ':standard', 0)
    );

    SELECT branch_record.standard_processing_capacity
    INTO v_capacity
    FROM public.branches AS branch_record
    WHERE branch_record.id = v_branch_id
      AND branch_record.is_active = true;

    SELECT pg_catalog.count(*)
    INTO v_processing
    FROM public.orders AS order_record
    WHERE order_record.branch_id = v_branch_id
      AND order_record.queue_lane = 'standard'
      AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      AND order_record.status = 'processing'
      AND order_record.id <> OLD.id;

    IF v_capacity IS NULL OR v_processing >= v_capacity THEN
      RAISE EXCEPTION 'SwiftPress Standard production capacity is full'
        USING ERRCODE = '55000';
    END IF;

    IF public.swiftpress_standard_lane_requires_registered(v_branch_id) THEN
      SELECT queue_record.order_id
      INTO v_expected_order_id
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed'
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      ORDER BY queue_record.position, queue_record.id
      LIMIT 1
      FOR UPDATE OF queue_record;
    ELSE
      SELECT queue_record.order_id
      INTO v_expected_order_id
      FROM public.queue_entries AS queue_record
      JOIN public.orders AS order_record ON order_record.id = queue_record.order_id
      WHERE queue_record.branch_id = v_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
        AND order_record.status = 'confirmed'
        AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
      ORDER BY
        CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
        queue_record.position,
        queue_record.id
      LIMIT 1
      FOR UPDATE OF queue_record;
    END IF;

    IF v_expected_order_id IS NULL OR v_expected_order_id <> OLD.id THEN
      RAISE EXCEPTION 'Only the next eligible Standard order may start Processing'
        USING ERRCODE = '55000';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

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
        v_slots[v_slot_index] := pg_catalog.greatest(v_now, v_ready_at);
      END IF;
    END IF;

    INSERT INTO public.order_estimates (
      order_id, branch_id, queue_lane, calculation_mode, status,
      queue_wait_seconds, job_duration_seconds,
      earliest_ready_at, latest_ready_at, unavailable_reason,
      calculation_snapshot, calculated_at
    ) VALUES (
      v_processing.id, p_branch_id, 'standard', 'queue_based',
      CASE WHEN v_ready_at IS NULL THEN 'unavailable' ELSE 'available' END,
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
      pg_catalog.greatest(extract(epoch FROM (v_slot_at - v_now))::integer, 0)
    END;

    IF v_paused OR v_duration IS NULL OR v_slot_at IS NULL THEN
      INSERT INTO public.order_estimates (
        order_id, branch_id, queue_lane, calculation_mode, status,
        queue_wait_seconds, job_duration_seconds,
        unavailable_reason, calculation_snapshot, calculated_at
      ) VALUES (
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'unavailable',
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
        v_entry.order_id, p_branch_id, 'standard', 'queue_based', 'available',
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

CREATE FUNCTION public.refresh_standard_estimates_after_capacity_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.standard_processing_capacity IS DISTINCT FROM OLD.standard_processing_capacity THEN
    PERFORM public.swiftpress_recalculate_standard_estimates(NEW.id);
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.refresh_standard_estimates_after_capacity_change()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER refresh_standard_estimates_after_capacity_change
AFTER UPDATE OF standard_processing_capacity ON public.branches
FOR EACH ROW
EXECUTE FUNCTION public.refresh_standard_estimates_after_capacity_change();

CREATE FUNCTION public.refresh_standard_estimates_after_slot_release()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF OLD.status = 'processing'
     AND NEW.status <> 'processing'
     AND OLD.queue_lane = 'standard'
     AND OLD.service_code IN ('bw_print','colored_print','book_binding','photo_print') THEN
    PERFORM public.swiftpress_recalculate_standard_estimates(OLD.branch_id);
  END IF;
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.refresh_standard_estimates_after_slot_release()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER refresh_standard_estimates_after_slot_release
AFTER UPDATE OF status ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.refresh_standard_estimates_after_slot_release();

CREATE FUNCTION public.get_branch_standard_processing_capacity()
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
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard Operations requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT branch_record.standard_processing_capacity
  INTO v_capacity
  FROM public.branches AS branch_record
  WHERE branch_record.id = v_branch_id
    AND branch_record.is_active = true;

  IF v_capacity IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Standard Operations requires an active branch'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_in_use
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.queue_lane = 'standard'
    AND order_record.service_code IN ('bw_print','colored_print','book_binding','photo_print')
    AND order_record.status = 'processing';

  RETURN pg_catalog.jsonb_build_object('capacity', v_capacity, 'in_use', v_in_use);
END;
$function$;

REVOKE ALL ON FUNCTION public.get_branch_standard_processing_capacity()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_standard_processing_capacity()
  TO authenticated;

SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_branch_admin_orders(
  p_status text DEFAULT 'pending',
  p_service text DEFAULT NULL,
  p_order_type text DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_page integer DEFAULT 1
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_page integer;
  v_search text;
  v_total bigint;
  v_items jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR public.current_profile_id() IS NULL
     OR v_branch_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.branches
       WHERE id = v_branch_id AND is_active = true
     ) THEN
    RAISE EXCEPTION 'SwiftPress Orders requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_status IS NULL OR p_status NOT IN (
    'pending','confirmed','processing','ready_for_claiming','completed'
  ) THEN
    RAISE EXCEPTION 'SwiftPress Orders status filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_service IS NOT NULL AND p_service NOT IN (
    'bw_print','colored_print','book_binding','photo_print','tarpaulin_printing'
  ) THEN
    RAISE EXCEPTION 'SwiftPress Orders service filter is invalid' USING ERRCODE = '22023';
  END IF;
  IF p_order_type IS NOT NULL AND p_order_type NOT IN ('registered','walk_in') THEN
    RAISE EXCEPTION 'SwiftPress Orders type filter is invalid' USING ERRCODE = '22023';
  END IF;

  v_page := CASE WHEN COALESCE(p_page, 1) < 1 THEN 1 ELSE COALESCE(p_page, 1) END;
  v_search := NULLIF(pg_catalog.btrim(COALESCE(p_search, '')), '');
  IF v_search IS NOT NULL AND pg_catalog.length(v_search) > 100 THEN
    RAISE EXCEPTION 'SwiftPress Orders search is too long' USING ERRCODE = '22023';
  END IF;

  SELECT pg_catalog.count(*)
  INTO v_total
  FROM public.orders AS order_record
  WHERE order_record.branch_id = v_branch_id
    AND order_record.status::text = p_status
    AND (p_service IS NULL OR order_record.service_code = p_service)
    AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
    AND (v_search IS NULL
      OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
      OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0);

  WITH filtered AS (
    SELECT order_record.*, queue_record.queue_lane AS active_queue_lane,
      queue_record.position AS active_queue_position
    FROM public.orders AS order_record
    LEFT JOIN public.queue_entries AS queue_record
      ON queue_record.order_id = order_record.id
     AND queue_record.branch_id = v_branch_id
     AND queue_record.removed_at IS NULL
    WHERE order_record.branch_id = v_branch_id
      AND order_record.status::text = p_status
      AND (p_service IS NULL OR order_record.service_code = p_service)
      AND (p_order_type IS NULL OR order_record.order_type::text = p_order_type)
      AND (v_search IS NULL
        OR pg_catalog.strpos(pg_catalog.lower(order_record.order_reference), pg_catalog.lower(v_search)) > 0
        OR pg_catalog.strpos(pg_catalog.lower(order_record.customer_display_name_snapshot), pg_catalog.lower(v_search)) > 0)
    ORDER BY
      CASE WHEN p_status <> 'completed' THEN order_record.created_at END ASC,
      CASE WHEN p_status <> 'completed' THEN order_record.id END ASC,
      CASE WHEN p_status = 'completed' THEN order_record.completed_at END DESC NULLS LAST,
      CASE WHEN p_status = 'completed' THEN order_record.created_at END DESC,
      CASE WHEN p_status = 'completed' THEN order_record.id END DESC
    LIMIT 25 OFFSET ((v_page - 1) * 25)
  )
  SELECT COALESCE(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', filtered.id,
    'order_reference', filtered.order_reference,
    'customer_display_name', filtered.customer_display_name_snapshot,
    'order_type', filtered.order_type,
    'service_code', filtered.service_code,
    'service_display_name', filtered.service_display_name_snapshot,
    'total_amount', filtered.total_amount,
    'quantity', filtered.quantity,
    'total_pages', filtered.total_pages,
    'paper_size', filtered.paper_size,
    'created_at', filtered.created_at,
    'status', filtered.status,
    'queue_lane', filtered.active_queue_lane,
    'queue_position', filtered.active_queue_position
  ) ORDER BY
    CASE WHEN p_status <> 'completed' THEN filtered.created_at END ASC,
    CASE WHEN p_status <> 'completed' THEN filtered.id END ASC,
    CASE WHEN p_status = 'completed' THEN filtered.completed_at END DESC NULLS LAST,
    CASE WHEN p_status = 'completed' THEN filtered.created_at END DESC,
    CASE WHEN p_status = 'completed' THEN filtered.id END DESC
  ), '[]'::jsonb)
  INTO v_items
  FROM filtered;

  RETURN pg_catalog.jsonb_build_object(
    'items', v_items,
    'total_count', v_total,
    'current_page', v_page,
    'page_size', 25,
    'total_pages', CASE WHEN v_total = 0 THEN 0
      ELSE pg_catalog.ceil(v_total / 25.0)::integer END
  );
END;
$function$;

COMMENT ON FUNCTION public.swiftpress_recalculate_standard_estimates(uuid) IS
  'Recalculates Standard estimates with branch-scoped virtual capacity slots without changing job durations.';
COMMENT ON FUNCTION public.get_branch_admin_orders(text,text,text,text,integer) IS
  'Returns branch-safe paginated orders, oldest-first for active work and recent-first for completed history, with current queue projection.';

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;

COMMENT ON COLUMN public.branches.standard_processing_capacity IS
  'Maximum simultaneous Processing orders in this branch Standard lane; default three.';
COMMENT ON FUNCTION public.swiftpress_start_next_standard_order(uuid,text) IS
  'Protected shared Standard start engine preserving branch lock, capacity, and next-eligible fairness.';
COMMENT ON FUNCTION public.get_branch_standard_processing_capacity() IS
  'Returns the assigned Branch Admin branch Standard capacity and current slots in use.';
