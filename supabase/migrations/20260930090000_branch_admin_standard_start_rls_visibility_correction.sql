-- Additive correction: preserve full Standard queue visibility during protected Start mutation.
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.swiftpress_start_next_standard_order(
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
  v_queue_row record;
  v_next_position integer;
  v_removed_count bigint;
  v_prior_fairness_scope text;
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
    AND branch_record.is_active = true;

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

  -- Selection is complete. Disable the legacy Colored SELECT shim before the
  -- fifth Walk-in transition can hide active queue rows from this owner.
  v_prior_fairness_scope := pg_catalog.current_setting('swiftpress.ba3_colored_start_fairness', true);
  PERFORM pg_catalog.set_config('swiftpress.ba3_colored_start_fairness', 'off', true);
  BEGIN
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
    WHERE order_id = p_order_id
      AND branch_id = v_branch_id
      AND queue_lane = 'standard'
      AND removed_at IS NULL;
    GET DIAGNOSTICS v_removed_count = ROW_COUNT;
    IF v_removed_count <> 1 THEN
      RAISE EXCEPTION 'SwiftPress Standard queue removal failed'
        USING ERRCODE = '55000';
    END IF;

    -- Ascending, row-at-a-time assignment only enters an already vacant position.
    -- The branch Standard advisory transaction lock above serializes lane mutation.
    v_next_position := 0;
    FOR v_queue_row IN
      SELECT queue_record.id, queue_record.position
      FROM public.queue_entries AS queue_record
      WHERE queue_record.branch_id = v_branch_id
        AND queue_record.queue_lane = 'standard'
        AND queue_record.removed_at IS NULL
      ORDER BY queue_record.position, queue_record.id
    LOOP
      v_next_position := v_next_position + 1;
      IF v_queue_row.position <> v_next_position THEN
        UPDATE public.queue_entries AS queue_record
        SET position = v_next_position
        WHERE queue_record.id = v_queue_row.id;
      END IF;
    END LOOP;

    PERFORM public.swiftpress_recalculate_standard_estimates(v_branch_id);
  EXCEPTION WHEN OTHERS THEN
    PERFORM pg_catalog.set_config(
      'swiftpress.ba3_colored_start_fairness',
      COALESCE(v_prior_fairness_scope, ''),
      true
    );
    RAISE;
  END;

  PERFORM pg_catalog.set_config(
    'swiftpress.ba3_colored_start_fairness',
    COALESCE(v_prior_fairness_scope, ''),
    true
  );
  RETURN pg_catalog.jsonb_build_object(
    'order_id', p_order_id,
    'status', 'processing'
  );
END;
$function$;

RESET ROLE;
ALTER FUNCTION public.swiftpress_start_next_standard_order(uuid,text)
  OWNER TO swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
NOTIFY pgrst, 'reload schema';
