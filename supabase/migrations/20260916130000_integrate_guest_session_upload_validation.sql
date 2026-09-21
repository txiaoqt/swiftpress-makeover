-- SWIFTPRESS DB-1A: final Guest pre-payment session, upload, and validation contract.
-- Forward-only integration against the completed Branch Admin baseline.
-- Each reconciled RPC is defined once in dependency-safe order.
BEGIN;
-- Final contract source reconciled from 20260906120000_create_guest_session_security.sql

-- Protected Guest session lifecycle. Raw access tokens are returned once to the
-- trusted application server and only adaptive hashes are stored.

GRANT SELECT, INSERT, UPDATE ON public.guest_sessions TO swiftpress_function_owner;
GRANT SELECT ON public.branches TO swiftpress_function_owner;

CREATE OR REPLACE FUNCTION public.create_guest_session(p_branch_id uuid)
RETURNS TABLE(session_id uuid, access_token text, submission_expires_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_token text;
BEGIN
  IF p_branch_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.branches AS branch_record
    WHERE branch_record.id = p_branch_id AND branch_record.is_active
  ) THEN
    RAISE EXCEPTION 'SwiftPress Guest branch is unavailable' USING ERRCODE = '22023';
  END IF;

  v_token := pg_catalog.encode(extensions.gen_random_bytes(32), 'hex');

  RETURN QUERY
  INSERT INTO public.guest_sessions(branch_id, access_token_hash)
  VALUES (p_branch_id, extensions.crypt(v_token, extensions.gen_salt('bf', 12)))
  RETURNING id, v_token, guest_sessions.submission_expires_at;
END;
$function$;

