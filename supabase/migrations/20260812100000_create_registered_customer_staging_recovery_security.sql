BEGIN;

-- ============================================================
-- SWIFTPRESS
-- Registered-Customer staging occupancy and recovery security.
--
-- This migration closes the boundary between:
--   1. an authenticated private Storage upload, and
--   2. successful registration into public.order_files.
--
-- It does not create application upload UI.
--
-- Existing order_files physical slots become ineligible for new
-- Storage staging, including slots represented by deleted rows.
--
-- A caller may SELECT/DELETE only their own unregistered staged
-- object while the owning Registered submission remains draft
-- and configuration remains unlocked.
--
-- Storage object mutation/deletion continues to occur only
-- through the Supabase Storage API, never by SQL mutation of
-- storage.objects.
-- ============================================================

-- ------------------------------------------------------------
-- TEMPORARY PROTECTED-OWNER FUNCTION REPLACEMENT CAPABILITY
-- ------------------------------------------------------------

GRANT CREATE
ON SCHEMA public
TO swiftpress_function_owner;

GRANT swiftpress_function_owner
TO postgres
WITH INHERIT FALSE, SET TRUE;

SET ROLE swiftpress_function_owner;

-- ------------------------------------------------------------
-- STAGING ADMISSION OCCUPANCY GUARD
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.can_stage_registered_customer_storage_object(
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

  IF p_object_name IS NULL
     OR p_object_name = '' THEN
    RETURN false;
  END IF;

  v_parts :=
    pg_catalog.string_to_array(
      p_object_name,
      '/'
    );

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

  v_submission_id :=
    v_parts[3]::uuid;

  v_file_sequence :=
    v_parts[4]::integer;

  SELECT service_record.maximum_files
  INTO v_maximum_files
  FROM public.order_submissions AS submission_record
  JOIN public.branches AS branch_record
    ON branch_record.id =
      submission_record.branch_id
   AND branch_record.is_active = true
  JOIN public.public_service_catalog AS service_record
    ON service_record.code =
      submission_record.service_code
   AND service_record.allows_registered_orders = true
  WHERE submission_record.id =
      v_submission_id
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL
    AND NOT EXISTS (
      SELECT 1
      FROM public.order_files AS file_record
      WHERE file_record.submission_id =
          v_submission_id
        AND file_record.file_sequence =
          v_file_sequence
    );

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  RETURN v_file_sequence <=
    v_maximum_files;
END;
$function$;

COMMENT ON FUNCTION
  public.can_stage_registered_customer_storage_object(text) IS
  'Authorizes canonical private Storage staging only for caller-owned mutable Registered submissions, active branch/service eligibility, the current service file-count limit, and a physically unoccupied order_files sequence.';

-- ------------------------------------------------------------
-- UNREGISTERED STAGING RECOVERY HELPER
-- ------------------------------------------------------------

CREATE FUNCTION public.can_manage_registered_customer_unregistered_storage_object(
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
BEGIN
  v_customer_id :=
    public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RETURN false;
  END IF;

  IF p_object_name IS NULL
     OR p_object_name = '' THEN
    RETURN false;
  END IF;

  v_parts :=
    pg_catalog.string_to_array(
      p_object_name,
      '/'
    );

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

  v_submission_id :=
    v_parts[3]::uuid;

  v_file_sequence :=
    v_parts[4]::integer;

  -- Ownership and Registered order type remain enforced by the
  -- existing protected-owner order_submissions SELECT policy.
  --
  -- Cleanup intentionally does not depend on branch activity,
  -- service activity, branch_locked_at, or the service's current
  -- maximum_files value. Those rules govern new admission, not
  -- rollback of already-staged unregistered bytes.
  PERFORM 1
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id =
      v_submission_id
    AND submission_record.status =
      'draft'::public.submission_status
    AND submission_record.configuration_locked_at IS NULL;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  -- Any physical order_files row occupies the sequence,
  -- including a deleted metadata row.
  --
  -- Once registration succeeds, customer-side staging-recovery
  -- access must disappear for this object.
  IF EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    WHERE file_record.submission_id =
        v_submission_id
      AND file_record.file_sequence =
        v_file_sequence
  ) THEN
    RETURN false;
  END IF;

  RETURN true;
END;
$function$;

COMMENT ON FUNCTION
  public.can_manage_registered_customer_unregistered_storage_object(text) IS
  'Authorizes temporary customer recovery access only to a canonical own Registered-Customer Storage object whose submission remains draft and configuration-unlocked and whose physical sequence has not been registered in order_files.';

-- ------------------------------------------------------------
-- UNREGISTERED STAGING DELETE SERIALIZATION HELPER
-- ------------------------------------------------------------

CREATE FUNCTION public.can_delete_registered_customer_unregistered_storage_object(
  p_object_name text
)
RETURNS boolean
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
BEGIN
  -- Fast fail before acquiring an advisory lock.
  IF NOT public.can_manage_registered_customer_unregistered_storage_object(
    p_object_name
  ) THEN
    RETURN false;
  END IF;

  -- Serialize recovery deletion against active-file registration
  -- for this exact order-files object name.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:order-files:' || p_object_name,
      0::bigint
    )
  );

  -- The pre-lock authorization result is not authoritative.
  -- Recheck after obtaining the lock so a registration that
  -- committed while this transaction was waiting makes deletion
  -- fail closed.
  RETURN public.can_manage_registered_customer_unregistered_storage_object(
    p_object_name
  );
