BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Trusted Registered-Customer file-validation boundary.
--
-- A future server-side validator may read the minimum persisted
-- context for one registered file and record one terminal
-- validation result. The functions are SECURITY DEFINER and are
-- owned by a dedicated restricted validation role. service_role
-- may execute the functions but receives no direct SwiftPress
-- application-table authority that could bypass them.
--
-- This migration does not parse files, generate previews, write
-- Storage objects, create AFA results, or change submission state.
-- ============================================================

-- ------------------------------------------------------------
-- DEDICATED VALIDATION-OWNER FOUNDATION
-- ------------------------------------------------------------

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_file_validation_owner'
  ) THEN
    EXECUTE
      'CREATE ROLE swiftpress_file_validation_owner '
      'NOSUPERUSER NOCREATEDB NOCREATEROLE '
      'NOINHERIT NOLOGIN NOREPLICATION NOBYPASSRLS';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_file_validation_owner'
      AND (
        rolcanlogin
        OR rolinherit
        OR rolsuper
        OR rolcreatedb
        OR rolcreaterole
        OR rolreplication
        OR rolbypassrls
      )
  ) THEN
    RAISE EXCEPTION
      'swiftpress_file_validation_owner exists with unsafe role attributes';
  END IF;
END;
$$;

COMMENT ON ROLE swiftpress_file_validation_owner IS
  'Dedicated non-login owner for the trusted SwiftPress Registered-Customer file-validation boundary.';

-- ------------------------------------------------------------
-- LEAST-PRIVILEGE VALIDATION-OWNER DEPENDENCIES
-- ------------------------------------------------------------

GRANT SELECT (
  id,
  submission_id,
  order_id,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  sha256_hex,
  original_bucket,
  original_object_path,
  preview_bucket,
  preview_object_path,
  page_count,
  validation_status,
  validation_message,
  preview_generated_at,
  deleted_at
)
ON TABLE public.order_files
TO swiftpress_file_validation_owner;

GRANT UPDATE (
  sha256_hex,
  page_count,
  validation_status,
  validation_message,
  preview_bucket,
  preview_object_path,
  preview_generated_at
)
ON TABLE public.order_files
TO swiftpress_file_validation_owner;

GRANT SELECT (
  id,
  customer_id,
  guest_session_id,
  service_code,
  order_type,
  status,
  branch_locked_at,
  configuration_locked_at
)
ON TABLE public.order_submissions
TO swiftpress_file_validation_owner;

GRANT SELECT (
  code,
  maximum_file_size_bytes,
  allowed_extensions,
  allowed_mime_types
)
ON TABLE public.services
TO swiftpress_file_validation_owner;

GRANT USAGE
ON SCHEMA storage
TO swiftpress_file_validation_owner;

GRANT SELECT (id, public)
ON TABLE storage.buckets
TO swiftpress_file_validation_owner;

GRANT SELECT (bucket_id, name)
ON TABLE storage.objects
TO swiftpress_file_validation_owner;

-- ------------------------------------------------------------
-- DEDICATED VALIDATION-OWNER RLS POLICIES
-- ------------------------------------------------------------

CREATE POLICY order_submissions_file_validation_owner_select
ON public.order_submissions
FOR SELECT
TO swiftpress_file_validation_owner
USING (
  order_type = 'registered'::public.order_type
  AND customer_id IS NOT NULL
  AND guest_session_id IS NULL
  AND status = 'draft'::public.submission_status
  AND configuration_locked_at IS NULL
  AND branch_locked_at IS NOT NULL
);

CREATE POLICY order_files_file_validation_owner_select
ON public.order_files
FOR SELECT
TO swiftpress_file_validation_owner
USING (
  deleted_at IS NULL
  AND storage_scope = 'registered'::public.storage_scope
  AND order_id IS NULL
  AND original_bucket IS NOT NULL
  AND pg_catalog.btrim(original_bucket) <> ''
  AND original_object_path IS NOT NULL
  AND pg_catalog.btrim(original_object_path) <> ''
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type =
        'registered'::public.order_type
      AND submission_record.customer_id IS NOT NULL
      AND submission_record.guest_session_id IS NULL
      AND submission_record.status =
        'draft'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
      AND submission_record.branch_locked_at IS NOT NULL
  )
);