CREATE OR REPLACE FUNCTION public.validate_guest_access_token(
  p_session_id uuid,
  p_access_token text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = pg_catalog
AS $function$
DECLARE
  v_session public.guest_sessions%ROWTYPE;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  IF p_session_id IS NULL OR p_access_token IS NULL
     OR p_access_token !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'SwiftPress Guest credentials are invalid' USING ERRCODE = '28000';
  END IF;

  SELECT * INTO v_session
  FROM public.guest_sessions
  WHERE id = p_session_id;

  IF NOT FOUND
     OR v_session.status = 'terminated'
     OR v_session.sanitized_at IS NOT NULL
     OR extensions.crypt(p_access_token, v_session.access_token_hash)
        IS DISTINCT FROM v_session.access_token_hash
     OR (v_session.status = 'open' AND v_session.submission_expires_at <= v_now)
     OR (v_session.status = 'anchored' AND v_session.fallback_expires_at <= v_now) THEN
    RAISE EXCEPTION 'SwiftPress Guest credentials are invalid or expired' USING ERRCODE = '28000';
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'session_id', v_session.id,
    'branch_id', v_session.branch_id,
    'status', v_session.status,
    'submission_expires_at', v_session.submission_expires_at,
    'fallback_expires_at', v_session.fallback_expires_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.anchor_guest_session(p_session_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_session public.guest_sessions%ROWTYPE;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  SELECT * INTO v_session FROM public.guest_sessions
  WHERE id = p_session_id FOR UPDATE;

  IF NOT FOUND OR v_session.status = 'terminated' OR v_session.sanitized_at IS NOT NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest session is unavailable' USING ERRCODE = 'P0002';
  END IF;

  IF v_session.status = 'open' AND v_session.submission_expires_at <= v_now THEN
    RAISE EXCEPTION 'SwiftPress Guest session has expired' USING ERRCODE = '55000';
  END IF;

  IF v_session.status = 'open' THEN
    UPDATE public.guest_sessions
    SET status = 'anchored', anchored_at = v_now,
        fallback_expires_at = v_now + pg_catalog.make_interval(hours => 72)
    WHERE id = p_session_id
    RETURNING * INTO v_session;
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'session_id', v_session.id,
    'branch_id', v_session.branch_id,
    'status', v_session.status,
    'fallback_expires_at', v_session.fallback_expires_at
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.sanitize_guest_session(
  p_session_id uuid,
  p_reason public.guest_session_termination_reason
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  IF p_session_id IS NULL OR p_reason IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest termination input is invalid' USING ERRCODE = '22023';
  END IF;

  UPDATE public.guest_sessions
  SET status = 'terminated', terminated_at = COALESCE(terminated_at, v_now),
      termination_reason = COALESCE(termination_reason, p_reason),
      sanitized_at = COALESCE(sanitized_at, v_now),
      access_token_hash = 'sanitized:' || id::text
  WHERE id = p_session_id AND sanitized_at IS NULL;

  RETURN FOUND;
END;
$function$;

CREATE OR REPLACE FUNCTION public.terminate_expired_guest_sessions()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_count integer;
  v_now timestamptz := pg_catalog.clock_timestamp();
BEGIN
  UPDATE public.guest_sessions
  SET status = 'terminated',
      terminated_at = v_now,
      termination_reason = CASE status
        WHEN 'open' THEN 'submission_timeout'::public.guest_session_termination_reason
        ELSE 'fallback_timeout'::public.guest_session_termination_reason
      END,
      sanitized_at = v_now,
      access_token_hash = 'sanitized:' || id::text
  WHERE sanitized_at IS NULL
    AND ((status = 'open' AND submission_expires_at <= v_now)
      OR (status = 'anchored' AND fallback_expires_at <= v_now));

  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$function$;

REVOKE ALL ON FUNCTION
  public.create_guest_session(uuid),
  public.validate_guest_access_token(uuid, text),
  public.anchor_guest_session(uuid),
  public.sanitize_guest_session(uuid, public.guest_session_termination_reason),
  public.terminate_expired_guest_sessions()
FROM PUBLIC, anon, authenticated;

-- PostgreSQL requires temporary schema CREATE and role membership for the
-- ownership transfer. Both are removed before this transaction commits.
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;

ALTER FUNCTION public.create_guest_session(uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.validate_guest_access_token(uuid, text) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.anchor_guest_session(uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.sanitize_guest_session(uuid, public.guest_session_termination_reason) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.terminate_expired_guest_sessions() OWNER TO swiftpress_function_owner;

REVOKE ALL ON FUNCTION public.create_guest_session(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.validate_guest_access_token(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.anchor_guest_session(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sanitize_guest_session(uuid, public.guest_session_termination_reason) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.terminate_expired_guest_sessions() FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.create_guest_session(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.validate_guest_access_token(uuid, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.anchor_guest_session(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.sanitize_guest_session(uuid, public.guest_session_termination_reason) TO service_role;
GRANT EXECUTE ON FUNCTION public.terminate_expired_guest_sessions() TO service_role;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906123000_create_guest_draft_submission.sql

CREATE POLICY order_submissions_protected_owner_insert_walk_in
ON public.order_submissions
FOR INSERT
TO swiftpress_function_owner
WITH CHECK (
  order_type = 'walk_in'::public.order_type
  AND customer_id IS NULL
  AND guest_session_id IS NOT NULL
  AND status = 'draft'::public.submission_status
  AND branch_locked_at IS NULL
  AND configuration_locked_at IS NULL
  AND EXISTS (
    SELECT 1 FROM public.guest_sessions AS guest_record
    WHERE guest_record.id = guest_session_id
      AND guest_record.branch_id = branch_id
      AND guest_record.status = 'open'
      AND guest_record.submission_expires_at > pg_catalog.clock_timestamp()
  )
  AND EXISTS (
    SELECT 1 FROM public.services AS service_record
    WHERE service_record.code = service_code
      AND service_record.is_active
      AND service_record.allows_walk_in_orders
  )
);

GRANT INSERT (id, branch_id, guest_session_id, service_code, order_type, expires_at)
ON public.order_submissions TO swiftpress_function_owner;

CREATE OR REPLACE FUNCTION public.create_guest_submission(
  p_session_id uuid,
  p_access_token text,
  p_service_code text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $function$
DECLARE
  v_context jsonb;
  v_submission_id uuid := pg_catalog.gen_random_uuid();
  v_expiry timestamptz;
BEGIN
  v_context := public.validate_guest_access_token(p_session_id, p_access_token);

  IF p_service_code IS NULL OR p_service_code = ''
     OR p_service_code !~ '^[a-z0-9_]+$' THEN
    RAISE EXCEPTION 'SwiftPress Guest service code is invalid' USING ERRCODE = '22023';
  END IF;

  IF p_service_code NOT IN ('bw_print', 'colored_print', 'book_binding', 'photo_print')
     OR NOT EXISTS (
    SELECT 1 FROM public.services AS service_record
    WHERE service_record.code = p_service_code
      AND service_record.is_active
      AND service_record.allows_walk_in_orders
  ) THEN
    RAISE EXCEPTION 'SwiftPress service is unavailable for Guest ordering' USING ERRCODE = '55000';
  END IF;

  SELECT submission_expires_at INTO v_expiry
  FROM public.guest_sessions
  WHERE id = p_session_id AND status = 'open'
  FOR UPDATE;

  IF NOT FOUND OR v_expiry <= pg_catalog.clock_timestamp() THEN
    RAISE EXCEPTION 'SwiftPress Guest session has expired' USING ERRCODE = '28000';
  END IF;

  INSERT INTO public.order_submissions(
    id, branch_id, guest_session_id, service_code, order_type, expires_at
  ) VALUES (
    v_submission_id, (v_context->>'branch_id')::uuid, p_session_id,
    p_service_code, 'walk_in', v_expiry
  );

  RETURN v_submission_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_guest_submission(uuid, text, text)
FROM PUBLIC, anon, authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
ALTER FUNCTION public.create_guest_submission(uuid, text, text) OWNER TO swiftpress_function_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

REVOKE ALL ON FUNCTION public.create_guest_submission(uuid, text, text)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_guest_submission(uuid, text, text) TO service_role;

-- Final contract source reconciled from 20260906130000_create_guest_submission_read.sql

GRANT SELECT ON public.order_submissions TO swiftpress_function_owner;

CREATE OR REPLACE FUNCTION public.get_guest_submission(
  p_session_id uuid,
  p_access_token text,
  p_submission_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = pg_catalog
AS $function$
DECLARE
  v_context jsonb;
  v_result jsonb;
BEGIN
  v_context := public.validate_guest_access_token(p_session_id, p_access_token);

  SELECT pg_catalog.jsonb_build_object(
    'id', submission_record.id,
    'branch_id', submission_record.branch_id,
    'service_code', submission_record.service_code,
    'status', submission_record.status,
    'expires_at', submission_record.expires_at,
    'branch_locked_at', submission_record.branch_locked_at,
    'configuration_locked_at', submission_record.configuration_locked_at
  ) INTO v_result
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id = p_submission_id
    AND submission_record.guest_session_id = p_session_id
    AND submission_record.branch_id = (v_context->>'branch_id')::uuid
    AND submission_record.order_type = 'walk_in';

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'SwiftPress Guest submission is unavailable' USING ERRCODE = 'P0002';
  END IF;

  RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_guest_submission(uuid, text, uuid)
FROM PUBLIC, anon, authenticated;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
ALTER FUNCTION public.get_guest_submission(uuid, text, uuid) OWNER TO swiftpress_function_owner;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;
REVOKE ALL ON FUNCTION public.get_guest_submission(uuid, text, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_submission(uuid, text, uuid) TO service_role;

-- Final contract source reconciled from 20260906131500_tighten_guest_submission_read.sql

-- Remove the table-wide grant introduced by the Guest read surface. Existing
-- column grants survive this table-level revoke.
REVOKE SELECT ON public.order_submissions FROM swiftpress_function_owner;
GRANT SELECT (
  id, branch_id, guest_session_id, service_code, order_type, status,
  expires_at, branch_locked_at, configuration_locked_at
) ON public.order_submissions TO swiftpress_function_owner;

CREATE POLICY order_submissions_protected_owner_select_walk_in
ON public.order_submissions
FOR SELECT
TO swiftpress_function_owner
USING (
  order_type = 'walk_in'::public.order_type
  AND guest_session_id IS NOT NULL
);

-- Final contract source reconciled from 20260906133000_fix_guest_session_crypto_privileges.sql

-- The protected function owner needs only these pgcrypto entry points. It does
-- not receive general privileges on objects in the extensions schema.
GRANT USAGE ON SCHEMA extensions TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION extensions.gen_random_bytes(integer)
TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION extensions.gen_salt(text, integer)
TO swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION extensions.crypt(text, text)
TO swiftpress_function_owner;

-- Reassert the browser-role boundary after all ownership transfers.
REVOKE ALL ON FUNCTION public.create_guest_session(uuid)
FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.validate_guest_access_token(uuid, text)
FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.anchor_guest_session(uuid)
FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.sanitize_guest_session(uuid, public.guest_session_termination_reason)
FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.terminate_expired_guest_sessions()
FROM PUBLIC, anon, authenticated;

-- Final contract source reconciled from 20260906135000_close_guest_owner_default_execute.sql

-- New functions owned by the protected role must fail closed by default.
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;
ALTER DEFAULT PRIVILEGES
REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
RESET ROLE;

REVOKE EXECUTE ON FUNCTION
  public.create_guest_session(uuid),
  public.validate_guest_access_token(uuid, text),
  public.anchor_guest_session(uuid),
  public.sanitize_guest_session(uuid, public.guest_session_termination_reason),
  public.terminate_expired_guest_sessions()
FROM PUBLIC;

GRANT EXECUTE ON FUNCTION
  public.create_guest_session(uuid),
  public.validate_guest_access_token(uuid, text),
  public.anchor_guest_session(uuid),
  public.sanitize_guest_session(uuid, public.guest_session_termination_reason),
  public.terminate_expired_guest_sessions()
TO service_role;

REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906143000_create_guest_upload_boundary.sql

GRANT SELECT (id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,validation_status,validation_message,created_at,deleted_at)
ON public.order_files TO swiftpress_function_owner;

CREATE POLICY order_files_protected_owner_select_walk_in
ON public.order_files FOR SELECT TO swiftpress_function_owner
USING (storage_scope='walk_in_temporary' AND EXISTS(
  SELECT 1 FROM public.order_submissions s
  WHERE s.id=submission_id AND s.order_type='walk_in' AND s.guest_session_id IS NOT NULL));

CREATE POLICY order_files_protected_owner_insert_walk_in
ON public.order_files FOR INSERT TO swiftpress_function_owner
WITH CHECK (storage_scope='walk_in_temporary' AND order_id IS NULL
  AND original_bucket='order-files' AND validation_status='pending'
  AND sha256_hex IS NULL AND preview_bucket IS NULL AND preview_object_path IS NULL
  AND page_count IS NULL AND retention_delete_at IS NULL AND deleted_at IS NULL
  AND original_object_path=pg_catalog.format('walk-in/%s/%s/%s',
    (SELECT s.guest_session_id FROM public.order_submissions s WHERE s.id=submission_id),submission_id,file_sequence));

CREATE POLICY order_submissions_protected_owner_update_walk_in_branch_lock
ON public.order_submissions FOR UPDATE TO swiftpress_function_owner
USING (order_type='walk_in' AND guest_session_id IS NOT NULL AND status='draft'
  AND configuration_locked_at IS NULL)
WITH CHECK (order_type='walk_in' AND guest_session_id IS NOT NULL AND status='draft'
  AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL);

CREATE OR REPLACE FUNCTION public.get_guest_upload_context(
  p_session_id uuid,
  p_access_token text,
  p_submission_id uuid
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path=pg_catalog AS $f$
DECLARE s record; c jsonb; result jsonb; next_seq integer;
BEGIN
  c:=public.validate_guest_access_token($1,$2);
  SELECT submission_record.id,submission_record.branch_id,submission_record.guest_session_id,
    submission_record.service_code,submission_record.order_type,submission_record.status,
    submission_record.expires_at,submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO s FROM public.order_submissions submission_record
  WHERE submission_record.id=$3 AND submission_record.guest_session_id=$1
    AND submission_record.branch_id=(c->>'branch_id')::uuid
    AND submission_record.order_type='walk_in';
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest submission is unavailable' USING ERRCODE='P0002'; END IF;
  SELECT COALESCE(max(f.file_sequence),0)+1 INTO next_seq FROM public.order_files f
    WHERE f.submission_id=s.id AND f.deleted_at IS NULL;
  SELECT pg_catalog.jsonb_build_object('submission_id',s.id,'branch_id',s.branch_id,
    'service_code',s.service_code,'status',s.status,'expires_at',s.expires_at,
    'branch_locked_at',s.branch_locked_at,'configuration_locked_at',s.configuration_locked_at,
    'maximum_files',v.maximum_files,'maximum_file_size_bytes',v.maximum_file_size_bytes,
    'allowed_extensions',v.allowed_extensions,'allowed_mime_types',v.allowed_mime_types,
    'next_file_sequence',CASE WHEN next_seq<=v.maximum_files THEN next_seq ELSE NULL END,
    'next_storage_object_name',CASE WHEN next_seq<=v.maximum_files THEN pg_catalog.format('walk-in/%s/%s/%s',$1,s.id,next_seq) ELSE NULL END,
    'can_upload_more',s.status='draft' AND s.configuration_locked_at IS NULL
      AND s.expires_at>pg_catalog.clock_timestamp() AND next_seq<=v.maximum_files,
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,
      'mime_type',f.mime_type,'extension',f.extension,'size_bytes',f.size_bytes,
      'validation_status',f.validation_status,'validation_message',f.validation_message)
      ORDER BY f.file_sequence) FROM public.order_files f
      WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb))
  INTO result FROM public.public_service_catalog v
  WHERE v.code=s.service_code AND v.allows_walk_in_orders;
  IF result IS NULL THEN RAISE EXCEPTION 'SwiftPress Guest service is unavailable' USING ERRCODE='55000'; END IF;
  RETURN result;
END;$f$;

CREATE OR REPLACE FUNCTION public.register_guest_staged_file(
  p_session_id uuid,
  p_access_token text,
  p_object_name text,
  p_original_file_name text
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE c jsonb; parts text[]; s record; v record; o record; seq integer; ext text;
  file_id uuid:=pg_catalog.gen_random_uuid();
BEGIN
  c:=public.validate_guest_access_token($1,$2); parts:=pg_catalog.string_to_array($3,'/');
  IF pg_catalog.cardinality(parts)<>4 OR parts[1]<>'walk-in' OR parts[2]<>$1::text
    OR parts[3]!~'^[0-9a-f-]{36}$' OR parts[4]!~'^[1-9][0-9]*$' THEN
    RAISE EXCEPTION 'SwiftPress Guest staged object path is invalid' USING ERRCODE='22023'; END IF;
  seq:=parts[4]::integer;
  SELECT submission_record.id,submission_record.branch_id,submission_record.guest_session_id,
    submission_record.service_code,submission_record.order_type,submission_record.status,
    submission_record.expires_at,submission_record.configuration_locked_at
  INTO s FROM public.order_submissions submission_record
  WHERE submission_record.id=parts[3]::uuid AND submission_record.guest_session_id=$1
    AND submission_record.branch_id=(c->>'branch_id')::uuid
    AND submission_record.order_type='walk_in' AND submission_record.status='draft'
    AND submission_record.configuration_locked_at IS NULL
    AND submission_record.expires_at>pg_catalog.clock_timestamp();
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest submission does not accept uploads' USING ERRCODE='55000'; END IF;
  IF $4 IS NULL OR $4='' OR $4<>pg_catalog.btrim($4) OR pg_catalog.strpos($4,'/')>0
    OR pg_catalog.strpos($4,E'\\')>0 OR $4!~'^.+\.[^.]+$' THEN
    RAISE EXCEPTION 'SwiftPress original file name is invalid' USING ERRCODE='22023'; END IF;
  ext:=pg_catalog.lower(pg_catalog.regexp_replace($4,'^.*\.',''));
  SELECT maximum_files,maximum_file_size_bytes,allowed_extensions,allowed_mime_types INTO v
    FROM public.public_service_catalog WHERE code=s.service_code AND allows_walk_in_orders;
  IF NOT FOUND OR seq>v.maximum_files OR NOT ext=ANY(v.allowed_extensions) THEN
    RAISE EXCEPTION 'SwiftPress file does not meet Guest service rules' USING ERRCODE='23514'; END IF;
  SELECT object_record.metadata INTO o FROM storage.objects object_record
    WHERE object_record.bucket_id='order-files' AND object_record.name=$3;
  IF NOT FOUND OR o.metadata IS NULL
    OR NOT (lower(btrim(COALESCE(o.metadata->>'mimetype','')))=ANY(v.allowed_mime_types))
    OR COALESCE(o.metadata->>'size','')!~'^[1-9][0-9]*$'
    OR (o.metadata->>'size')::numeric>v.maximum_file_size_bytes THEN
    RAISE EXCEPTION 'SwiftPress staged object metadata is invalid' USING ERRCODE='22023'; END IF;
  INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,
    original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
  VALUES(file_id,s.id,seq,'walk_in_temporary',$4,lower(btrim(o.metadata->>'mimetype')),
    ext,(o.metadata->>'size')::bigint,'order-files',$3);
  RETURN file_id;
END;$f$;

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
ALTER FUNCTION public.get_guest_upload_context(uuid,text,uuid) OWNER TO swiftpress_function_owner;
ALTER FUNCTION public.register_guest_staged_file(uuid,text,text,text) OWNER TO swiftpress_function_owner;
SET ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.get_guest_upload_context(uuid,text,uuid),public.register_guest_staged_file(uuid,text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_upload_context(uuid,text,uuid),public.register_guest_staged_file(uuid,text,text,text) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

-- Final contract source reconciled from 20260906144000_grant_guest_service_eligibility_read.sql

GRANT SELECT (allows_walk_in_orders)
ON public.services
TO swiftpress_function_owner;

-- Final contract source reconciled from 20260906150000_grant_guest_upload_catalog_read.sql

GRANT SELECT (
  code,
  allows_walk_in_orders,
  maximum_files,
  maximum_file_size_bytes,
  allowed_extensions,
  allowed_mime_types
)
ON public.public_service_catalog
TO swiftpress_function_owner;

-- Final contract source reconciled from 20260906151000_allow_guest_staged_object_verification.sql

CREATE POLICY storage_objects_protected_owner_select_walk_in
ON storage.objects
FOR SELECT
TO swiftpress_function_owner
USING (
  bucket_id = 'order-files'
  AND name LIKE 'walk-in/%'
  AND pg_catalog.cardinality(pg_catalog.string_to_array(name, '/')) = 4
);

-- Final contract source reconciled from 20260906160000_create_guest_validation_adapter.sql

GRANT SELECT (expires_at)
ON TABLE public.order_submissions
TO swiftpress_file_validation_owner;

GRANT SELECT (is_active, allows_walk_in_orders)
ON TABLE public.services
TO swiftpress_file_validation_owner;

CREATE POLICY order_submissions_file_validation_owner_select_walk_in
ON public.order_submissions FOR SELECT TO swiftpress_file_validation_owner
USING (order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NOT NULL
  AND status='draft' AND configuration_locked_at IS NULL AND branch_locked_at IS NOT NULL
  AND expires_at>pg_catalog.clock_timestamp());
CREATE POLICY order_files_file_validation_owner_select_walk_in
ON public.order_files FOR SELECT TO swiftpress_file_validation_owner
USING (storage_scope='walk_in_temporary' AND order_id IS NULL AND deleted_at IS NULL
  AND original_bucket='order-files' AND original_object_path LIKE 'walk-in/%'
  AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id
    AND s.order_type='walk_in' AND s.guest_session_id IS NOT NULL AND s.status='draft'
    AND s.configuration_locked_at IS NULL AND s.branch_locked_at IS NOT NULL
    AND s.expires_at>pg_catalog.clock_timestamp()));
CREATE POLICY order_files_file_validation_owner_update_walk_in
ON public.order_files FOR UPDATE TO swiftpress_file_validation_owner
USING (storage_scope='walk_in_temporary' AND order_id IS NULL AND deleted_at IS NULL
  AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_id AND s.order_type='walk_in'
    AND s.status='draft' AND s.configuration_locked_at IS NULL AND s.expires_at>pg_catalog.clock_timestamp()))
WITH CHECK (storage_scope='walk_in_temporary' AND order_id IS NULL AND deleted_at IS NULL);

GRANT CREATE ON SCHEMA public TO swiftpress_file_validation_owner;
GRANT swiftpress_file_validation_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_file_validation_owner;

CREATE FUNCTION public.get_guest_file_validation_context(p_file_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r jsonb;
BEGIN
 SELECT pg_catalog.jsonb_build_object('file_id',f.id,'submission_id',f.submission_id,
  'service_code',s.service_code,'original_file_name',f.original_file_name,'mime_type',f.mime_type,
  'extension',f.extension,'size_bytes',f.size_bytes,'original_bucket',f.original_bucket,
  'original_object_path',f.original_object_path,'validation_status',f.validation_status,
  'validation_message',f.validation_message,'sha256_hex',f.sha256_hex,'page_count',f.page_count,
  'preview_bucket',f.preview_bucket,'preview_object_path',f.preview_object_path,
  'preview_generated_at',f.preview_generated_at,'maximum_file_size_bytes',v.maximum_file_size_bytes,
  'allowed_extensions',v.allowed_extensions,'allowed_mime_types',v.allowed_mime_types)
 INTO r FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
 JOIN public.services v ON v.code=s.service_code WHERE f.id=p_file_id
  AND f.storage_scope='walk_in_temporary' AND f.order_id IS NULL AND f.deleted_at IS NULL
  AND f.original_bucket='order-files' AND f.original_object_path LIKE 'walk-in/%'
  AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
  AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
  AND s.expires_at>pg_catalog.clock_timestamp() AND v.is_active AND v.allows_walk_in_orders;
 IF r IS NULL THEN RAISE EXCEPTION 'SwiftPress Guest file is not eligible for trusted validation' USING ERRCODE='P0002'; END IF;
 RETURN r;
END;$f$;

CREATE FUNCTION public.complete_guest_file_validation(p_file_id uuid,p_expected_original_object_path text,
 p_validation_status public.file_validation_status,p_sha256_hex text,p_page_count integer,
 p_validation_message text,p_preview_bucket text,p_preview_object_path text,p_preview_generated_at timestamptz)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE f record; has_preview boolean;
BEGIN
 SELECT file_record.id,file_record.extension,file_record.original_bucket,file_record.original_object_path,
  file_record.validation_status,file_record.sha256_hex,file_record.page_count,file_record.validation_message,
  file_record.preview_bucket,file_record.preview_object_path,file_record.preview_generated_at INTO f
 FROM public.order_files file_record JOIN public.order_submissions s ON s.id=file_record.submission_id
 WHERE file_record.id=p_file_id AND file_record.storage_scope='walk_in_temporary'
  AND file_record.order_id IS NULL AND file_record.deleted_at IS NULL AND s.order_type='walk_in'
  AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
  AND s.expires_at>pg_catalog.clock_timestamp() FOR UPDATE OF file_record;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest file is not eligible for validation completion' USING ERRCODE='P0002'; END IF;
 IF f.original_object_path IS DISTINCT FROM p_expected_original_object_path THEN RAISE EXCEPTION 'SwiftPress original object identity changed' USING ERRCODE='55000'; END IF;
 IF p_validation_status NOT IN('valid','invalid') OR p_sha256_hex IS NOT NULL AND p_sha256_hex!~'^[0-9a-f]{64}$'
  OR p_page_count IS NOT NULL AND p_page_count<=0 THEN RAISE EXCEPTION 'SwiftPress validation result is invalid' USING ERRCODE='22023'; END IF;
 has_preview:=p_preview_bucket IS NOT NULL AND p_preview_object_path IS NOT NULL AND p_preview_generated_at IS NOT NULL;
 IF has_preview IS DISTINCT FROM (p_preview_bucket IS NOT NULL OR p_preview_object_path IS NOT NULL OR p_preview_generated_at IS NOT NULL)
  OR (p_validation_status='valid' AND p_validation_message IS NOT NULL)
  OR (p_validation_status='invalid' AND COALESCE(btrim(p_validation_message),'')='')
  OR (p_validation_status='valid' AND f.extension='docx' AND NOT has_preview) THEN
  RAISE EXCEPTION 'SwiftPress validation completion metadata is invalid' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM storage.buckets b WHERE b.id=f.original_bucket AND NOT b.public;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress original bucket is unavailable' USING ERRCODE='55000'; END IF;
 PERFORM 1 FROM storage.objects o WHERE o.bucket_id=f.original_bucket AND o.name=f.original_object_path;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress original object is unavailable' USING ERRCODE='55000'; END IF;
 IF has_preview THEN PERFORM 1 FROM storage.buckets b WHERE b.id=p_preview_bucket AND NOT b.public;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress preview bucket is unavailable' USING ERRCODE='22023'; END IF;
  PERFORM 1 FROM storage.objects o WHERE o.bucket_id=p_preview_bucket AND o.name=p_preview_object_path;
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress preview object is unavailable' USING ERRCODE='22023'; END IF; END IF;
 IF f.validation_status IN('valid','invalid') THEN
  IF f.validation_status=p_validation_status AND f.sha256_hex IS NOT DISTINCT FROM p_sha256_hex
   AND f.page_count IS NOT DISTINCT FROM p_page_count AND f.validation_message IS NOT DISTINCT FROM p_validation_message
   AND f.preview_bucket IS NOT DISTINCT FROM p_preview_bucket AND f.preview_object_path IS NOT DISTINCT FROM p_preview_object_path
   AND f.preview_generated_at IS NOT DISTINCT FROM p_preview_generated_at THEN RETURN f.id; END IF;
  RAISE EXCEPTION 'SwiftPress terminal validation result cannot be rewritten' USING ERRCODE='55000'; END IF;
 UPDATE public.order_files SET sha256_hex=p_sha256_hex,page_count=p_page_count,validation_status=p_validation_status,
  validation_message=p_validation_message,preview_bucket=p_preview_bucket,preview_object_path=p_preview_object_path,
  preview_generated_at=p_preview_generated_at WHERE id=f.id AND validation_status='pending';
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress validation changed concurrently' USING ERRCODE='55000'; END IF;
 RETURN f.id;
END;$f$;

CREATE FUNCTION public.get_guest_canonical_artifact_state(p_file_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r jsonb; BEGIN SELECT pg_catalog.jsonb_build_object('file_id',f.id,'canonical_sha256_hex',f.canonical_sha256_hex)
 INTO r FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id
 AND f.storage_scope='walk_in_temporary' AND f.order_id IS NULL AND f.deleted_at IS NULL AND s.order_type='walk_in'
 AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL AND s.status='draft'
 AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.expires_at>pg_catalog.clock_timestamp();
 IF r IS NULL THEN RAISE EXCEPTION 'SwiftPress Guest canonical state is unavailable' USING ERRCODE='P0002'; END IF; RETURN r; END;$f$;

CREATE FUNCTION public.record_guest_canonical_artifact(p_file_id uuid,p_expected_original_object_path text,p_canonical_sha256_hex text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE f record; b text; p text; BEGIN
 IF p_canonical_sha256_hex IS NULL OR p_canonical_sha256_hex!~'^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'SwiftPress canonical fingerprint is invalid' USING ERRCODE='22023'; END IF;
 SELECT x.id,x.extension,x.mime_type,x.sha256_hex,x.page_count,x.original_bucket,x.original_object_path,
  x.preview_bucket,x.preview_object_path,x.preview_generated_at,x.canonical_sha256_hex INTO f
 FROM public.order_files x JOIN public.order_submissions s ON s.id=x.submission_id WHERE x.id=p_file_id
 AND x.original_object_path=p_expected_original_object_path AND x.storage_scope='walk_in_temporary'
 AND x.order_id IS NULL AND x.deleted_at IS NULL AND x.validation_status='valid' AND x.sha256_hex IS NOT NULL
 AND x.page_count>0 AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
 AND s.status='draft' AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
 AND s.expires_at>pg_catalog.clock_timestamp() FOR UPDATE OF x;
 IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest file is not eligible for canonical completion' USING ERRCODE='P0002'; END IF;
 IF f.extension='pdf' AND f.mime_type='application/pdf' THEN b:=f.original_bucket;p:=f.original_object_path;
  IF p_canonical_sha256_hex<>f.sha256_hex THEN RAISE EXCEPTION 'SwiftPress PDF fingerprint is inconsistent' USING ERRCODE='55000'; END IF;
 ELSIF f.extension='docx' AND f.preview_bucket IS NOT NULL AND f.preview_object_path IS NOT NULL THEN b:=f.preview_bucket;p:=f.preview_object_path;
 ELSE RAISE EXCEPTION 'SwiftPress canonical format is inconsistent' USING ERRCODE='55000'; END IF;
 PERFORM 1 FROM storage.buckets q WHERE q.id=b AND NOT q.public; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress canonical bucket is unavailable' USING ERRCODE='55000'; END IF;
 PERFORM 1 FROM storage.objects o WHERE o.bucket_id=b AND o.name=p; IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress canonical object is unavailable' USING ERRCODE='55000'; END IF;
 IF f.canonical_sha256_hex IS NOT NULL THEN IF f.canonical_sha256_hex<>p_canonical_sha256_hex THEN RAISE EXCEPTION 'SwiftPress canonical artifact cannot be substituted' USING ERRCODE='55000'; END IF; RETURN f.id; END IF;
 UPDATE public.order_files SET canonical_sha256_hex=p_canonical_sha256_hex WHERE id=f.id AND canonical_sha256_hex IS NULL; RETURN f.id;
END;$f$;

REVOKE EXECUTE ON FUNCTION public.get_guest_file_validation_context(uuid),public.complete_guest_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamptz),public.get_guest_canonical_artifact_state(uuid),public.record_guest_canonical_artifact(uuid,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_guest_file_validation_context(uuid),public.complete_guest_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamptz),public.get_guest_canonical_artifact_state(uuid),public.record_guest_canonical_artifact(uuid,text,text) TO service_role;
RESET ROLE;
REVOKE swiftpress_file_validation_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_validation_owner;

-- Final contract source reconciled from 20260906190000_create_guest_canonical_preview.sql

GRANT SELECT (
  id, submission_id, original_file_name, extension, mime_type, sha256_hex,
  canonical_sha256_hex, original_bucket, original_object_path,
  preview_bucket, preview_object_path, page_count, validation_status, deleted_at
)
ON public.order_files TO swiftpress_function_owner;

CREATE POLICY order_files_guest_canonical_preview_owner_select
ON public.order_files FOR SELECT TO swiftpress_function_owner
USING (EXISTS (
  SELECT 1 FROM public.order_submissions s
  WHERE s.id=order_files.submission_id AND s.order_type='walk_in'
    AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL
    AND s.service_code IN('bw_print','colored_print','book_binding')
    AND s.status IN('draft','payment_pending')
    AND s.branch_locked_at IS NOT NULL
    AND s.expires_at>pg_catalog.clock_timestamp()
));

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;

CREATE FUNCTION public.get_guest_canonical_preview_artifact(
  p_session_id uuid,p_access_token text,p_file_id uuid
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog
AS $f$
DECLARE v_result jsonb;
BEGIN
  PERFORM public.validate_guest_access_token(p_session_id,p_access_token);
  IF p_file_id IS NULL THEN RAISE EXCEPTION 'SwiftPress file identifier must not be NULL' USING ERRCODE='22004'; END IF;
  SELECT jsonb_build_object(
    'id',f.id,'submission_id',f.submission_id,'original_file_name',f.original_file_name,
    'extension',f.extension,'mime_type',f.mime_type,'sha256_hex',f.sha256_hex,
    'canonical_sha256_hex',f.canonical_sha256_hex,'original_bucket',f.original_bucket,
    'original_object_path',f.original_object_path,'preview_bucket',f.preview_bucket,
    'preview_object_path',f.preview_object_path,'page_count',f.page_count
  ) INTO v_result
  FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE f.id=p_file_id AND f.deleted_at IS NULL AND f.validation_status='valid'
    AND s.guest_session_id=p_session_id AND s.customer_id IS NULL AND s.order_type='walk_in'
    AND s.service_code IN('bw_print','colored_print','book_binding')
    AND s.status IN('draft','payment_pending') AND s.branch_locked_at IS NOT NULL
    AND s.expires_at>clock_timestamp();
  IF v_result IS NULL THEN RAISE EXCEPTION 'SwiftPress Guest canonical preview is unavailable' USING ERRCODE='P0002'; END IF;
  RETURN v_result;
END $f$;

REVOKE ALL ON FUNCTION public.get_guest_canonical_preview_artifact(uuid,text,uuid)
FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_guest_canonical_preview_artifact(uuid,text,uuid)
TO service_role;

RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;

-- Final contract source reconciled from 20260906191000_complete_guest_canonical_submission_read.sql

GRANT SELECT (
  id, customer_id, guest_session_id, service_code, order_type, status,
  branch_locked_at, expires_at
)
ON public.order_submissions TO swiftpress_function_owner;

-- Final contract source reconciled from 20260915000000_name_guest_upload_rpc_arguments.sql

GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET ROLE swiftpress_function_owner;

-- get_guest_upload_context final definition was consolidated at its first dependency-safe position.

-- register_guest_staged_file final definition was consolidated at its first dependency-safe position.

REVOKE EXECUTE ON FUNCTION
  public.get_guest_upload_context(uuid,text,uuid),
  public.register_guest_staged_file(uuid,text,text,text)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.get_guest_upload_context(uuid,text,uuid),
  public.register_guest_staged_file(uuid,text,text,text)
TO service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres;

GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_function_owner;

REVOKE EXECUTE ON FUNCTION
  public.create_guest_session(uuid),
  public.validate_guest_access_token(uuid,text),
  public.anchor_guest_session(uuid),
  public.sanitize_guest_session(uuid,public.guest_session_termination_reason),
  public.terminate_expired_guest_sessions(),
  public.create_guest_submission(uuid,text,text),
  public.get_guest_submission(uuid,text,uuid),
  public.get_guest_upload_context(uuid,text,uuid),
  public.register_guest_staged_file(uuid,text,text,text),
  public.get_guest_canonical_preview_artifact(uuid,text,uuid)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
  public.create_guest_session(uuid),
  public.validate_guest_access_token(uuid,text),
  public.anchor_guest_session(uuid),
  public.sanitize_guest_session(uuid,public.guest_session_termination_reason),
  public.terminate_expired_guest_sessions(),
  public.create_guest_submission(uuid,text,text),
  public.get_guest_submission(uuid,text,uuid),
  public.get_guest_upload_context(uuid,text,uuid),
  public.register_guest_staged_file(uuid,text,text,text),
  public.get_guest_canonical_preview_artifact(uuid,text,uuid)
TO service_role;

RESET ROLE;

GRANT swiftpress_file_validation_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET ROLE swiftpress_file_validation_owner;

REVOKE EXECUTE ON FUNCTION
  public.get_guest_file_validation_context(uuid),
  public.complete_guest_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamptz),
  public.get_guest_canonical_artifact_state(uuid),
  public.record_guest_canonical_artifact(uuid,text,text)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
  public.get_guest_file_validation_context(uuid),
  public.complete_guest_file_validation(uuid,text,public.file_validation_status,text,integer,text,text,text,timestamptz),
  public.get_guest_canonical_artifact_state(uuid),
  public.record_guest_canonical_artifact(uuid,text,text)
TO service_role;

RESET ROLE;

REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_file_validation_owner;
REVOKE swiftpress_function_owner,swiftpress_file_validation_owner FROM postgres;
NOTIFY pgrst,'reload schema';
COMMIT;
