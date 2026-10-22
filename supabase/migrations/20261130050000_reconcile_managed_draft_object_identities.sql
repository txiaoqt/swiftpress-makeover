BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED. Exact current read/removal bodies preserved except namespace
-- predicates. No financial, release, pricing, queue or claim-token changes.
-- New path shapes are backed by the exact provenance trigger in 160000.
CREATE TEMP TABLE cp03a_mapping_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
 WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_secure_file_authorization_owner'::regrole,'swiftpress_file_removal_owner'::regrole);
DO $guard$ BEGIN
 IF current_user<>'postgres' OR EXISTS(SELECT 1 FROM pg_catalog.pg_roles
  WHERE oid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_secure_file_authorization_owner'::regrole,'swiftpress_file_removal_owner'::regrole) AND (rolcanlogin OR rolinherit OR rolsuper OR rolbypassrls OR rolcreaterole OR rolcreatedb OR rolreplication))
  OR EXISTS(SELECT 1 FROM cp03a_mapping_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE oid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_secure_file_authorization_owner'::regrole,'swiftpress_file_removal_owner'::regrole) AND pg_catalog.has_schema_privilege(oid,'public','CREATE')) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Mapping installation authority requires review'; END IF;
END $guard$;

GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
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
            AND public.cp03a_file_path_matches(file_record.original_object_path,pg_catalog.format(
              'walk-in/%s/%s/%s',
              submission_record.guest_session_id,
              submission_record.id,
              file_record.file_sequence
            ))
            AND (
              file_record.extension = 'pdf'
              OR (
                file_record.extension = 'docx'
                AND file_record.preview_bucket = 'order-files'
                AND public.cp03a_file_path_matches(file_record.preview_object_path,pg_catalog.format(
                  'validation-previews/registered/%s/%s.pdf',
                  submission_record.id,
                  file_record.id
                ))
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
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_secure_file_authorization_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_secure_file_authorization_owner;
SET LOCAL ROLE swiftpress_secure_file_authorization_owner;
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
          AND public.cp03a_file_path_matches(file_record.original_object_path,pg_catalog.format(
            'registered/%s/%s/%s',
            submission_record.customer_id,
            submission_record.id,
            file_record.file_sequence
          ))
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
          AND public.cp03a_file_path_matches(file_record.original_object_path,pg_catalog.format(
            'walk-in/%s/%s/%s',
            submission_record.guest_session_id,
            submission_record.id,
            file_record.file_sequence
          ))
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
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_secure_file_authorization_owner;
REVOKE swiftpress_secure_file_authorization_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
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
        AND public.cp03a_file_path_matches(file_record.original_object_path,pg_catalog.format(
          'registered/%s/%s/%s',
          submission_record.customer_id,
          submission_record.id,
          file_record.file_sequence
        ))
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
        AND public.cp03a_file_path_matches(file_record.original_object_path,pg_catalog.format(
          'walk-in/%s/%s/%s',
          submission_record.guest_session_id,
          submission_record.id,
          file_record.file_sequence
        ))
      )
    );

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress original Photo is unavailable'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_file_removal_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.customer_draft_file_removal_core(
  p_operation text,p_actor text,p_customer_id uuid,p_session_id uuid,
  p_access_token text,p_submission_id uuid,p_file_id uuid)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog
AS $function$
DECLARE s record; f record; c jsonb; expected_path text; preview_path text; expected_scope text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted file-removal boundary required' USING ERRCODE='42501';
  END IF;
  IF p_submission_id IS NULL OR p_file_id IS NULL OR
    p_operation NOT IN ('prepare','finalize') OR p_actor NOT IN ('registered','guest') THEN
    RAISE EXCEPTION 'Invalid file-removal request' USING ERRCODE='22023';
  END IF;
  IF p_actor='guest' THEN
    c:=public.validate_guest_access_token(p_session_id,p_access_token);
  ELSIF p_customer_id IS NULL THEN
    RAISE EXCEPTION 'Invalid customer' USING ERRCODE='22023';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'swiftpress:file-analysis:file:'||p_file_id::text,0));
  SELECT x.id,x.service_code,x.photo_option_id,x.calculation_snapshot
  INTO s FROM public.order_submissions x
  WHERE x.id=p_submission_id AND x.status='draft' AND
    x.configuration_locked_at IS NULL AND
    (x.branch_locked_at IS NOT NULL OR
      (p_operation='finalize' AND p_actor='guest' AND EXISTS
        (SELECT 1 FROM public.order_files staged WHERE staged.id=p_file_id AND
          staged.submission_id=x.id AND staged.deleted_at IS NOT NULL AND
          staged.deletion_reason='customer_removed_before_proceed' AND
          staged.validation_status='pending'))) AND
    ((p_actor='registered' AND x.order_type='registered' AND
      x.customer_id=p_customer_id AND x.guest_session_id IS NULL) OR
     (p_actor='guest' AND x.order_type='walk_in' AND x.customer_id IS NULL AND
      x.guest_session_id=p_session_id AND x.branch_id=(c->>'branch_id')::uuid AND
      x.expires_at>pg_catalog.clock_timestamp()))
  FOR SHARE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','protected'); END IF;
  SELECT x.id,x.file_sequence,x.order_id,x.original_bucket,x.original_object_path,
    x.storage_scope,x.cleanup_claimed_at,x.cleanup_claim_id,x.deleted_at,
    x.deletion_reason,x.extension,x.preview_bucket,x.preview_object_path
  INTO f FROM public.order_files x
    WHERE x.id=p_file_id AND x.submission_id=p_submission_id FOR UPDATE;
  IF NOT FOUND THEN RETURN pg_catalog.jsonb_build_object('status','already_removed'); END IF;
  expected_path:=pg_catalog.format('%s/%s/%s/%s',
    CASE WHEN p_actor='guest' THEN 'walk-in' ELSE 'registered' END,
    CASE WHEN p_actor='guest' THEN p_session_id ELSE p_customer_id END,
    p_submission_id,f.file_sequence);
  IF public.cp03a_file_path_matches(f.original_object_path,expected_path) THEN expected_path:=f.original_object_path; END IF;
  expected_scope:=CASE WHEN p_actor='guest' THEN 'walk_in_temporary' ELSE 'registered' END;
  IF f.order_id IS NOT NULL OR f.original_bucket IS DISTINCT FROM 'order-files' OR
    f.original_object_path IS DISTINCT FROM expected_path OR
    f.storage_scope::text IS DISTINCT FROM
      expected_scope OR
    f.cleanup_claimed_at IS NOT NULL OR f.cleanup_claim_id IS NOT NULL THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  IF cardinality(string_to_array(f.original_object_path,'/'))=5
    AND public.has_unresolved_draft_writes(p_submission_id,p_file_id) THEN
    RETURN pg_catalog.jsonb_build_object('status','retryable');
  END IF;
  IF EXISTS (SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id) OR
     EXISTS (SELECT 1 FROM public.submission_finishing_items i
       WHERE i.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.submission_cost_items i
       WHERE i.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=s.id) OR
     EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=s.id) OR
     (s.service_code='photo_print' AND
       (s.photo_option_id IS NOT NULL OR
        s.calculation_snapshot ? 'draft_photo_configuration' OR
        s.calculation_snapshot ? 'photo_configuration')) OR
     (s.service_code='tarpaulin_printing' AND
       (EXISTS (SELECT 1 FROM public.submission_tarpaulin_details d WHERE d.submission_id=s.id) OR
        EXISTS (SELECT 1 FROM public.submission_tarpaulin_addons a WHERE a.submission_id=s.id) OR
        s.calculation_snapshot ? 'draft_tarpaulin_configuration' OR
        s.calculation_snapshot ? 'tarpaulin_configuration')) THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  IF f.deleted_at IS NOT NULL AND
     f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed' THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  preview_path:=CASE WHEN f.extension='docx' THEN
    pg_catalog.format('validation-previews/registered/%s/%s.pdf',s.id,f.id)
    ELSE NULL END;
  IF cardinality(string_to_array(f.original_object_path,'/'))=5 THEN
    IF f.preview_object_path IS NULL OR public.cp03a_file_path_matches(f.preview_object_path,preview_path) THEN preview_path:=f.preview_object_path; END IF;
  ELSIF f.preview_object_path IS NOT NULL AND public.cp03a_file_path_matches(f.preview_object_path,preview_path) THEN preview_path:=f.preview_object_path; END IF;
  IF f.preview_object_path IS NOT NULL AND
     (f.preview_bucket IS DISTINCT FROM 'order-files' OR
      f.preview_object_path IS DISTINCT FROM preview_path) THEN
    RETURN pg_catalog.jsonb_build_object('status','protected');
  END IF;
  IF p_operation='prepare' AND f.deleted_at IS NULL THEN
    UPDATE public.order_files x SET deleted_at=pg_catalog.clock_timestamp(),
      deletion_reason='customer_removed_before_proceed',retention_delete_at=NULL
    WHERE x.id=f.id;
  END IF;
  IF p_operation='finalize' THEN
    IF f.deleted_at IS NULL OR
       f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed' THEN
      RETURN pg_catalog.jsonb_build_object('status','protected');
    END IF;
    PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      'swiftpress:order-files:'||expected_path,0));
    IF EXISTS (SELECT 1 FROM storage.objects o
      WHERE o.bucket_id='order-files' AND o.name IN (expected_path,preview_path)) THEN
      RETURN pg_catalog.jsonb_build_object('status','retryable');
    END IF;
    DELETE FROM public.order_files x WHERE x.id=f.id;
    RETURN pg_catalog.jsonb_build_object('status','removed');
  END IF;
  RETURN pg_catalog.jsonb_build_object('status','prepared','file_id',f.id,
    'submission_id',s.id,'file_sequence',f.file_sequence,
    'storage_scope',f.storage_scope,'original_bucket','order-files',
    'original_object_path',expected_path,'preview_bucket',
    CASE WHEN preview_path IS NULL THEN NULL ELSE 'order-files' END,
    'preview_object_path',preview_path);