CREATE POLICY order_files_file_validation_owner_update
ON public.order_files
FOR UPDATE
TO swiftpress_file_validation_owner
USING (
  deleted_at IS NULL
  AND storage_scope = 'registered'::public.storage_scope
  AND order_id IS NULL
  AND original_bucket IS NOT NULL
  AND pg_catalog.btrim(original_bucket) <> ''
  AND original_object_path IS NOT NULL
  AND pg_catalog.btrim(original_object_path) <> ''
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type =
        'registered'::public.order_type
      AND submission_record.customer_id IS NOT NULL
      AND submission_record.guest_session_id IS NULL
      AND submission_record.status =
        'draft'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
      AND submission_record.branch_locked_at IS NOT NULL
  )
)
WITH CHECK (
  deleted_at IS NULL
  AND storage_scope = 'registered'::public.storage_scope
  AND order_id IS NULL
  AND original_bucket IS NOT NULL
  AND pg_catalog.btrim(original_bucket) <> ''
  AND original_object_path IS NOT NULL
  AND pg_catalog.btrim(original_object_path) <> ''
  AND EXISTS (
    SELECT 1
    FROM public.order_submissions AS submission_record
    WHERE submission_record.id = order_files.submission_id
      AND submission_record.order_type =
        'registered'::public.order_type
      AND submission_record.customer_id IS NOT NULL
      AND submission_record.guest_session_id IS NULL
      AND submission_record.status =
        'draft'::public.submission_status
      AND submission_record.configuration_locked_at IS NULL
      AND submission_record.branch_locked_at IS NOT NULL
  )
);

CREATE POLICY storage_objects_file_validation_owner_select_private
ON storage.objects
FOR SELECT
TO swiftpress_file_validation_owner
USING (
  EXISTS (
    SELECT 1
    FROM storage.buckets AS bucket_record
    WHERE bucket_record.id = storage.objects.bucket_id
      AND bucket_record.public = false
  )
);

CREATE POLICY storage_buckets_file_validation_owner_select_private
ON storage.buckets
FOR SELECT
TO swiftpress_file_validation_owner
USING (public = false);

-- ------------------------------------------------------------
-- TRUSTED VALIDATION-CONTEXT READ
-- ------------------------------------------------------------

CREATE FUNCTION public.get_registered_customer_file_validation_context(
  p_file_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_context jsonb;
BEGIN
  IF p_file_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress file identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'file_id',
    file_record.id,
    'submission_id',
    file_record.submission_id,
    'service_code',
    submission_record.service_code,
    'original_file_name',
    file_record.original_file_name,
    'mime_type',
    file_record.mime_type,
    'extension',
    file_record.extension,
    'size_bytes',
    file_record.size_bytes,
    'original_bucket',
    file_record.original_bucket,
    'original_object_path',
    file_record.original_object_path,
    'validation_status',
    file_record.validation_status,
    'validation_message',
    file_record.validation_message,
    'sha256_hex',
    file_record.sha256_hex,
    'page_count',
    file_record.page_count,
    'preview_bucket',
    file_record.preview_bucket,
    'preview_object_path',
    file_record.preview_object_path,
    'preview_generated_at',
    file_record.preview_generated_at,
    'maximum_file_size_bytes',
    service_record.maximum_file_size_bytes,
    'allowed_extensions',
    service_record.allowed_extensions,
    'allowed_mime_types',
    service_record.allowed_mime_types
  )
  INTO v_context
  FROM public.order_files AS file_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  JOIN public.services AS service_record
    ON service_record.code = submission_record.service_code
  WHERE file_record.id = p_file_id
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope =
      'registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.original_bucket IS NOT NULL
    AND pg_catalog.btrim(file_record.original_bucket) <> ''
    AND file_record.original_object_path IS NOT NULL
    AND pg_catalog.btrim(file_record.original_object_path) <> ''
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.branch_locked_at IS NOT NULL;

  IF v_context IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer file is not eligible for trusted validation'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_context;
END;
$function$;

COMMENT ON FUNCTION
  public.get_registered_customer_file_validation_context(uuid) IS
  'Returns the minimum persisted context required by the trusted server-side validator for one active pre-order Registered-Customer file.';

-- ------------------------------------------------------------
-- TRUSTED TERMINAL VALIDATION WRITE
-- ------------------------------------------------------------

