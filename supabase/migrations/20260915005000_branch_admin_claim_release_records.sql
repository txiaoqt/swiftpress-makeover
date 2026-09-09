BEGIN;

CREATE FUNCTION public.suppress_registered_notification_for_walk_in_completed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.customer_id IS NULL
     AND NEW.order_id IS NOT NULL
     AND NEW.type = 'completed'
     AND public.current_user_role() = 'branch_admin'
     AND EXISTS (
       SELECT 1
       FROM public.orders AS order_record
       WHERE order_record.id = NEW.order_id
         AND order_record.branch_id = public.current_branch_id()
         AND order_record.order_type = 'walk_in'
         AND order_record.customer_id IS NULL
         AND order_record.guest_session_id IS NOT NULL
         AND order_record.queue_lane = 'standard'
         AND order_record.status = 'completed'
         AND order_record.service_code IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
     ) THEN
    RETURN NULL;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.suppress_registered_notification_for_walk_in_completed()
FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER suppress_registered_notification_for_walk_in_completed
BEFORE INSERT ON public.notifications
FOR EACH ROW
EXECUTE FUNCTION public.suppress_registered_notification_for_walk_in_completed();

CREATE FUNCTION public.throttle_branch_admin_claim_verification()
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_branch_id uuid;
BEGIN
  v_profile_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();

  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR v_profile_id IS NULL
     OR v_branch_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress claim verification is unavailable'
      USING ERRCODE = '42501';
  END IF;

  -- The existing protected context reader independently proves that the
  -- profile exists, is active, is a Branch Admin, and has this active branch.
  PERFORM public.get_branch_admin_context();

  IF NOT pg_catalog.pg_try_advisory_xact_lock(
    pg_catalog.hashtextextended(v_branch_id::text || ':claim-verification', 0)
  ) THEN
    RAISE EXCEPTION 'SwiftPress claim verification is temporarily rate limited'
      USING ERRCODE = '55000';
  END IF;

  PERFORM pg_catalog.pg_sleep(1);
END;
$function$;

REVOKE ALL ON FUNCTION public.throttle_branch_admin_claim_verification()
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.throttle_branch_admin_claim_verification()
TO authenticated;

CREATE FUNCTION public.get_branch_admin_release_records(p_page integer DEFAULT 1)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_profile_id uuid;
  v_branch_id uuid;
  v_page integer;
  v_total bigint;
  v_items jsonb;
BEGIN
  v_profile_id := public.current_profile_id();
  v_branch_id := public.current_branch_id();

  IF public.current_user_role() IS DISTINCT FROM 'branch_admin'
     OR v_profile_id IS NULL
     OR v_branch_id IS NULL
     OR NOT EXISTS (
       SELECT 1
       FROM public.profiles AS profile_record
       JOIN public.branches AS branch_record ON branch_record.id = profile_record.branch_id
       WHERE profile_record.id = v_profile_id
         AND profile_record.role = 'branch_admin'
         AND profile_record.is_active = true
         AND profile_record.branch_id = v_branch_id
         AND branch_record.is_active = true
     ) THEN
    RAISE EXCEPTION 'SwiftPress Release Records requires an active assigned Branch Admin'
      USING ERRCODE = '42501';
  END IF;

  v_page := CASE WHEN COALESCE(p_page, 1) < 1 THEN 1 ELSE COALESCE(p_page, 1) END;

  SELECT pg_catalog.count(*)
  INTO v_total
  FROM public.release_records AS release_record
  WHERE release_record.branch_id = v_branch_id;

  SELECT COALESCE(pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object(
      'id', page_record.id,
      'order_id', page_record.order_id,
      'order_reference', page_record.order_reference_snapshot,
      'customer_display_name', page_record.customer_display_name_snapshot,
      'order_type', page_record.order_type_snapshot,
      'action_type', page_record.action_type,
      'verification_method', page_record.verification_method,
      'occurred_at', page_record.occurred_at
    ) ORDER BY page_record.occurred_at DESC, page_record.id DESC
  ), '[]'::jsonb)
  INTO v_items
  FROM (
    SELECT release_record.id, release_record.order_id,
      release_record.order_reference_snapshot,
      release_record.customer_display_name_snapshot,
      release_record.order_type_snapshot,
      release_record.action_type,
      release_record.verification_method,
      release_record.occurred_at
    FROM public.release_records AS release_record
    WHERE release_record.branch_id = v_branch_id
    ORDER BY release_record.occurred_at DESC, release_record.id DESC
    LIMIT 25 OFFSET ((v_page - 1) * 25)
  ) AS page_record;

  RETURN pg_catalog.jsonb_build_object(
    'items', v_items,
    'total_count', v_total,
    'current_page', v_page,
    'page_size', 25,
    'total_pages', CASE WHEN v_total = 0 THEN 0 ELSE pg_catalog.ceil(v_total / 25.0)::integer END
  );
END;
$function$;

ALTER FUNCTION public.get_branch_admin_release_records(integer) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.get_branch_admin_release_records(integer)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_branch_admin_release_records(integer)
TO authenticated;

COMMENT ON FUNCTION public.get_branch_admin_release_records(integer) IS
  'Human-approved narrow postgres-owned reader for safe assigned-branch Branch Admin release records.';

NOTIFY pgrst, 'reload schema';

COMMIT;
