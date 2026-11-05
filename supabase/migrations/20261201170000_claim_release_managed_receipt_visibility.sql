BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';

-- SP-CR-01: isolated, non-returning receipt validation for the release trigger.
-- No existing Storage policy or shared-owner Storage privilege is expanded.
DO $pre$ BEGIN
 IF current_user <> 'postgres'
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_release_receipt_owner')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
  AND member='postgres'::regrole AND grantor='postgres'::regrole)
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.assert_storage_receipt(uuid)'::regprocedure
  AND proowner='swiftpress_function_owner'::regrole AND prosecdef)
 OR (SELECT md5(pg_get_functiondef('swiftpress_abandoned_drafts.assert_storage_receipt(uuid)'::regprocedure)))
    <> 'e8b08a72ed1c834adf4e404fd2300c67'
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='storage.objects'::regclass AND relrowsecurity)
 THEN RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='SP-CR-01 predecessor requires review'; END IF;
END $pre$;

CREATE ROLE swiftpress_release_receipt_owner NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS
 NOCREATEDB NOCREATEROLE NOREPLICATION;
GRANT USAGE ON SCHEMA storage,public TO swiftpress_release_receipt_owner;
GRANT SELECT(id,bucket_id,name,version) ON storage.objects TO swiftpress_release_receipt_owner;
GRANT SELECT(id,submission_id,order_id,file_sequence,original_bucket,original_object_path,
 preview_bucket,preview_object_path,deleted_at) ON public.order_files TO swiftpress_release_receipt_owner;
GRANT SELECT(id,submission_id,branch_id,status,completed_at) ON public.orders TO swiftpress_release_receipt_owner;
GRANT SELECT(order_id,branch_id,action_type,performed_by,occurred_at) ON public.release_records TO swiftpress_release_receipt_owner;

-- Only one private boolean function will run as this role. These reads do not
-- grant membership, API execution, mutation, or metadata-returning authority.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_profile_id(),public.current_user_role(),
 public.current_branch_id(),public.is_branch_admin_for(uuid) TO swiftpress_release_receipt_owner;
GRANT USAGE,CREATE ON SCHEMA swiftpress_abandoned_drafts TO swiftpress_release_receipt_owner;
GRANT SELECT(attempt_id,managed,writer,writer_phase,registration_blocked_at,submission_id,
 logical_file_id,logical_file_sequence,bucket,object_path,storage_object_id,storage_version)
 ON swiftpress_abandoned_drafts.writes TO swiftpress_release_receipt_owner;
CREATE POLICY sp_cr01_receipt_write ON swiftpress_abandoned_drafts.writes
 FOR SELECT TO swiftpress_release_receipt_owner USING (managed);
RESET ROLE;
CREATE POLICY sp_cr01_receipt_file ON public.order_files FOR SELECT TO swiftpress_release_receipt_owner USING (true);
CREATE POLICY sp_cr01_receipt_order ON public.orders FOR SELECT TO swiftpress_release_receipt_owner USING (true);
CREATE POLICY sp_cr01_receipt_release ON public.release_records FOR SELECT TO swiftpress_release_receipt_owner USING (true);
CREATE POLICY sp_cr01_receipt_identity ON storage.objects FOR SELECT TO swiftpress_release_receipt_owner
 USING (bucket_id='order-files' AND EXISTS (
  SELECT 1 FROM swiftpress_abandoned_drafts.writes w
  WHERE w.bucket=objects.bucket_id AND w.object_path=objects.name AND w.managed
   AND w.writer_phase='storage_accepted' AND w.registration_blocked_at IS NULL
   AND w.storage_object_id=objects.id AND w.storage_version=objects.version::text));

GRANT swiftpress_release_receipt_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_release_receipt_owner;
CREATE FUNCTION swiftpress_abandoned_drafts.release_receipt_matches(p_attempt_id uuid)
 RETURNS boolean LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET lock_timeout='2s' AS $f$
 SELECT pg_trigger_depth()>0 AND EXISTS (
  SELECT 1 FROM swiftpress_abandoned_drafts.writes w
  JOIN public.order_files f ON f.id=w.logical_file_id AND f.submission_id=w.submission_id
  JOIN public.orders o ON o.id=f.order_id AND o.submission_id=f.submission_id
  JOIN public.release_records r ON r.order_id=o.id AND r.branch_id=o.branch_id
  JOIN storage.objects s ON s.bucket_id=w.bucket AND s.name=w.object_path
  WHERE w.attempt_id=p_attempt_id AND w.managed AND w.writer_phase='storage_accepted'
   AND w.registration_blocked_at IS NULL AND f.deleted_at IS NULL
   AND w.storage_object_id=s.id AND w.storage_version=s.version::text
   AND w.bucket='order-files' AND w.storage_version IS NOT NULL AND btrim(w.storage_version)<>''
   AND ((w.writer IN ('registered_direct','guest_signed') AND w.logical_file_sequence=f.file_sequence
     AND w.bucket=f.original_bucket AND w.object_path=f.original_object_path)
    OR (w.writer='validator' AND w.bucket=f.preview_bucket AND w.object_path=f.preview_object_path))
   AND public.is_branch_admin_for(o.branch_id)
   AND o.status='completed' AND r.action_type='order_released'
   AND r.performed_by=public.current_profile_id() AND r.occurred_at=o.completed_at
   AND r.occurred_at>=transaction_timestamp()
 );
$f$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_drafts.release_receipt_matches(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_abandoned_drafts.release_receipt_matches(uuid) TO swiftpress_function_owner;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
REVOKE CREATE ON SCHEMA swiftpress_abandoned_drafts FROM swiftpress_release_receipt_owner;
RESET ROLE;
REVOKE swiftpress_release_receipt_owner FROM postgres GRANTED BY postgres;

SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.assert_storage_receipt(p_attempt_id uuid) RETURNS void
 LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w record; o record;
BEGIN
 IF current_setting('transaction_isolation')<>'read committed' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Current receipt adoption requires READ COMMITTED'; END IF;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND OR w.writer_phase IS DISTINCT FROM 'storage_accepted' OR w.storage_object_id IS NULL
  OR w.storage_version IS NULL OR btrim(w.storage_version)='' OR w.registration_blocked_at IS NOT NULL THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exact managed Storage receipt unavailable'; END IF;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[w.object_path]);
 SELECT bucket_id,name,id,version INTO o FROM storage.objects WHERE bucket_id=w.bucket AND name=w.object_path;
 IF NOT FOUND THEN
  IF swiftpress_abandoned_drafts.release_receipt_matches(p_attempt_id) THEN RETURN; END IF;
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed Storage receipt identity or version changed';
 END IF;
 IF NOT swiftpress_abandoned_drafts.storage_receipt_matches(
  w.bucket,w.object_path,w.storage_object_id,w.storage_version,o.bucket_id,o.name,o.id,o.version::text) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed Storage receipt identity or version changed'; END IF;
END $f$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_release_receipt_owner'::regrole
  AND (member<>'postgres'::regrole OR inherit_option OR set_option))
 OR has_schema_privilege('swiftpress_release_receipt_owner','swiftpress_abandoned_drafts','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='SP-CR-01 owner isolation failed'; END IF;
END $post$;
COMMIT;
