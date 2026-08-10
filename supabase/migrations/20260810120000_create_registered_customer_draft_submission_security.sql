BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Protected Registered-Customer draft submission foundation.
--
-- This migration establishes the first application-table RLS
-- boundary and exposes one narrow authenticated creation RPC.
-- Browser-facing roles retain no direct base-table privileges.
-- ============================================================

ALTER TABLE public.order_submissions
  ENABLE ROW LEVEL SECURITY;

CREATE POLICY order_submissions_registered_customer_select_own
ON public.order_submissions
FOR SELECT
TO authenticated
USING (
  public.current_user_role() =
    'customer'::public.user_role
  AND order_type =
    'registered'::public.order_type
  AND customer_id = public.current_profile_id()
);

CREATE POLICY order_submissions_protected_owner_insert_registered
ON public.order_submissions
FOR INSERT
TO swiftpress_function_owner
WITH CHECK (
  public.current_user_role() =
    'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type =
    'registered'::public.order_type
  AND guest_session_id IS NULL
  AND EXISTS (
    SELECT 1
    FROM public.branches AS branch_record
    WHERE branch_record.id = branch_id
      AND branch_record.is_active = true
  )
  AND EXISTS (
    SELECT 1
    FROM public.public_service_catalog AS service_record
    WHERE service_record.code = service_code
      AND service_record.allows_registered_orders = true
  )
  AND status = 'draft'::public.submission_status
  AND book_title_line_count = 0
  AND book_name_count = 0
  AND quantity = 1
  AND total_pages IS NULL
  AND subtotal_amount = 0.00
  AND finishing_amount = 0.00
  AND addon_amount = 0.00
  AND total_amount = 0.00
  AND calculation_snapshot = '{}'::pg_catalog.jsonb
  AND uses_provisional_configuration = false
  AND branch_locked_at IS NULL
  AND configuration_locked_at IS NULL
  AND expires_at IS NULL
);

GRANT SELECT (
  code,
  is_active
)
ON TABLE public.services
TO swiftpress_function_owner;

GRANT SELECT (
  code,
  allows_registered_orders
)
ON TABLE public.public_service_catalog
TO swiftpress_function_owner;

GRANT INSERT (
  id,
  branch_id,
  customer_id,
  service_code,
  order_type
)
ON TABLE public.order_submissions
TO swiftpress_function_owner;

CREATE FUNCTION public.create_registered_customer_submission(
  p_branch_id uuid,
  p_service_code text
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_branch_is_active boolean;
  v_service_is_active boolean;
  v_service_allows_registered_orders boolean;
  v_submission_id uuid := pg_catalog.gen_random_uuid();
BEGIN
  v_customer_id := public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress draft creation requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_branch_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress branch identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT branch_record.is_active
  INTO v_branch_is_active
  FROM public.branches AS branch_record
  WHERE branch_record.id = p_branch_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress branch %s does not exist',
          p_branch_id
        ),
        ERRCODE = 'P0002';
  END IF;

  IF NOT v_branch_is_active THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress branch %s is inactive',
          p_branch_id
        ),
        ERRCODE = '55000';
  END IF;

  IF p_service_code IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress service code must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_service_code = ''
     OR p_service_code ~ '[[:space:]]' THEN
    RAISE EXCEPTION
      'SwiftPress service code must use a nonblank canonical exact value'
      USING ERRCODE = '22023';
  END IF;

  SELECT
    service_record.is_active
  INTO v_service_is_active
  FROM public.services AS service_record
  WHERE service_record.code = p_service_code;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress service %s does not exist',
          p_service_code
        ),
        ERRCODE = 'P0002';
  END IF;

  IF NOT v_service_is_active THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress service %s is inactive',
          p_service_code
        ),
        ERRCODE = '55000';
  END IF;

  SELECT service_record.allows_registered_orders
  INTO v_service_allows_registered_orders
  FROM public.public_service_catalog AS service_record
  WHERE service_record.code = p_service_code;

  IF NOT FOUND
     OR v_service_allows_registered_orders IS NOT TRUE THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress service %s does not allow Registered-Customer ordering',
          p_service_code
        ),
        ERRCODE = '55000';
  END IF;

  INSERT INTO public.order_submissions (
    id,
    branch_id,
    customer_id,
    service_code,
    order_type
  )
  VALUES (
    v_submission_id,
    p_branch_id,
    v_customer_id,
    p_service_code,
    'registered'::public.order_type
  );

  RETURN v_submission_id;
END;
$function$;

COMMENT ON FUNCTION
  public.create_registered_customer_submission(uuid, text) IS
  'Creates one safe unlocked Registered-Customer draft using trusted request identity and validated branch and service inputs.';

REVOKE ALL
ON FUNCTION
  public.create_registered_customer_submission(uuid, text)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION
  public.create_registered_customer_submission(uuid, text)
TO authenticated;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.create_registered_customer_submission(uuid, text)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;
