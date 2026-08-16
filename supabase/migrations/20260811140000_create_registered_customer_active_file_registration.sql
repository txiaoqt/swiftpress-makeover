BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Registered-Customer active file registration.
--
-- This migration promotes an already staged private Storage
-- object into a pending public.order_files record through one
-- protected RPC.
--
-- It also implements the physical-schema-required:
--   - validate_service_file_limit()
--   - validate_service_file_limit trigger
--   - lock_branch_on_first_file()
--   - lock_submission_branch_after_first_file trigger
--
-- Storage object bytes remain managed only through the Storage
-- API. This migration reads Storage metadata but never writes
-- storage.objects through SQL.
-- ============================================================

-- ------------------------------------------------------------
-- ORDER-FILE RLS FOUNDATION
-- ------------------------------------------------------------

ALTER TABLE public.order_files
  ENABLE ROW LEVEL SECURITY;

-- ------------------------------------------------------------
-- LEAST-PRIVILEGE DEPENDENCIES
-- ------------------------------------------------------------

GRANT USAGE
ON SCHEMA storage
TO swiftpress_function_owner;

GRANT SELECT (
  bucket_id,
  name,
  owner_id,
  metadata
)
ON TABLE storage.objects
TO swiftpress_function_owner;

GRANT SELECT (
  maximum_file_size_bytes,
  allowed_extensions,
  allowed_mime_types
)
ON TABLE public.public_service_catalog
TO swiftpress_function_owner;

GRANT INSERT (
  id,
  submission_id,
  file_sequence,
  storage_scope,
  original_file_name,
  mime_type,
  extension,
  size_bytes,
  original_bucket,
  original_object_path
)
ON TABLE public.order_files
TO swiftpress_function_owner;

GRANT UPDATE (
  branch_locked_at
)
ON TABLE public.order_submissions
TO swiftpress_function_owner;

-- ------------------------------------------------------------
-- PROTECTED ORDER_FILE INSERT POLICY
-- ------------------------------------------------------------

CREATE POLICY order_files_protected_owner_insert_registered_pending
ON public.order_files
FOR INSERT
TO swiftpress_function_owner
WITH CHECK (
  public.current_user_role() =
    'customer'::public.user_role

  AND storage_scope =
    'registered'::public.storage_scope

  AND order_id IS NULL

  AND pg_catalog.btrim(original_file_name) <> ''

  AND original_file_name =
    pg_catalog.btrim(original_file_name)

  AND pg_catalog.strpos(original_file_name, '/') = 0

  AND pg_catalog.strpos(original_file_name, E'\\') = 0

  AND original_bucket = 'order-files'

  AND original_object_path =
    pg_catalog.format(
      'registered/%s/%s/%s',
      public.current_profile_id(),
      submission_id,
      file_sequence
    )

  AND public.can_stage_registered_customer_storage_object(
    original_object_path
  )

  AND sha256_hex IS NULL

  AND preview_bucket IS NULL
  AND preview_object_path IS NULL

  AND page_count IS NULL

  AND validation_status =
    'pending'::public.file_validation_status

  AND validation_message IS NULL

  AND preview_generated_at IS NULL

  AND retention_delete_at IS NULL

  AND deleted_at IS NULL
  AND deletion_reason IS NULL
);

-- ------------------------------------------------------------
-- FIRST-FILE BRANCH-LOCK UPDATE POLICY
-- ------------------------------------------------------------

CREATE POLICY order_submissions_protected_owner_update_first_file_branch_lock
ON public.order_submissions
FOR UPDATE
TO swiftpress_function_owner
USING (
  public.current_user_role() =
    'customer'::public.user_role

  AND customer_id =
    public.current_profile_id()

  AND order_type =
    'registered'::public.order_type

  AND status =
    'draft'::public.submission_status

  AND branch_locked_at IS NULL

  AND configuration_locked_at IS NULL
)
WITH CHECK (
  public.current_user_role() =
    'customer'::public.user_role

  AND customer_id =
    public.current_profile_id()

  AND order_type =
    'registered'::public.order_type

  AND status =
    'draft'::public.submission_status

  AND branch_locked_at IS NOT NULL

  AND configuration_locked_at IS NULL

  AND EXISTS (
    SELECT 1
    FROM public.branches AS branch_record
    WHERE branch_record.id = branch_id
      AND branch_record.is_active = true
  )
);

-- ------------------------------------------------------------
-- PROTECTED STORAGE METADATA READ POLICY
-- ------------------------------------------------------------

CREATE POLICY storage_objects_protected_owner_select_staged_order_file
ON storage.objects
FOR SELECT
TO swiftpress_function_owner
USING (
  bucket_id = 'order-files'

  AND owner_id =
    public.current_profile_id()::text

  AND public.can_stage_registered_customer_storage_object(
    name
  )
);

-- ------------------------------------------------------------
-- PHYSICAL-SCHEMA REQUIRED SERVICE FILE-LIMIT FUNCTION
-- ------------------------------------------------------------

