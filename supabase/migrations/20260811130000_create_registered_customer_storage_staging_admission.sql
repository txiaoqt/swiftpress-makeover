BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Registered-Customer private Storage staging admission.
--
-- This migration creates only the authorization boundary for
-- staging customer bytes in the private order-files bucket.
--
-- A staged Storage object is NOT yet an active SwiftPress file.
-- This migration does not create public.order_files rows and
-- does not lock order_submissions.branch_locked_at.
-- ============================================================

GRANT SELECT (service_code)
ON TABLE public.order_submissions
TO swiftpress_function_owner;

GRANT SELECT (maximum_files)
ON TABLE public.public_service_catalog
TO swiftpress_function_owner;

CREATE FUNCTION public.can_stage_registered_customer_storage_object(
  p_object_name text
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;
  v_parts text[];
  v_submission_id uuid;
  v_file_sequence integer;
  v_maximum_files smallint;
BEGIN
  v_customer_id := public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RETURN false;
  END IF;

  IF p_object_name IS NULL OR p_object_name = '' THEN
    RETURN false;
  END IF;

  v_parts := pg_catalog.string_to_array(p_object_name, '/');

  IF pg_catalog.cardinality(v_parts) <> 4 THEN
    RETURN false;
  END IF;

  IF v_parts[1] <> 'registered' THEN
    RETURN false;
  END IF;

  IF v_parts[2] <> v_customer_id::text THEN
    RETURN false;
  END IF;

  IF v_parts[3] !~
    '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  THEN
    RETURN false;
  END IF;

  IF v_parts[4] !~ '^[1-9][0-9]*$'
     OR pg_catalog.length(v_parts[4]) > 5 THEN
    RETURN false;
  END IF;

  v_submission_id := v_parts[3]::uuid;
  v_file_sequence := v_parts[4]::integer;

  SELECT service_record.maximum_files
  INTO v_maximum_files
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id = submission_record.branch_id
   AND branch_record.is_active = true
  JOIN public.public_service_catalog AS service_record
    ON service_record.code = submission_record.service_code
   AND service_record.allows_registered_orders = true
  WHERE submission_record.id = v_submission_id
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  RETURN v_file_sequence <= v_maximum_files;
END;
$function$;

COMMENT ON FUNCTION
  public.can_stage_registered_customer_storage_object(text) IS
  'Authorizes only canonical private Storage staging paths for caller-owned Registered draft submissions within the current service file-count limit. Staging does not create order_files metadata or establish the first-active-file branch lock.';

REVOKE ALL
ON FUNCTION
  public.can_stage_registered_customer_storage_object(text)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION
  public.can_stage_registered_customer_storage_object(text)
TO authenticated;

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.can_stage_registered_customer_storage_object(text)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

CREATE POLICY storage_objects_registered_customer_stage_order_file
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'order-files'
  AND public.can_stage_registered_customer_storage_object(name)
);

COMMIT;
