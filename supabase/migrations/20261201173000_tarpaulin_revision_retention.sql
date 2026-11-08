BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE tarpaulin_retention_controls ON COMMIT DROP AS
 SELECT to_jsonb(c) AS value FROM swiftpress_file_retention.control c;
-- Snapshot the exact public schema ACL so the migration cannot persist elevated authority.
CREATE TEMP TABLE tarpaulin_public_acl_before ON COMMIT DROP AS
 SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $preflight$ BEGIN
 IF current_user<>'postgres'
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR to_regprocedure('public.prepare_automatic_file_cleanup()') IS NULL
 OR to_regprocedure('public.coordinate_file_retention(integer)') IS NULL
 THEN RAISE EXCEPTION 'Tarpaulin cleanup predecessor requires review' USING ERRCODE='55000'; END IF;
END $preflight$;
GRANT SELECT(tarpaulin_layout_revision_approved_at,tarpaulin_layout_revision_version)
 ON public.order_files TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
-- The owner needs transient CREATE privilege to replace the existing public
-- coordinator. REVOKE and verify ACL restoration before COMMIT.
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION swiftpress_file_retention.tarpaulin_revision_safe_after(
 p_status text,p_completed_at timestamptz,p_approved_at timestamptz,
 p_version integer,p_now timestamptz) RETURNS boolean
 LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $f$
 SELECT coalesce(p_status='completed'
   AND p_completed_at IS NOT NULL AND isfinite(p_completed_at)
   AND p_approved_at IS NOT NULL AND p_approved_at<=p_completed_at
   AND p_version>0
   AND p_now>=p_completed_at+interval '3 hours',false)
$f$;
REVOKE ALL ON FUNCTION swiftpress_file_retention.tarpaulin_revision_safe_after(text,timestamptz,timestamptz,integer,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;
DO $patch_classifier$
DECLARE d text; denial text; writer_else text;
BEGIN
 d:=replace(pg_get_functiondef('swiftpress_file_retention.classify(text)'::regprocedure),chr(13),'');
 denial:=$old$  ELSIF revision_order IS NOT NULL AND s.service_code='tarpaulin_printing'
   AND o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design'='true' THEN reason:='revision_writer_finality_unavailable';$old$;
 writer_else:=$old$  ELSE
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;$old$;
 IF (length(d)-length(replace(d,denial,'')))/length(denial)<>1 OR
  (length(d)-length(replace(d,writer_else,'')))/length(writer_else)<>1
 THEN RAISE EXCEPTION 'Revision classifier predecessor mismatch' USING ERRCODE='55000'; END IF;
 d:=replace(d,denial,'');
 d:=replace(d,writer_else,$new$  ELSIF revision_order IS NOT NULL THEN
   IF s.service_code IS DISTINCT FROM 'tarpaulin_printing'
    OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
    OR NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.order_id=o.id
      AND f.submission_id=sid AND f.deleted_at IS NULL
      AND swiftpress_file_retention.tarpaulin_revision_safe_after(
        o.status::text,o.completed_at,f.tarpaulin_layout_revision_approved_at,
        f.tarpaulin_layout_revision_version,statement_timestamp()))
   THEN reason:='revision_upload_window_or_approval_unproven'; END IF;
  ELSE
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;$new$);
 EXECUTE d;
END $patch_classifier$;
DO $patch_rescan$
DECLARE d text; old_review text;
BEGIN
 d:=replace(pg_get_functiondef('public.coordinate_file_retention(integer)'::regprocedure),chr(13),'');
 old_review:=$old$WHERE objects.claim_id IS NULL AND objects.state IN ('scheduled','ready')
      AND objects.submission_id=excluded.submission_id;$old$;
 IF (length(d)-length(replace(d,old_review,'')))/length(old_review)<>1
 THEN RAISE EXCEPTION 'Revision rescan predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,old_review,$new$WHERE objects.claim_id IS NULL
      AND (objects.state IN ('scheduled','ready')
        OR (objects.state='review'
          AND objects.reason IN ('revision_writer_finality_unavailable','revision_upload_window_or_approval_unproven')
          AND objects.object_id=excluded.object_id
          AND objects.storage_version=excluded.storage_version
          AND objects.bytes=excluded.bytes))
      AND objects.submission_id=excluded.submission_id;$new$);
END $patch_rescan$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $postflight$ BEGIN
 IF (SELECT value FROM tarpaulin_retention_controls) IS DISTINCT FROM
  (SELECT to_jsonb(c) FROM swiftpress_file_retention.control c)
 THEN RAISE EXCEPTION 'Tarpaulin patch changed cleanup controls' USING ERRCODE='55000'; END IF;
 IF has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR (SELECT nspacl FROM pg_namespace WHERE nspname='public')
    IS DISTINCT FROM (SELECT nspacl FROM tarpaulin_public_acl_before)
 THEN RAISE EXCEPTION 'Tarpaulin patch failed to restore public schema authority'
  USING ERRCODE='55000'; END IF;
END $postflight$;
COMMIT;