END $function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_removal_owner;
REVOKE swiftpress_file_removal_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.guest_due(p_file_id uuid) RETURNS timestamptz
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT greatest(g.sanitized_at+interval '24 hours',
  coalesce(f.retention_delete_at,g.sanitized_at+interval '24 hours'))
 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
 JOIN public.guest_sessions g ON g.id=s.guest_session_id
 WHERE f.id=p_file_id AND f.order_id IS NULL AND f.deleted_at IS NULL
  AND f.storage_scope='walk_in_temporary' AND s.order_type='walk_in' AND s.customer_id IS NULL
  AND g.status='terminated' AND g.sanitized_at IS NOT NULL
  AND f.original_bucket='order-files'
  AND public.cp03a_file_path_matches(f.original_object_path,'walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||f.file_sequence::text)
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
  AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)
 $f$;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.cleanup_due(p_file_id uuid) RETURNS timestamptz
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v record; v_due timestamptz;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT f.id,f.submission_id,f.order_id,f.file_sequence,f.storage_scope,f.deleted_at,f.cleanup_claimed_at,
  f.original_bucket,f.original_object_path,f.preview_bucket,f.preview_object_path,
  s.customer_id,s.guest_session_id,s.order_type,s.status AS submission_status,
  s.configuration_locked_at INTO v FROM public.order_files f
  JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF v.deleted_at IS NOT NULL OR v.cleanup_claimed_at IS NOT NULL OR v.order_id IS NOT NULL OR v.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v.submission_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v.submission_id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v.submission_id)
  OR EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=p_file_id AND status IN ('queued','processing'))
  OR public.has_unresolved_draft_writes(v.submission_id,p_file_id) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file
  CROSS JOIN LATERAL (VALUES(v.original_bucket,v.original_object_path),(v.preview_bucket,v.preview_object_path)) obj(bucket,path)
  WHERE other_file.id<>p_file_id AND obj.path IS NOT NULL AND
   ((other_file.original_bucket=obj.bucket AND other_file.original_object_path=obj.path)
    OR (other_file.preview_bucket=obj.bucket AND other_file.preview_object_path=obj.path))) THEN RETURN NULL; END IF;
 IF v.order_type='registered' AND v.submission_status='expired' AND v.guest_session_id IS NULL THEN
  SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
   WHERE submission_id=v.submission_id AND customer_id=v.customer_id AND abandoned_at IS NOT NULL;
  -- The namespace check complements the exact ledger and insertion provenance
  -- guard. Prefix matching alone never establishes ownership or finality.
  IF v.storage_scope IS DISTINCT FROM 'registered' OR v.original_bucket IS DISTINCT FROM 'order-files' OR NOT public.cp03a_file_path_matches(v.original_object_path,
   'registered/'||v.customer_id::text||'/'||v.submission_id::text||'/'||v.file_sequence::text) THEN RETURN NULL; END IF;
 ELSIF v.order_type='walk_in' THEN
  v_due:=swiftpress_abandoned_drafts.guest_due(p_file_id);
 ELSE RETURN NULL; END IF;
 IF v.preview_object_path IS NOT NULL AND (v.preview_bucket IS DISTINCT FROM 'order-files'
  OR NOT public.cp03a_file_path_matches(v.preview_object_path,'validation-previews/registered/'||v.submission_id::text||'/'||v.id::text||'.pdf'))
 THEN RETURN NULL; END IF;
 IF v_due>statement_timestamp() THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.coordinate_abandoned_draft_cleanup(p_session_limit integer DEFAULT 10,p_file_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v record; v_receipt_cursor uuid; v_receipts integer:=0; v_cursor uuid; v_count integer:=0; v_guest_count integer:=0;
 v_guest_deadline timestamptz; v_guest_session uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_session_limit IS NULL OR p_session_limit NOT BETWEEN 1 AND 10
  OR p_file_limit IS NULL OR p_file_limit NOT BETWEEN 1 AND 10 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid coordinator bounds'; END IF;
 -- Serialize all discovery, including Guest expiration, before any mutation.
 PERFORM 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton FOR UPDATE SKIP LOCKED;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled) THEN
  RETURN jsonb_build_object('protocol',1,'ready',false); END IF;
 PERFORM swiftpress_abandoned_drafts.coordinate_registered_deadlines(p_session_limit,p_file_limit);
 SELECT last_guest_deadline,last_guest_session INTO v_guest_deadline,v_guest_session
  FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
 -- Two indexed deadline probes, at most ten Guest sessions total. Never call
 -- the historical unbounded terminate_expired_guest_sessions() batch.
 FOR v IN SELECT g.id,g.status,d.due FROM public.guest_sessions g JOIN (
  SELECT id,due FROM (
   (SELECT id,submission_expires_at AS due FROM public.guest_sessions WHERE status='open'
     AND sanitized_at IS NULL AND submission_expires_at<=statement_timestamp()
     AND (v_guest_deadline IS NULL OR (submission_expires_at,id)>(v_guest_deadline,v_guest_session))
     ORDER BY submission_expires_at,id LIMIT p_session_limit)
   UNION ALL
   (SELECT id,fallback_expires_at AS due FROM public.guest_sessions WHERE status='anchored'
     AND sanitized_at IS NULL AND fallback_expires_at<=statement_timestamp()
     AND (v_guest_deadline IS NULL OR (fallback_expires_at,id)>(v_guest_deadline,v_guest_session))
     ORDER BY fallback_expires_at,id LIMIT p_session_limit)
  ) deadlines ORDER BY due,id LIMIT p_session_limit) d ON d.id=g.id ORDER BY d.due,g.id FOR UPDATE OF g SKIP LOCKED
 LOOP
  UPDATE swiftpress_abandoned_drafts.coordinator SET last_guest_deadline=v.due,last_guest_session=v.id WHERE singleton;
  v_guest_count:=v_guest_count+1;
  -- Sanitization of a legitimate order's session is not abandonment. Leave
  -- those sessions to their existing workflow, with no cleanup classification.
  IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.guest_session_id=v.id
   AND (s.configuration_locked_at IS NOT NULL OR s.status<>'draft'
    OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
    OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id))) THEN CONTINUE; END IF;
  PERFORM public.sanitize_guest_session(v.id,CASE WHEN v.status='open'
   THEN 'submission_timeout'::public.guest_session_termination_reason ELSE 'fallback_timeout'::public.guest_session_termination_reason END);
 END LOOP;
 IF v_guest_count=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator
  SET last_guest_deadline=NULL,last_guest_session=NULL WHERE singleton; END IF;
 -- Recover a crashed executor into REVIEW, even though readiness correctly
 -- refuses another claim while that executor still occupies the exclusion.
 IF pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN
  UPDATE swiftpress_abandoned_drafts.executions SET state='review',ended_at=clock_timestamp()
   WHERE state='active' AND lease_until<=clock_timestamp();
  UPDATE swiftpress_abandoned_drafts.cleanup_queue q SET state='review',blocked_reason='executor_finality_unknown'
   FROM swiftpress_abandoned_drafts.executions e WHERE e.id=q.execution_id AND e.state='review' AND q.state='leased';
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND writer_model_accepted AND identity_mapping_ready) THEN
  SELECT last_receipt_attempt INTO v_receipt_cursor FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
  FOR v IN SELECT attempt_id FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain'
   AND (v_receipt_cursor IS NULL OR attempt_id>v_receipt_cursor) ORDER BY attempt_id LIMIT p_file_limit
  LOOP
   PERFORM swiftpress_abandoned_drafts.settle_managed_write(v.attempt_id);
   UPDATE swiftpress_abandoned_drafts.coordinator SET last_receipt_attempt=v.attempt_id WHERE singleton;
   v_receipts:=v_receipts+1;
  END LOOP;
  IF v_receipts=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator SET last_receipt_attempt=NULL WHERE singleton; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND eligibility_enabled) THEN
  SELECT last_write_attempt INTO v_cursor FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
  FOR v IN SELECT attempt_id,logical_file_id FROM swiftpress_abandoned_drafts.writes WHERE state='resolved'
   AND logical_file_id IS NOT NULL AND (v_cursor IS NULL OR attempt_id>v_cursor)
   ORDER BY attempt_id LIMIT p_file_limit
  LOOP
   PERFORM public.enqueue_abandoned_draft_file_cleanup(v.logical_file_id);
   UPDATE swiftpress_abandoned_drafts.coordinator SET last_write_attempt=v.attempt_id WHERE singleton;
   v_count:=v_count+1;
  END LOOP;
  IF v_count=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator SET last_write_attempt=NULL WHERE singleton; END IF;
 END IF;
 RETURN jsonb_build_object('protocol',1,'ready',EXISTS(
  SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c WHERE c.singleton AND c.eligibility_enabled AND c.deletion_enabled
   AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review'))
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=clock_timestamp())));
END $f$;
CREATE OR REPLACE FUNCTION public.abandoned_draft_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE c.singleton AND c.schedule_enabled AND c.lifecycle_enabled AND (
   EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='open' AND sanitized_at IS NULL AND submission_expires_at<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='anchored' AND sanitized_at IS NULL AND fallback_expires_at<=statement_timestamp())
   OR (c.eligibility_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE state='resolved' AND logical_file_id IS NOT NULL))
   OR (c.writer_model_accepted AND c.identity_mapping_ready AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain'))
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active' AND lease_until<=statement_timestamp())
   OR (c.deletion_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp()))))
 $f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

