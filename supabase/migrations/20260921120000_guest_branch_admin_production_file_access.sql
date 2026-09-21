BEGIN;

-- Forward Integration bridge: preserve the Registered secure-viewer contract
-- while admitting only canonical Guest files that are anchored to an exact
-- production order and immutable pricing snapshot.

DO $role$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_roles
    WHERE rolname = 'swiftpress_secure_file_authorization_owner'
  ) THEN
    CREATE ROLE swiftpress_secure_file_authorization_owner
      NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE
      NOINHERIT NOREPLICATION NOBYPASSRLS;
  END IF;
END;
$role$;

GRANT USAGE ON SCHEMA public
TO swiftpress_secure_file_authorization_owner;

GRANT SELECT (
  id, submission_id, order_id, file_sequence, storage_scope,
  original_file_name, mime_type, extension, sha256_hex,
  canonical_sha256_hex, original_bucket, original_object_path,
  preview_bucket, preview_object_path, preview_generated_at,
  page_count, validation_status, deleted_at
) ON public.order_files
TO swiftpress_secure_file_authorization_owner;

GRANT SELECT (
  id, branch_id, customer_id, guest_session_id, service_code,
  order_type, status, configuration_locked_at
) ON public.order_submissions
TO swiftpress_secure_file_authorization_owner;

GRANT SELECT (
  id, submission_id, branch_id, customer_id, guest_session_id,
  service_code, order_type, status, queue_lane, pricing_snapshot
) ON public.orders
TO swiftpress_secure_file_authorization_owner;

GRANT SELECT (code, requires_afa)
ON public.services
TO swiftpress_secure_file_authorization_owner;

GRANT SELECT (file_id, status, total_pages)
ON public.file_analyses
TO swiftpress_secure_file_authorization_owner;

-- RLS remains mandatory on every table below. Full SELECT at the isolated
-- no-login owner level is required because PostgreSQL expands the existing
-- table policies while planning the inherited SQL authorization function.
-- Browser roles and service_role receive no table grant from this bridge.
GRANT SELECT ON
  public.order_files,
  public.order_submissions,
  public.orders,
  public.services,
  public.file_analyses
TO swiftpress_secure_file_authorization_owner;

GRANT swiftpress_function_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION
  public.current_user_role(),
  public.current_profile_id(),
  public.current_branch_id(),
  public.is_branch_admin_for(uuid)
TO swiftpress_secure_file_authorization_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;

