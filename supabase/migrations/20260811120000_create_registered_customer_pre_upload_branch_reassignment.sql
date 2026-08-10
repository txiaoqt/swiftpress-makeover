BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Protected Registered-Customer pre-upload branch reassignment.
--
-- This migration adds one narrow authenticated RPC for changing
-- the branch of a caller-owned Registered draft while both the
-- branch and configuration remain unlocked. Browser-facing roles
-- retain no direct order_submissions table privileges.
-- ============================================================

CREATE POLICY order_submissions_protected_owner_select_registered_customer
ON public.order_submissions
FOR SELECT
TO swiftpress_function_owner
USING (
  public.current_user_role() =
    'customer'::public.user_role
  AND order_type =
    'registered'::public.order_type
  AND customer_id = public.current_profile_id()
);

CREATE POLICY order_submissions_protected_owner_update_pre_upload_branch
ON public.order_submissions
FOR UPDATE
TO swiftpress_function_owner
USING (
  public.current_user_role() =
    'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type =
    'registered'::public.order_type
  AND status = 'draft'::public.submission_status
  AND branch_locked_at IS NULL
  AND configuration_locked_at IS NULL
)
WITH CHECK (
  public.current_user_role() =
    'customer'::public.user_role
  AND customer_id = public.current_profile_id()
  AND order_type =
    'registered'::public.order_type
  AND status = 'draft'::public.submission_status
  AND branch_locked_at IS NULL
  AND configuration_locked_at IS NULL
  AND EXISTS (
    SELECT 1
    FROM public.branches AS branch_record
    WHERE branch_record.id = branch_id
      AND branch_record.is_active = true
  )
);

GRANT SELECT (
  id,
  branch_id,
  status,
  branch_locked_at,
  configuration_locked_at
)
ON TABLE public.order_submissions
TO swiftpress_function_owner;

GRANT UPDATE (branch_id)
ON TABLE public.order_submissions
TO swiftpress_function_owner;

CREATE FUNCTION public.change_registered_customer_submission_branch(
  p_submission_id uuid,
  p_branch_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_current_branch_id uuid;
  v_submission_status public.submission_status;
  v_branch_locked_at timestamp with time zone;
  v_configuration_locked_at timestamp with time zone;
  v_target_branch_is_active boolean;
  v_updated_submission_id uuid;
BEGIN
  v_customer_id := public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress branch reassignment requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_branch_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress branch identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT
    submission_record.branch_id,
    submission_record.status,
    submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO
    v_current_branch_id,
    v_submission_status,
    v_branch_locked_at,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer submission does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
     'draft'::public.submission_status THEN
    RAISE EXCEPTION
      'SwiftPress submission is no longer a mutable draft'
      USING ERRCODE = '55000';
  END IF;

  IF v_branch_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission branch is already locked'
      USING ERRCODE = '55000';
  END IF;

  IF v_configuration_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission configuration is already locked'
      USING ERRCODE = '55000';
  END IF;

  SELECT branch_record.is_active
  INTO v_target_branch_is_active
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

  IF NOT v_target_branch_is_active THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress branch %s is inactive',
          p_branch_id
        ),
        ERRCODE = '55000';
  END IF;

  IF v_current_branch_id = p_branch_id THEN
    RETURN p_submission_id;
  END IF;

  UPDATE public.order_submissions AS submission_record
  SET branch_id = p_branch_id
  WHERE submission_record.id = p_submission_id
    AND submission_record.branch_id = v_current_branch_id
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.branch_locked_at IS NULL
    AND submission_record.configuration_locked_at IS NULL
  RETURNING submission_record.id
  INTO v_updated_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission changed concurrently and is no longer mutable'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_updated_submission_id;
END;
$function$;

COMMENT ON FUNCTION
  public.change_registered_customer_submission_branch(uuid, uuid) IS
  'Changes only the active branch of a caller-owned Registered draft before branch or configuration locking.';

REVOKE ALL
ON FUNCTION
  public.change_registered_customer_submission_branch(uuid, uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION
  public.change_registered_customer_submission_branch(uuid, uuid)
TO authenticated;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.change_registered_customer_submission_branch(uuid, uuid)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;