CREATE FUNCTION public.complete_registered_customer_file_validation(
  p_file_id uuid,
  p_expected_original_object_path text,
  p_validation_status public.file_validation_status,
  p_sha256_hex text,
  p_page_count integer,
  p_validation_message text,
  p_preview_bucket text,
  p_preview_object_path text,
  p_preview_generated_at timestamp with time zone
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_file_id uuid;
  v_original_bucket text;
  v_original_object_path text;
  v_extension text;
  v_existing_validation_status public.file_validation_status;
  v_existing_sha256_hex text;
  v_existing_page_count integer;
  v_existing_validation_message text;
  v_existing_preview_bucket text;
  v_existing_preview_object_path text;
  v_existing_preview_generated_at timestamp with time zone;
  v_has_preview boolean;
BEGIN
  IF p_file_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress file identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_expected_original_object_path IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress expected original object path must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT
    file_record.id,
    file_record.original_bucket,
    file_record.original_object_path,
    file_record.extension,
    file_record.validation_status,
    file_record.sha256_hex,
    file_record.page_count,
    file_record.validation_message,
    file_record.preview_bucket,
    file_record.preview_object_path,
    file_record.preview_generated_at
  INTO
    v_file_id,
    v_original_bucket,
    v_original_object_path,
    v_extension,
    v_existing_validation_status,
    v_existing_sha256_hex,
    v_existing_page_count,
    v_existing_validation_message,
    v_existing_preview_bucket,
    v_existing_preview_object_path,
    v_existing_preview_generated_at
  FROM public.order_files AS file_record
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
  WHERE file_record.id = p_file_id
    AND file_record.deleted_at IS NULL
    AND file_record.storage_scope =
      'registered'::public.storage_scope
    AND file_record.order_id IS NULL
    AND file_record.original_bucket IS NOT NULL
    AND pg_catalog.btrim(file_record.original_bucket) <> ''
    AND file_record.original_object_path IS NOT NULL
    AND pg_catalog.btrim(file_record.original_object_path) <> ''
    AND submission_record.order_type =
      'registered'::public.order_type
    AND submission_record.customer_id IS NOT NULL
    AND submission_record.guest_session_id IS NULL
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.branch_locked_at IS NOT NULL
  FOR UPDATE OF file_record;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer file is not eligible for trusted validation completion'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_original_object_path IS DISTINCT FROM
     p_expected_original_object_path THEN
    RAISE EXCEPTION
      'SwiftPress original Storage object identity changed before validation completion'
      USING ERRCODE = '55000';
  END IF;

  IF p_validation_status IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress terminal validation status must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_validation_status NOT IN (
    'valid'::public.file_validation_status,
    'invalid'::public.file_validation_status
  ) THEN
    RAISE EXCEPTION
      'SwiftPress validation completion requires a terminal status'
      USING ERRCODE = '55000';
  END IF;

  IF p_sha256_hex IS NOT NULL
     AND p_sha256_hex !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION
      'SwiftPress SHA-256 must be 64 lowercase hexadecimal characters'
      USING ERRCODE = '22023';
  END IF;

  IF p_page_count IS NOT NULL
     AND p_page_count <= 0 THEN
    RAISE EXCEPTION
      'SwiftPress page count must be positive when supplied'
      USING ERRCODE = '22023';
  END IF;

  IF p_validation_status =
       'valid'::public.file_validation_status
     AND p_validation_message IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress valid files cannot store an invalid-result message'
      USING ERRCODE = '22023';
  END IF;

  IF p_validation_status =
       'invalid'::public.file_validation_status
     AND (
       p_validation_message IS NULL
       OR pg_catalog.btrim(p_validation_message) = ''
     ) THEN
    RAISE EXCEPTION
      'SwiftPress invalid files require a safe nonblank validation message'
      USING ERRCODE = '22023';
  END IF;

  v_has_preview :=
    p_preview_bucket IS NOT NULL
    AND p_preview_object_path IS NOT NULL
    AND p_preview_generated_at IS NOT NULL;

  IF v_has_preview IS DISTINCT FROM (
    p_preview_bucket IS NOT NULL
    OR p_preview_object_path IS NOT NULL
    OR p_preview_generated_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION
      'SwiftPress preview metadata must be supplied as a complete set'
      USING ERRCODE = '22023';
  END IF;

  IF v_has_preview
     AND (
       pg_catalog.btrim(p_preview_bucket) = ''
       OR pg_catalog.btrim(p_preview_object_path) = ''
       OR pg_catalog.strpos(p_preview_bucket, '://') > 0
       OR pg_catalog.strpos(p_preview_object_path, '://') > 0
     ) THEN
    RAISE EXCEPTION
      'SwiftPress preview metadata must identify a private Storage object, not a URL'
      USING ERRCODE = '22023';
  END IF;

  IF p_validation_status =
       'valid'::public.file_validation_status
     AND v_extension = 'docx'
     AND NOT v_has_preview THEN
    RAISE EXCEPTION
      'SwiftPress valid DOCX files require generated preview metadata'
      USING ERRCODE = '22023';
  END IF;

  PERFORM 1
  FROM storage.buckets AS bucket_record
  WHERE bucket_record.id = v_original_bucket
    AND bucket_record.public = false;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress original Storage bucket is missing or public'
      USING ERRCODE = '55000';
  END IF;

  PERFORM 1
  FROM storage.objects AS object_record
  WHERE object_record.bucket_id = v_original_bucket
    AND object_record.name = v_original_object_path;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress original Storage object no longer exists'
      USING ERRCODE = '55000';
  END IF;

  IF v_has_preview THEN
    PERFORM 1
    FROM storage.buckets AS bucket_record
    WHERE bucket_record.id = p_preview_bucket
      AND bucket_record.public = false;

    IF NOT FOUND THEN
      RAISE EXCEPTION
        'SwiftPress preview Storage bucket is missing or public'
        USING ERRCODE = '22023';
    END IF;

    PERFORM 1
  FROM storage.objects AS object_record
  WHERE object_record.bucket_id = p_preview_bucket
      AND object_record.name = p_preview_object_path;

    IF NOT FOUND THEN
      RAISE EXCEPTION
        'SwiftPress preview Storage object does not exist'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  IF v_existing_validation_status IN (
    'valid'::public.file_validation_status,
    'invalid'::public.file_validation_status
  ) THEN
    IF v_existing_validation_status = p_validation_status
       AND v_existing_sha256_hex IS NOT DISTINCT FROM p_sha256_hex
       AND v_existing_page_count IS NOT DISTINCT FROM p_page_count
       AND v_existing_validation_message IS NOT DISTINCT FROM
         p_validation_message
       AND v_existing_preview_bucket IS NOT DISTINCT FROM
         p_preview_bucket
       AND v_existing_preview_object_path IS NOT DISTINCT FROM
         p_preview_object_path
       AND v_existing_preview_generated_at IS NOT DISTINCT FROM
         p_preview_generated_at THEN
      RETURN v_file_id;
    END IF;

    RAISE EXCEPTION
      'SwiftPress terminal file validation result cannot be rewritten'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.order_files AS file_record
  SET
    sha256_hex = p_sha256_hex,
    page_count = p_page_count,
    validation_status = p_validation_status,
    validation_message = p_validation_message,
    preview_bucket = p_preview_bucket,
    preview_object_path = p_preview_object_path,
    preview_generated_at = p_preview_generated_at
  WHERE file_record.id = v_file_id
    AND file_record.validation_status =
      'pending'::public.file_validation_status;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress file validation state changed concurrently'
      USING ERRCODE = '55000';
  END IF;

  RETURN v_file_id;
END;
$function$;

COMMENT ON FUNCTION
  public.complete_registered_customer_file_validation(
    uuid,
    text,
    public.file_validation_status,
    text,
    integer,
    text,
    text,
    text,
    timestamp with time zone
  ) IS
  'Records one trusted terminal validation result for an unchanged active pre-order Registered-Customer file after verifying original and optional preview Storage integrity.';

-- ------------------------------------------------------------
-- EXECUTION AND OWNERSHIP BOUNDARY
-- ------------------------------------------------------------

REVOKE ALL
ON FUNCTION
  public.get_registered_customer_file_validation_context(uuid)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION
  public.complete_registered_customer_file_validation(
    uuid,
    text,
    public.file_validation_status,
    text,
    integer,
    text,
    text,
    text,
    timestamp with time zone
  )
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION
  public.get_registered_customer_file_validation_context(uuid)
TO service_role;

GRANT EXECUTE
ON FUNCTION
  public.complete_registered_customer_file_validation(
    uuid,
    text,
    public.file_validation_status,
    text,
    integer,
    text,
    text,
    text,
    timestamp with time zone
  )
TO service_role;

GRANT CREATE
ON SCHEMA public
TO swiftpress_file_validation_owner;

GRANT swiftpress_file_validation_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION
  public.get_registered_customer_file_validation_context(uuid)
OWNER TO swiftpress_file_validation_owner;

ALTER FUNCTION
  public.complete_registered_customer_file_validation(
    uuid,
    text,
    public.file_validation_status,
    text,
    integer,
    text,
    text,
    text,
    timestamp with time zone
  )
OWNER TO swiftpress_file_validation_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_file_validation_owner;

REVOKE swiftpress_file_validation_owner
FROM postgres;

COMMIT;