CREATE FUNCTION public.validate_service_file_limit()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_maximum_files smallint;
  v_maximum_file_size_bytes bigint;
BEGIN
  SELECT
    service_record.maximum_files,
    service_record.maximum_file_size_bytes
  INTO
    v_maximum_files,
    v_maximum_file_size_bytes
  FROM public.order_submissions AS submission_record
  JOIN public.public_service_catalog AS service_record
    ON service_record.code =
      submission_record.service_code
  WHERE submission_record.id =
    NEW.submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress service file-limit context is unavailable'
      USING ERRCODE = '23514';
  END IF;

  IF NEW.file_sequence > v_maximum_files THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress file sequence %s exceeds service maximum %s',
          NEW.file_sequence,
          v_maximum_files
        ),
        ERRCODE = '23514';
  END IF;

  IF NEW.size_bytes > v_maximum_file_size_bytes THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress file size %s exceeds service maximum %s bytes',
          NEW.size_bytes,
          v_maximum_file_size_bytes
        ),
        ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION
  public.validate_service_file_limit() IS
  'Enforces the selected submission service maximum file slot and per-file size for each inserted order_files row.';

-- ------------------------------------------------------------
-- PHYSICAL-SCHEMA REQUIRED FIRST-FILE BRANCH LOCK FUNCTION
-- ------------------------------------------------------------

CREATE FUNCTION public.lock_branch_on_first_file()
RETURNS trigger
LANGUAGE plpgsql
VOLATILE
SECURITY INVOKER
SET search_path = pg_catalog
AS $function$
BEGIN
  IF NEW.deleted_at IS NOT NULL THEN
    RETURN NEW;
  END IF;

  UPDATE public.order_submissions AS submission_record
  SET branch_locked_at =
    pg_catalog.now()
  WHERE submission_record.id =
      NEW.submission_id
    AND submission_record.branch_locked_at IS NULL;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION
  public.lock_branch_on_first_file() IS
  'Sets order_submissions.branch_locked_at when the first active order_files row is inserted and leaves the original lock timestamp unchanged for later files.';

-- ------------------------------------------------------------
-- PHYSICAL-SCHEMA REQUIRED TRIGGERS
-- ------------------------------------------------------------

CREATE TRIGGER lock_submission_branch_after_first_file
AFTER INSERT ON public.order_files
FOR EACH ROW
EXECUTE FUNCTION public.lock_branch_on_first_file();

CREATE TRIGGER validate_service_file_limit
AFTER INSERT ON public.order_files
FOR EACH ROW
EXECUTE FUNCTION public.validate_service_file_limit();

-- ------------------------------------------------------------
-- PROTECTED STAGED-OBJECT REGISTRATION RPC
-- ------------------------------------------------------------

CREATE FUNCTION public.register_registered_customer_staged_file(
  p_object_name text,
  p_original_file_name text
)
RETURNS uuid
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_customer_id uuid;

  v_path_parts text[];
  v_submission_id uuid;
  v_file_sequence integer;

  v_branch_id uuid;
  v_service_code text;
  v_submission_status public.submission_status;
  v_configuration_locked_at timestamp with time zone;

  v_branch_is_active boolean;

  v_maximum_files smallint;
  v_maximum_file_size_bytes bigint;
  v_allowed_extensions text[];
  v_allowed_mime_types text[];

  v_extension text;

  v_object_owner_id text;
  v_object_metadata jsonb;
  v_object_mime_type text;
  v_object_size_text text;
  v_object_size_numeric numeric;
  v_object_size_bytes bigint;

  v_file_id uuid := pg_catalog.gen_random_uuid();