GRANT swiftpress_file_removal_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.guest_customer_removed_cleanup_eligible(p_file_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
  SELECT EXISTS (
    SELECT 1 FROM public.order_files f
    JOIN public.order_submissions s ON s.id=f.submission_id
    JOIN public.guest_sessions g ON g.id=s.guest_session_id
    WHERE f.id=p_file_id AND f.deleted_at IS NOT NULL
      AND f.deletion_reason='customer_removed_before_proceed' AND f.order_id IS NULL
      AND f.storage_scope='walk_in_temporary' AND f.original_bucket='order-files'
      AND public.cp03a_file_path_matches(f.original_object_path,pg_catalog.format('walk-in/%s/%s/%s',g.id,s.id,f.file_sequence))
      AND (cardinality(string_to_array(f.original_object_path,'/'))=4 OR NOT public.has_unresolved_draft_writes(s.id,f.id))
      AND ((f.preview_bucket IS NULL AND f.preview_object_path IS NULL) OR
        (f.preview_bucket='order-files' AND public.cp03a_file_path_matches(f.preview_object_path,
          pg_catalog.format('validation-previews/registered/%s/%s.pdf',s.id,f.id))))
      AND s.order_type='walk_in' AND s.customer_id IS NULL
      AND s.service_code IN ('book_binding','bw_print','colored_print','photo_print')
      AND s.status IN ('draft','expired') AND s.configuration_locked_at IS NULL
      AND (g.status='terminated' OR g.sanitized_at IS NOT NULL OR
        (g.status='open' AND g.submission_expires_at<=pg_catalog.clock_timestamp()) OR
        (g.status='anchored' AND g.fallback_expires_at<=pg_catalog.clock_timestamp()) OR
        s.expires_at<=pg_catalog.clock_timestamp())
      AND s.photo_option_id IS NULL
      AND NOT (s.calculation_snapshot ?| ARRAY['draft_photo_configuration',
        'photo_configuration','draft_tarpaulin_configuration','tarpaulin_configuration'])
      AND NOT EXISTS (SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_finishing_items i WHERE i.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_cost_items i WHERE i.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_tarpaulin_details d WHERE d.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.submission_tarpaulin_addons a WHERE a.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=s.id)
      AND NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=s.id)
  )
$f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_removal_owner;
REVOKE swiftpress_file_removal_owner FROM postgres GRANTED BY postgres;

DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_secure_file_authorization_owner'::regrole,'swiftpress_file_removal_owner'::regrole) EXCEPT SELECT * FROM cp03a_mapping_members)
 UNION ALL (SELECT * FROM cp03a_mapping_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_secure_file_authorization_owner'::regrole,'swiftpress_file_removal_owner'::regrole)))
 OR EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE oid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_secure_file_authorization_owner'::regrole,'swiftpress_file_removal_owner'::regrole) AND pg_catalog.has_schema_privilege(oid,'public','CREATE')) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Mapping security postcondition failed'; END IF;
END $post$;
COMMIT;
