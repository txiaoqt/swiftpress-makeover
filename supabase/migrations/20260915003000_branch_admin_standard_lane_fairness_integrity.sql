BEGIN;

CREATE FUNCTION public.swiftpress_standard_lane_requires_registered(p_branch_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
  SELECT public.current_user_role() = 'branch_admin'
    AND public.current_branch_id() = p_branch_id
    AND 5 = (
      SELECT pg_catalog.count(*)
      FROM (
        SELECT order_record.order_type
        FROM public.orders AS order_record
        WHERE order_record.branch_id = p_branch_id
          AND order_record.queue_lane = 'standard'
          AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
          AND order_record.processing_started_at IS NOT NULL
        ORDER BY order_record.processing_started_at DESC
        LIMIT 5
      ) AS recent
      WHERE recent.order_type = 'walk_in'
    )
    AND EXISTS (
      SELECT 1
      FROM public.orders AS order_record
      WHERE order_record.branch_id = p_branch_id
        AND order_record.queue_lane = 'standard'
        AND order_record.status = 'confirmed'
        AND order_record.order_type = 'registered'
        AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
    );
$function$;

REVOKE ALL ON FUNCTION public.swiftpress_standard_lane_requires_registered(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_standard_lane_requires_registered(uuid)
TO swiftpress_registered_order_owner;

CREATE POLICY queue_entries_branch_admin_colored_fairness_select
ON public.queue_entries
AS RESTRICTIVE
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  CASE
    WHEN pg_catalog.current_setting('swiftpress.ba3_colored_start_fairness', true) = 'on'
      AND public.current_user_role() = 'branch_admin'
      AND branch_id = public.current_branch_id()
      AND queue_lane = 'standard'
      AND removed_at IS NULL
      AND public.swiftpress_standard_lane_requires_registered(branch_id)
    THEN EXISTS (
      SELECT 1
      FROM public.orders AS order_record
      WHERE order_record.id = queue_entries.order_id
        AND order_record.order_type = 'registered'
        AND order_record.status = 'confirmed'
        AND order_record.queue_lane = 'standard'
        AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
    )
    ELSE true
  END
);

CREATE FUNCTION public.start_next_standard_colored_print_order(p_order_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_prior_scope text;
  v_result jsonb;
BEGIN
  v_branch_id := public.current_branch_id();
  IF v_branch_id IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin' THEN
    RAISE EXCEPTION 'SwiftPress Start Processing requires an assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_prior_scope := pg_catalog.current_setting('swiftpress.ba3_colored_start_fairness', true);
  PERFORM pg_catalog.set_config('swiftpress.ba3_colored_start_fairness', 'on', true);

  BEGIN
    v_result := public.start_next_colored_print_order(p_order_id);
  EXCEPTION WHEN OTHERS THEN
    PERFORM pg_catalog.set_config(
      'swiftpress.ba3_colored_start_fairness',
      COALESCE(NULLIF(v_prior_scope, ''), 'off'),
      true
    );
    RAISE;
  END;

  PERFORM pg_catalog.set_config(
    'swiftpress.ba3_colored_start_fairness',
    COALESCE(NULLIF(v_prior_scope, ''), 'off'),
    true
  );
  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.start_next_standard_colored_print_order(uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.start_next_standard_colored_print_order(uuid)
TO authenticated;

CREATE FUNCTION public.enforce_branch_admin_standard_processing_selection()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_branch_id uuid;
  v_expected_order_id uuid;
BEGIN
  IF OLD.status = 'confirmed'
     AND NEW.status = 'processing'
     AND OLD.queue_lane = 'standard'
     AND NEW.queue_lane = 'standard'
     AND OLD.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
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

    IF EXISTS (
      SELECT 1
      FROM public.orders AS order_record
      WHERE order_record.branch_id = v_branch_id
        AND order_record.queue_lane = 'standard'
        AND order_record.status = 'processing'
        AND order_record.id <> OLD.id
    ) THEN
      RAISE EXCEPTION 'SwiftPress Standard lane already has a Processing order'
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
        AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
      ORDER BY queue_record.position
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
        AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
      ORDER BY
        CASE WHEN order_record.order_type = 'walk_in' THEN 0 ELSE 1 END,
        queue_record.position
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

REVOKE ALL ON FUNCTION public.enforce_branch_admin_standard_processing_selection()
FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER enforce_branch_admin_standard_processing_selection
BEFORE UPDATE ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.enforce_branch_admin_standard_processing_selection();

COMMENT ON FUNCTION public.swiftpress_standard_lane_requires_registered(uuid) IS
  'Read-only Branch Admin predicate for the mandatory Registered turn after five consecutive Standard-lane Walk-ins.';
COMMENT ON FUNCTION public.start_next_standard_colored_print_order(uuid) IS
  'Transaction-scoped fairness wrapper around the existing Colored Start Processing engine.';
COMMENT ON FUNCTION public.enforce_branch_admin_standard_processing_selection() IS
  'Fail-closed integrity guard for Branch Admin Confirmed-to-Processing Standard-lane transitions.';

NOTIFY pgrst, 'reload schema';

COMMIT;
