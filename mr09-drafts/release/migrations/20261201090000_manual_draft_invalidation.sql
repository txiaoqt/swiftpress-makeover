-- PROVISIONAL / UNAPPLIED. After MR09 080000 and the committed MR-05 contract.
-- Reuses the accepted branch invalidation channel; no new topic or worker.
BEGIN;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_sync_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members;
CREATE TEMP TABLE mr09_sync_schemas ON COMMIT DROP AS
 SELECT oid,nspacl FROM pg_catalog.pg_namespace WHERE nspname IN ('public','swiftpress_manual');
CREATE TEMP TABLE mr09_sync_usage ON COMMIT DROP AS
 SELECT NOT has_schema_privilege('postgres','swiftpress_manual','USAGE') AS needed;
GRANT SELECT ON mr09_sync_usage TO swiftpress_function_owner;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR to_regprocedure('public.get_completed_manual_file_eligibility(uuid,uuid)') IS NULL
  OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('public.swiftpress_mr05_emit(text,text,text)')
   AND proowner='swiftpress_mr05_broadcast_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
   AND md5(replace(prosrc,E'\r\n',E'\n'))='995b467da0f824749df7bfd1dec2207e')
  OR EXISTS(SELECT 1 FROM mr09_sync_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_mr05_broadcast_owner'::regrole)
   AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'Manual invalidation predecessor or authority differs' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner,swiftpress_mr05_broadcast_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr05_emit(text,text,text) TO swiftpress_function_owner;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION swiftpress_manual.invalidate_draft() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s uuid;b uuid;
BEGIN
 IF TG_OP='UPDATE' THEN
  CASE TG_TABLE_NAME
  WHEN 'order_submissions' THEN
   IF ROW(OLD.status,OLD.configuration_locked_at) IS NOT DISTINCT FROM ROW(NEW.status,NEW.configuration_locked_at) THEN RETURN NEW; END IF;
  WHEN 'order_files' THEN
   IF ROW(OLD.validation_status,OLD.validation_message,OLD.deleted_at,OLD.order_id) IS NOT DISTINCT FROM
    ROW(NEW.validation_status,NEW.validation_message,NEW.deleted_at,NEW.order_id) THEN RETURN NEW; END IF;
  WHEN 'file_analyses' THEN
   IF ROW(OLD.status,OLD.total_pages) IS NOT DISTINCT FROM ROW(NEW.status,NEW.total_pages) THEN RETURN NEW; END IF;
  ELSE RETURN NEW;
  END CASE;
 END IF;
 IF TG_TABLE_NAME='order_submissions' THEN s:=NEW.id;
 ELSIF TG_TABLE_NAME='order_files' THEN s:=NEW.submission_id;
 ELSE SELECT submission_id INTO s FROM public.order_files WHERE id=NEW.file_id; END IF;
 SELECT branch_id INTO b FROM public.order_submissions WHERE id=s AND origin='staff_initiated'
  AND order_type='walk_in' AND customer_id IS NULL AND guest_session_id IS NULL;
 IF b IS NOT NULL THEN
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||b,'orders',gen_random_uuid()::text);
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION swiftpress_manual.invalidate_draft() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_manual.invalidate_draft() TO postgres;
RESET ROLE;
-- PostgreSQL checks trigger-function EXECUTE at installation. This grant is temporary.
SET LOCAL ROLE swiftpress_function_owner;
DO $usage$ BEGIN IF (SELECT needed FROM pg_temp.mr09_sync_usage) THEN
 GRANT USAGE ON SCHEMA swiftpress_manual TO postgres;
END IF; END $usage$;
RESET ROLE;
CREATE TRIGGER mr09_submission_invalidation AFTER INSERT OR UPDATE OF status,configuration_locked_at ON public.order_submissions
 FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.invalidate_draft();
CREATE TRIGGER mr09_file_invalidation AFTER INSERT OR UPDATE OF validation_status,validation_message,deleted_at,order_id ON public.order_files
 FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.invalidate_draft();
CREATE TRIGGER mr09_analysis_invalidation AFTER INSERT OR UPDATE OF status,total_pages ON public.file_analyses
 FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.invalidate_draft();
SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION swiftpress_manual.invalidate_draft() FROM postgres;
DO $usage$ BEGIN IF (SELECT needed FROM pg_temp.mr09_sync_usage) THEN
 REVOKE USAGE ON SCHEMA swiftpress_manual FROM postgres;
END IF; END $usage$;
RESET ROLE;
REVOKE swiftpress_function_owner,swiftpress_mr05_broadcast_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM mr09_sync_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members)
 UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members EXCEPT SELECT * FROM mr09_sync_members))
  OR EXISTS(SELECT 1 FROM mr09_sync_schemas s JOIN pg_catalog.pg_namespace n USING(oid) WHERE s.nspacl IS DISTINCT FROM n.nspacl)
  OR has_function_privilege('authenticated','swiftpress_manual.invalidate_draft()','EXECUTE')
  OR has_function_privilege('service_role','swiftpress_manual.invalidate_draft()','EXECUTE')
 THEN RAISE EXCEPTION 'Manual invalidation temporary authority not restored' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
