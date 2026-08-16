BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Protected Registered-Customer upload-context read boundary.
--
-- This migration exposes one narrow authenticated read RPC for
-- a caller-owned mutable Registered-Customer order setup.
--
-- Browser-facing roles retain zero direct application-table
-- privileges. The protected function owner remains subject to
-- RLS and receives only the order_files columns required by the
-- read operation.
--
-- This migration does not upload, register, validate, analyze,
-- configure, price, pay for, or finalize an order.
-- ============================================================

-- ------------------------------------------------------------
-- LEAST-PRIVILEGE ORDER_FILE READ DEPENDENCY
-- ------------------------------------------------------------

GRANT SELECT (
  id,
  submission_id,
  file_sequence,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  validation_status,
  deleted_at
)
ON TABLE public.order_files
TO swiftpress_function_owner;

-- ------------------------------------------------------------
-- PROTECTED-OWNER REGISTERED SETUP FILE READ POLICY
-- ------------------------------------------------------------

CREATE POLICY order_files_protected_owner_select_registered_setup
ON public.order_files
FOR SELECT
TO swiftpress_function_owner
USING (
  public.current_user_role() =
    'customer'::public.user_role

  AND storage_scope =
    'registered'::public.storage_scope

  AND order_id IS NULL

  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id =
        order_files.submission_id
      AND submission_record.status =
        'draft'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
  )
);

-- ------------------------------------------------------------
-- PROTECTED UPLOAD-CONTEXT READ RPC
-- ------------------------------------------------------------

CREATE FUNCTION public.get_registered_customer_upload_context(
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;

  v_branch_id uuid;
  v_service_code text;
  v_submission_status public.submission_status;
  v_branch_locked_at timestamp with time zone;
  v_configuration_locked_at timestamp with time zone;

  v_branch_is_active boolean;

  v_maximum_files smallint;
  v_maximum_file_size_bytes bigint;
  v_allowed_extensions text[];
  v_allowed_mime_types text[];

  v_file_count integer;
  v_files jsonb;

  v_next_file_sequence integer;
  v_next_storage_object_name text;
BEGIN
  v_customer_id :=
    public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress upload-context read requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  -- The existing protected-owner order_submissions SELECT policy
  -- makes another customer's Registered submission invisible.
  --
  -- Missing and other-customer submissions therefore share the
  -- same externally observable result.
  SELECT
    submission_record.branch_id,
    submission_record.service_code,
    submission_record.status,
    submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO
    v_branch_id,
    v_service_code,
    v_submission_status,
    v_branch_locked_at,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id =
    p_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer submission does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
     'draft'::public.submission_status THEN
    RAISE EXCEPTION
      'SwiftPress submission no longer accepts upload-context reads'
      USING ERRCODE = '55000';
  END IF;

  IF v_configuration_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission configuration is already locked'
      USING ERRCODE = '55000';
  END IF;

  -- This is a read-only context operation.
  --
  -- Do not add FOR UPDATE or FOR SHARE. Storage admission and
  -- active-file registration remain the authoritative write-time
  -- revalidation boundaries.
  SELECT branch_record.is_active
  INTO v_branch_is_active
  FROM public.branches AS branch_record
  WHERE branch_record.id =
    v_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission branch does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_branch_is_active THEN
    RAISE EXCEPTION
      'SwiftPress submission branch is inactive'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    service_record.maximum_files,
    service_record.maximum_file_size_bytes,
    service_record.allowed_extensions,
    service_record.allowed_mime_types
  INTO
    v_maximum_files,
    v_maximum_file_size_bytes,
    v_allowed_extensions,
    v_allowed_mime_types
  FROM public.public_service_catalog AS service_record
  WHERE service_record.code =
      v_service_code
    AND service_record.allows_registered_orders = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission service is inactive or does not allow Registered-Customer ordering'
      USING ERRCODE = '55000';
  END IF;

  -- Return only active file metadata to the customer-facing
  -- context.
  --
  -- Deleted rows remain internally visible to the protected
  -- owner so that an occupied UNIQUE(submission_id,file_sequence)
  -- slot is never accidentally proposed again.
  SELECT
    (
      count(*) FILTER (
        WHERE file_record.deleted_at IS NULL
      )
    )::integer,
    COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'id',
          file_record.id,
          'file_sequence',
          file_record.file_sequence,
          'original_file_name',
          file_record.original_file_name,
          'mime_type',
          file_record.mime_type,
          'extension',
          file_record.extension,
          'size_bytes',
          file_record.size_bytes,
          'validation_status',
          file_record.validation_status
        )
        ORDER BY file_record.file_sequence
      ) FILTER (
        WHERE file_record.deleted_at IS NULL
      ),
      '[]'::jsonb
    )
  INTO
    v_file_count,
    v_files
  FROM public.order_files AS file_record
  WHERE file_record.submission_id =
    p_submission_id;

  -- Select the lowest currently unoccupied physical file slot.
  --
  -- This intentionally does not use MAX(file_sequence) + 1.
  -- A caller may already have an occupied later slot, and the
  -- UNIQUE(submission_id,file_sequence) contract means only an
  -- actually unused slot is safe to propose.
  SELECT slot_record.file_sequence
  INTO v_next_file_sequence
  FROM pg_catalog.generate_series(
    1,
    v_maximum_files::integer
  ) AS slot_record(file_sequence)
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.order_files AS occupied_file
    WHERE occupied_file.submission_id =
        p_submission_id
      AND occupied_file.file_sequence =
        slot_record.file_sequence
  )
  ORDER BY slot_record.file_sequence
  LIMIT 1;

  IF v_next_file_sequence IS NOT NULL THEN
    v_next_storage_object_name :=
      pg_catalog.format(
        'registered/%s/%s/%s',
        v_customer_id,
        p_submission_id,
        v_next_file_sequence
      );
  ELSE
    v_next_storage_object_name := NULL;
  END IF;

  RETURN jsonb_build_object(
    'submission_id',
    p_submission_id,
    'branch_id',
    v_branch_id,
    'service_code',
    v_service_code,
    'branch_locked',
    v_branch_locked_at IS NOT NULL,
    'maximum_files',
    v_maximum_files,
    'maximum_file_size_bytes',
    v_maximum_file_size_bytes,
    'allowed_extensions',
    v_allowed_extensions,
    'allowed_mime_types',
    v_allowed_mime_types,
    'file_count',
    v_file_count,
    'can_upload_more',
    v_next_file_sequence IS NOT NULL,
    'next_file_sequence',
    v_next_file_sequence,
    'next_storage_object_name',
    v_next_storage_object_name,
    'files',
    v_files
  );
END;
$function$;

COMMENT ON FUNCTION
  public.get_registered_customer_upload_context(uuid) IS
  'Returns the narrow persisted upload context for one caller-owned mutable Registered-Customer submission without granting browser-facing application-table SELECT access.';

-- ------------------------------------------------------------
-- EXECUTION BOUNDARY
-- ------------------------------------------------------------

REVOKE ALL
ON FUNCTION
  public.get_registered_customer_upload_context(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION
  public.get_registered_customer_upload_context(uuid)
TO authenticated;

-- ------------------------------------------------------------
-- PROTECTED FUNCTION OWNERSHIP
-- ------------------------------------------------------------

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.get_registered_customer_upload_context(uuid)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;