END;
$function$;

COMMENT ON FUNCTION
  public.can_delete_registered_customer_unregistered_storage_object(text) IS
  'Serializes Registered-Customer unregistered staging deletion against active-file registration and revalidates that no matching order_files physical slot exists after obtaining the shared transaction-level advisory lock.';

-- ------------------------------------------------------------
-- FUNCTION EXECUTION BOUNDARY
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.register_registered_customer_staged_file(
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

  -- Serialize registration against unregistered-stage recovery
  -- deletion for this exact private Storage object.
  --
  -- The transaction-level lock is automatically released when the
  -- registration transaction commits or rolls back.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'swiftpress:order-files:' || p_object_name,
      0::bigint
    )
  );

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

REVOKE ALL
ON FUNCTION
  public.can_stage_registered_customer_storage_object(text)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION
  public.can_manage_registered_customer_unregistered_storage_object(text)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION
  public.can_delete_registered_customer_unregistered_storage_object(text)
FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL
ON FUNCTION
  public.register_registered_customer_staged_file(text, text)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE
ON FUNCTION
  public.can_stage_registered_customer_storage_object(text)
TO authenticated;

GRANT EXECUTE
ON FUNCTION
  public.can_manage_registered_customer_unregistered_storage_object(text)
TO authenticated;

GRANT EXECUTE
ON FUNCTION
  public.can_delete_registered_customer_unregistered_storage_object(text)
TO authenticated;

GRANT EXECUTE
ON FUNCTION
  public.register_registered_customer_staged_file(text, text)
TO authenticated;

RESET ROLE;

-- Restore the established protected-owner fail-closed boundary.
REVOKE CREATE
ON SCHEMA public
FROM swiftpress_function_owner;

REVOKE swiftpress_function_owner
FROM postgres;

-- ------------------------------------------------------------
-- AUTHENTICATED UNREGISTERED-STAGE READ
-- ------------------------------------------------------------

CREATE POLICY storage_objects_registered_customer_select_unregistered_stage
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'order-files'

  AND owner_id =
    public.current_profile_id()::text

  AND public.can_manage_registered_customer_unregistered_storage_object(
    name
  )
);

-- ------------------------------------------------------------
-- AUTHENTICATED UNREGISTERED-STAGE DELETE
-- ------------------------------------------------------------

CREATE POLICY storage_objects_registered_customer_delete_unregistered_stage
ON storage.objects
FOR DELETE
TO authenticated
USING (
  bucket_id = 'order-files'

  AND owner_id =
    public.current_profile_id()::text

  AND public.can_delete_registered_customer_unregistered_storage_object(
    name
  )
);

COMMIT;