BEGIN
  v_customer_id :=
    public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress file registration requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_object_name IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress staged object name must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF NOT public.can_stage_registered_customer_storage_object(
    p_object_name
  ) THEN
    RAISE EXCEPTION
      'SwiftPress staged object is not admissible for this customer and submission'
      USING ERRCODE = '42501';
  END IF;

  v_path_parts :=
    pg_catalog.string_to_array(
      p_object_name,
      '/'
    );

  v_submission_id :=
    v_path_parts[3]::uuid;

  v_file_sequence :=
    v_path_parts[4]::integer;

  IF p_original_file_name IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress original file name must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  IF p_original_file_name = ''
     OR p_original_file_name IS DISTINCT FROM
       pg_catalog.btrim(p_original_file_name)
     OR pg_catalog.strpos(
       p_original_file_name,
       '/'
     ) > 0
     OR pg_catalog.strpos(
       p_original_file_name,
       E'\\'
     ) > 0
     OR p_original_file_name !~ '^.+\.[^.]+$' THEN
    RAISE EXCEPTION
      'SwiftPress original file name is invalid'
      USING ERRCODE = '22023';
  END IF;

  v_extension :=
    pg_catalog.lower(
      pg_catalog.regexp_replace(
        p_original_file_name,
        '^.*\.',
        ''
      )
    );

  -- Read the caller-owned submission through the existing
  -- protected-owner SELECT policy.
  --
  -- Do not use a row-locking SELECT here. After the first active
  -- file, the intentionally narrow UPDATE policies no longer make
  -- the already-locked submission UPDATE-visible.
  --
  -- Pre-upload branch reassignment and first-file branch locking
  -- remain ordered by their conditional UPDATE operations on the
  -- same order_submissions row.
  SELECT
    submission_record.branch_id,
    submission_record.service_code,
    submission_record.status,
    submission_record.configuration_locked_at
  INTO
    v_branch_id,
    v_service_code,
    v_submission_status,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id =
    v_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer submission does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
     'draft'::public.submission_status THEN
    RAISE EXCEPTION
      'SwiftPress submission no longer accepts file registration'
      USING ERRCODE = '55000';
  END IF;

  IF v_configuration_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission configuration is already locked'
      USING ERRCODE = '55000';
  END IF;

  SELECT branch_record.is_active
  INTO v_branch_is_active
  FROM public.branches AS branch_record
  WHERE branch_record.id =
    v_branch_id
  FOR SHARE;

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

  IF v_file_sequence > v_maximum_files THEN
    RAISE EXCEPTION
      'SwiftPress staged file slot exceeds the current service maximum'
      USING ERRCODE = '23514';
  END IF;

  IF NOT (
    v_extension =
    ANY (v_allowed_extensions)
  ) THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress file extension %s is not allowed for service %s',
          v_extension,
          v_service_code
        ),
        ERRCODE = '22023';
  END IF;

  SELECT
    object_record.owner_id,
    object_record.metadata
  INTO
    v_object_owner_id,
    v_object_metadata
  FROM storage.objects AS object_record
  WHERE object_record.bucket_id =
      'order-files'
    AND object_record.name =
      p_object_name;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object does not exist or is not accessible'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_object_owner_id IS DISTINCT FROM
     v_customer_id::text THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object is not owned by the current customer'
      USING ERRCODE = '42501';
  END IF;

  IF v_object_metadata IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object metadata is unavailable'
      USING ERRCODE = '22023';
  END IF;

  v_object_mime_type :=
    pg_catalog.lower(
      pg_catalog.btrim(
        COALESCE(
          v_object_metadata ->> 'mimetype',
          ''
        )
      )
    );

  v_object_size_text :=
    v_object_metadata ->> 'size';

  IF v_object_mime_type = '' THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object has no usable MIME metadata'
      USING ERRCODE = '22023';
  END IF;

  IF NOT (
    v_object_mime_type =
    ANY (v_allowed_mime_types)
  ) THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress MIME type %s is not allowed for service %s',
          v_object_mime_type,
          v_service_code
        ),
        ERRCODE = '22023';
  END IF;

  IF v_object_size_text IS NULL
     OR v_object_size_text !~ '^[1-9][0-9]*$' THEN
    RAISE EXCEPTION
      'SwiftPress staged Storage object has invalid size metadata'
      USING ERRCODE = '22023';
  END IF;

  v_object_size_numeric :=
    v_object_size_text::numeric;

  IF v_object_size_numeric >
     v_maximum_file_size_bytes::numeric THEN
    RAISE EXCEPTION
      USING
        MESSAGE = pg_catalog.format(
          'SwiftPress staged file exceeds the service maximum size of %s bytes',
          v_maximum_file_size_bytes
        ),
        ERRCODE = '23514';
  END IF;

  v_object_size_bytes :=
    v_object_size_numeric::bigint;

  INSERT INTO public.order_files (
    id,
    submission_id,
    file_sequence,
    storage_scope,
    original_file_name,
    mime_type,
    extension,
    size_bytes,
    original_bucket,
    original_object_path
  )
  VALUES (
    v_file_id,
    v_submission_id,
    v_file_sequence,
    'registered'::public.storage_scope,
    p_original_file_name,
    v_object_mime_type,
    v_extension,
    v_object_size_bytes,
    'order-files',
    p_object_name
  );

  RETURN v_file_id;
END;
$function$;

COMMENT ON FUNCTION
  public.register_registered_customer_staged_file(text, text) IS
  'Promotes one caller-owned private staged Storage object into a pending Registered-Customer order_files record after revalidating submission, branch, service, file slot, extension, MIME metadata, size metadata, and Storage ownership.';

-- ------------------------------------------------------------
-- EXECUTION BOUNDARY
-- ------------------------------------------------------------

REVOKE ALL
ON FUNCTION public.validate_service_file_limit()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.lock_branch_on_first_file()
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION public.register_registered_customer_staged_file(text, text)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION public.register_registered_customer_staged_file(text, text)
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
  public.validate_service_file_limit()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION
  public.lock_branch_on_first_file()
OWNER TO swiftpress_function_owner;

ALTER FUNCTION
  public.register_registered_customer_staged_file(text, text)
OWNER TO swiftpress_function_owner;

REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

COMMIT;