CREATE POLICY order_files_secure_file_authorization_owner_select
ON public.order_files
FOR SELECT
TO swiftpress_secure_file_authorization_owner
USING (
  COALESCE(
    NULLIF(pg_catalog.current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb->>'role' = 'authenticated'
);

CREATE POLICY order_submissions_secure_file_authorization_owner_select
ON public.order_submissions
FOR SELECT
TO swiftpress_secure_file_authorization_owner
USING (
  COALESCE(
    NULLIF(pg_catalog.current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb->>'role' = 'authenticated'
);

CREATE POLICY orders_secure_file_authorization_owner_select
ON public.orders
FOR SELECT
TO swiftpress_secure_file_authorization_owner
USING (
  COALESCE(
    NULLIF(pg_catalog.current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb->>'role' = 'authenticated'
);

CREATE POLICY services_secure_file_authorization_owner_select
ON public.services
FOR SELECT
TO swiftpress_secure_file_authorization_owner
USING (
  COALESCE(
    NULLIF(pg_catalog.current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb->>'role' = 'authenticated'
);

CREATE POLICY file_analyses_secure_file_authorization_owner_select
ON public.file_analyses
FOR SELECT
TO swiftpress_secure_file_authorization_owner
USING (
  COALESCE(
    NULLIF(pg_catalog.current_setting('request.jwt.claims', true), ''),
    '{}'
  )::jsonb->>'role' = 'authenticated'
);

DROP POLICY order_files_canonical_secure_viewer_owner_select
ON public.order_files;

CREATE POLICY order_files_canonical_secure_viewer_owner_select
ON public.order_files
FOR SELECT
TO swiftpress_registered_order_owner
USING (
  public.swiftpress_is_service_role_request()
  AND deleted_at IS NULL
  AND validation_status = 'valid'
  AND canonical_sha256_hex IS NOT NULL
  AND page_count > 0
  AND (
    storage_scope = 'registered'
    OR (
      storage_scope = 'walk_in_temporary'
      AND order_id IS NOT NULL
      AND EXISTS (
        SELECT 1
        FROM public.order_submissions AS submission_record
        JOIN public.orders AS order_record
          ON order_record.id = order_files.order_id
         AND order_record.submission_id = submission_record.id
        WHERE submission_record.id = order_files.submission_id
          AND submission_record.order_type = 'walk_in'
          AND submission_record.customer_id IS NULL
          AND submission_record.guest_session_id IS NOT NULL
          AND submission_record.service_code IN (
            'bw_print', 'colored_print', 'book_binding'
          )
          AND order_record.order_type = 'walk_in'
          AND order_record.customer_id IS NULL
          AND order_record.guest_session_id = submission_record.guest_session_id
          AND order_record.branch_id = submission_record.branch_id
          AND order_record.service_code = submission_record.service_code
          AND order_record.status IN (
            'confirmed', 'processing', 'ready_for_claiming', 'completed'
          )
          AND order_record.queue_lane = 'standard'
          AND EXISTS (
            SELECT 1
            FROM pg_catalog.jsonb_array_elements(
              order_record.pricing_snapshot->'files'
            ) AS snapshot(value)
            WHERE snapshot.value->>'file_id' = order_files.id::text
              AND snapshot.value->>'canonical_sha256_hex'
                    = order_files.canonical_sha256_hex
          )
      )
    )
  )
  AND CASE extension
    WHEN 'pdf' THEN
      mime_type = 'application/pdf'
      AND sha256_hex = canonical_sha256_hex
      AND original_bucket IS NOT NULL
      AND original_object_path IS NOT NULL
    WHEN 'docx' THEN
      mime_type =
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
      AND preview_bucket IS NOT NULL
      AND preview_object_path IS NOT NULL
      AND preview_generated_at IS NOT NULL
    WHEN 'png' THEN
      storage_scope = 'registered'
      AND mime_type = 'image/png'
      AND page_count = 1
      AND sha256_hex = canonical_sha256_hex
    WHEN 'jpg' THEN
      storage_scope = 'registered'
      AND mime_type = 'image/jpeg'
      AND page_count = 1
      AND sha256_hex = canonical_sha256_hex
    WHEN 'jpeg' THEN
      storage_scope = 'registered'
      AND mime_type = 'image/jpeg'
      AND page_count = 1
      AND sha256_hex = canonical_sha256_hex
    ELSE false
  END
);

COMMENT ON POLICY order_files_canonical_secure_viewer_owner_select
ON public.order_files IS
  'Allows the service-role secure viewer resolver to read Registered canonical artifacts and exact snapshot-bound anchored Guest PDF artifacts.';

GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;

CREATE OR REPLACE FUNCTION public.get_canonical_artifact_for_secure_viewer(
  p_file_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_artifact jsonb;
BEGIN
  IF p_file_id IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical artifact identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'id', file_record.id,
    'extension', file_record.extension,
    'mime_type', file_record.mime_type,
    'sha256_hex', file_record.sha256_hex,
    'canonical_sha256_hex', file_record.canonical_sha256_hex,
    'original_bucket', file_record.original_bucket,
    'original_object_path', file_record.original_object_path,
    'preview_bucket', file_record.preview_bucket,
    'preview_object_path', file_record.preview_object_path,
    'page_count', file_record.page_count
  )
  INTO v_artifact
  FROM public.order_files AS file_record
  WHERE file_record.id = p_file_id
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status = 'valid'
    AND file_record.canonical_sha256_hex IS NOT NULL
    AND file_record.page_count > 0
    AND (
      file_record.storage_scope = 'registered'
      OR (
        file_record.storage_scope = 'walk_in_temporary'
        AND file_record.order_id IS NOT NULL
        AND EXISTS (
          SELECT 1
          FROM public.order_submissions AS submission_record
          JOIN public.orders AS order_record
            ON order_record.id = file_record.order_id
           AND order_record.submission_id = submission_record.id
          WHERE submission_record.id = file_record.submission_id
            AND submission_record.order_type = 'walk_in'
            AND submission_record.customer_id IS NULL
            AND submission_record.guest_session_id IS NOT NULL
            AND submission_record.service_code IN (
              'bw_print', 'colored_print', 'book_binding'
            )
            AND order_record.order_type = 'walk_in'
            AND order_record.customer_id IS NULL
            AND order_record.guest_session_id
                  = submission_record.guest_session_id
            AND order_record.branch_id = submission_record.branch_id
            AND order_record.service_code = submission_record.service_code
            AND order_record.status IN (
              'confirmed', 'processing', 'ready_for_claiming', 'completed'
            )
            AND order_record.queue_lane = 'standard'
            AND EXISTS (
              SELECT 1
              FROM pg_catalog.jsonb_array_elements(
                order_record.pricing_snapshot->'files'
              ) AS snapshot(value)
              WHERE snapshot.value->>'file_id' = file_record.id::text
                AND snapshot.value->>'canonical_sha256_hex'
                      = file_record.canonical_sha256_hex
            )
            AND file_record.original_bucket = 'order-files'
            AND file_record.original_object_path = pg_catalog.format(
              'walk-in/%s/%s/%s',
              submission_record.guest_session_id,
              submission_record.id,
              file_record.file_sequence
            )
            AND (
              file_record.extension = 'pdf'
              OR (
                file_record.extension = 'docx'
                AND file_record.preview_bucket = 'order-files'
                AND file_record.preview_object_path = pg_catalog.format(
                  'validation-previews/registered/%s/%s.pdf',
                  submission_record.id,
                  file_record.id
                )
              )
            )
        )
      )
    )
    AND CASE file_record.extension
      WHEN 'pdf' THEN
        file_record.mime_type = 'application/pdf'
        AND file_record.sha256_hex = file_record.canonical_sha256_hex
        AND file_record.original_bucket IS NOT NULL
        AND file_record.original_object_path IS NOT NULL
      WHEN 'docx' THEN
        file_record.mime_type =
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
        AND file_record.preview_bucket IS NOT NULL
        AND file_record.preview_object_path IS NOT NULL
        AND file_record.preview_generated_at IS NOT NULL
      WHEN 'png' THEN
        file_record.storage_scope = 'registered'
        AND file_record.mime_type = 'image/png'
        AND file_record.page_count = 1
        AND file_record.sha256_hex = file_record.canonical_sha256_hex
        AND EXISTS (
          SELECT 1
          FROM public.order_submissions AS submission_record
          WHERE submission_record.id = file_record.submission_id
            AND submission_record.service_code = 'tarpaulin_printing'
        )
      WHEN 'jpg' THEN
        file_record.storage_scope = 'registered'
        AND file_record.mime_type = 'image/jpeg'
        AND file_record.page_count = 1
        AND file_record.sha256_hex = file_record.canonical_sha256_hex
        AND EXISTS (
          SELECT 1
          FROM public.order_submissions AS submission_record
          WHERE submission_record.id = file_record.submission_id
            AND submission_record.service_code = 'tarpaulin_printing'
        )
      WHEN 'jpeg' THEN
        file_record.storage_scope = 'registered'
        AND file_record.mime_type = 'image/jpeg'
        AND file_record.page_count = 1
        AND file_record.sha256_hex = file_record.canonical_sha256_hex
        AND EXISTS (
          SELECT 1
          FROM public.order_submissions AS submission_record
          WHERE submission_record.id = file_record.submission_id
            AND submission_record.service_code = 'tarpaulin_printing'
        )
      ELSE false
    END;

  IF v_artifact IS NULL THEN
    RAISE EXCEPTION 'SwiftPress canonical viewer artifact is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_artifact;
END;
$function$;

CREATE OR REPLACE FUNCTION public.can_access_photo_original(
  p_order_id uuid,
  p_file_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_allowed boolean := false;
BEGIN
  IF public.current_profile_id() IS NULL THEN
    RETURN false;
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.order_files AS file_record
    JOIN public.orders AS order_record
      ON order_record.id = file_record.order_id
    JOIN public.order_submissions AS submission_record
      ON submission_record.id = file_record.submission_id
     AND submission_record.id = order_record.submission_id
    WHERE file_record.id = p_file_id
      AND order_record.id = p_order_id
      AND order_record.service_code = 'photo_print'
      AND submission_record.service_code = 'photo_print'
      AND file_record.deleted_at IS NULL
      AND file_record.validation_status = 'valid'
      AND file_record.original_bucket = 'order-files'
      AND file_record.original_object_path IS NOT NULL
      AND file_record.mime_type IN ('image/jpeg', 'image/png')
      AND file_record.extension IN ('jpg', 'jpeg', 'png')
      AND file_record.sha256_hex ~ '^[0-9a-f]{64}$'
      AND order_record.pricing_snapshot->'file'->>'id'
            = file_record.id::text
      AND order_record.pricing_snapshot->'file'->>'sha256_hex'
            = file_record.sha256_hex
      AND (
        (
          file_record.storage_scope = 'registered'
          AND submission_record.order_type = 'registered'
          AND submission_record.customer_id IS NOT NULL
          AND submission_record.guest_session_id IS NULL
          AND order_record.order_type = 'registered'
          AND order_record.customer_id = submission_record.customer_id
          AND order_record.guest_session_id IS NULL
          AND file_record.original_object_path = pg_catalog.format(
            'registered/%s/%s/%s',
            submission_record.customer_id,
            submission_record.id,
            file_record.file_sequence
          )
        )
        OR (
          file_record.storage_scope = 'walk_in_temporary'
          AND submission_record.order_type = 'walk_in'
          AND submission_record.customer_id IS NULL
          AND submission_record.guest_session_id IS NOT NULL
          AND order_record.order_type = 'walk_in'
          AND order_record.customer_id IS NULL
          AND order_record.guest_session_id
                = submission_record.guest_session_id
          AND file_record.original_object_path = pg_catalog.format(
            'walk-in/%s/%s/%s',
            submission_record.guest_session_id,
            submission_record.id,
            file_record.file_sequence
          )
        )
      )
      AND (
        (
          public.current_user_role() = 'branch_admin'
          AND order_record.status IN (
            'confirmed', 'processing', 'ready_for_claiming', 'completed'
          )
          AND public.is_branch_admin_for(order_record.branch_id)
        )
        OR (
          public.current_user_role() = 'customer'
          AND order_record.order_type = 'registered'
          AND order_record.customer_id = public.current_profile_id()
        )
      )
  ) INTO v_allowed;

  RETURN v_allowed;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_photo_original_for_secure_download(
  p_order_id uuid,
  p_file_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION
      'SwiftPress original Photo resolver requires the trusted service boundary'
      USING ERRCODE = '42501';
  END IF;

  SELECT pg_catalog.jsonb_build_object(
    'file_id', file_record.id,
    'order_id', order_record.id,
    'original_file_name', file_record.original_file_name,
    'mime_type', file_record.mime_type,
    'bucket', file_record.original_bucket,
    'object_path', file_record.original_object_path,
    'sha256_hex', file_record.sha256_hex,
    'storage_scope', file_record.storage_scope
  )
  INTO v_result
  FROM public.order_files AS file_record
  JOIN public.orders AS order_record
    ON order_record.id = file_record.order_id
  JOIN public.order_submissions AS submission_record
    ON submission_record.id = file_record.submission_id
   AND submission_record.id = order_record.submission_id
  WHERE file_record.id = p_file_id
    AND order_record.id = p_order_id
    AND order_record.service_code = 'photo_print'
    AND submission_record.service_code = 'photo_print'
    AND file_record.deleted_at IS NULL
    AND file_record.validation_status = 'valid'
    AND file_record.original_bucket = 'order-files'
    AND file_record.original_object_path IS NOT NULL
    AND file_record.mime_type IN ('image/jpeg', 'image/png')
    AND file_record.extension IN ('jpg', 'jpeg', 'png')
    AND file_record.sha256_hex ~ '^[0-9a-f]{64}$'
    AND order_record.pricing_snapshot->'file'->>'id'
          = file_record.id::text
    AND order_record.pricing_snapshot->'file'->>'sha256_hex'
          = file_record.sha256_hex
    AND (
      (
        file_record.storage_scope = 'registered'
        AND submission_record.order_type = 'registered'
        AND submission_record.customer_id IS NOT NULL
        AND submission_record.guest_session_id IS NULL
        AND order_record.order_type = 'registered'
        AND order_record.customer_id = submission_record.customer_id
        AND order_record.guest_session_id IS NULL
        AND file_record.original_object_path = pg_catalog.format(
          'registered/%s/%s/%s',
          submission_record.customer_id,
          submission_record.id,
          file_record.file_sequence
        )
      )
      OR (
        file_record.storage_scope = 'walk_in_temporary'
        AND submission_record.order_type = 'walk_in'
        AND submission_record.customer_id IS NULL
        AND submission_record.guest_session_id IS NOT NULL
        AND order_record.order_type = 'walk_in'
        AND order_record.customer_id IS NULL
        AND order_record.guest_session_id
              = submission_record.guest_session_id
        AND file_record.original_object_path = pg_catalog.format(
          'walk-in/%s/%s/%s',
          submission_record.guest_session_id,
          submission_record.id,
          file_record.file_sequence
        )
      )
    );

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress original Photo is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION
  public.get_canonical_artifact_for_secure_viewer(uuid),
  public.can_access_photo_original(uuid, uuid),
  public.get_photo_original_for_secure_download(uuid, uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.can_access_photo_original(uuid, uuid)
TO authenticated;

GRANT EXECUTE ON FUNCTION
  public.get_canonical_artifact_for_secure_viewer(uuid),
  public.get_photo_original_for_secure_download(uuid, uuid)
TO service_role;

RESET ROLE;
GRANT CREATE ON SCHEMA public
TO swiftpress_secure_file_authorization_owner;
GRANT swiftpress_secure_file_authorization_owner
TO swiftpress_registered_order_owner
  WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_registered_order_owner;
ALTER FUNCTION public.can_view_canonical_artifact(uuid)
OWNER TO swiftpress_secure_file_authorization_owner;
ALTER FUNCTION public.can_access_photo_original(uuid, uuid)
OWNER TO swiftpress_secure_file_authorization_owner;
RESET ROLE;
REVOKE swiftpress_secure_file_authorization_owner
FROM swiftpress_registered_order_owner;
REVOKE CREATE ON SCHEMA public
FROM swiftpress_secure_file_authorization_owner;
REVOKE swiftpress_registered_order_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;

REVOKE ALL ON FUNCTION
  public.can_view_canonical_artifact(uuid),
  public.can_access_photo_original(uuid, uuid)
FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION
  public.can_view_canonical_artifact(uuid),
  public.can_access_photo_original(uuid, uuid)
TO authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;
