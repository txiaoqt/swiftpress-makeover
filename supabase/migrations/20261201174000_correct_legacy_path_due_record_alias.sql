-- Production File Cleaner hotfix: disambiguate the initial legacy deadline SQL alias.
-- Exact one-site rename only. No eligibility, payment, writer, retention, queue or deletion-control change.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE cleaner_alias_proc ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p;
CREATE TEMP TABLE cleaner_alias_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE cleaner_alias_schema ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
DO $guard$
BEGIN
 IF current_user<>'postgres'
 OR NOT EXISTS(
  SELECT 1 FROM pg_proc
  WHERE oid='swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure
   AND md5(replace(prosrc,E'\r\n',E'\n'))='f7a6af5105d6d3fdbb49cd85e2473596'
   AND proowner='swiftpress_function_owner'::regrole
   AND prosecdef AND provolatile='s' AND prorettype='timestamptz'::regtype
   AND proconfig=ARRAY['search_path=pg_catalog']
 )
 OR NOT EXISTS(
  SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls
   AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication
 )
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')
  AND has_function_privilege(oid,'swiftpress_abandoned_draft_discovery.legacy_path_due(text)','EXECUTE'))
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')
  AND has_schema_privilege(oid,'swiftpress_abandoned_draft_discovery','USAGE'))
 THEN
  RAISE EXCEPTION 'File Cleaner legacy deadline predecessor requires Architecture review' USING ERRCODE='55000';
 END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
DO $rewrite$
DECLARE definition text; body text; corrected text;
 old text:=$old$SELECT 1 FROM public.order_submissions s WHERE s.id::text=split_part(p_path,'/',3) AND s.created_at+interval '24 hours'>statement_timestamp()$old$;
 new text:=$new$SELECT 1 FROM public.order_submissions guard_submission WHERE guard_submission.id::text=split_part(p_path,'/',3) AND guard_submission.created_at+interval '24 hours'>statement_timestamp()$new$;
BEGIN
 SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,body FROM pg_proc
  WHERE oid='swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure;
 IF (length(body)-length(replace(body,old,'')))/length(old)<>1 THEN
  RAISE EXCEPTION 'File Cleaner legacy deadline anchor mismatch' USING ERRCODE='55000';
 END IF;
 corrected:=replace(body,old,new);
 EXECUTE replace(definition,body,corrected);
END $rewrite$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$
BEGIN
 IF EXISTS((SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p EXCEPT SELECT * FROM cleaner_alias_proc)
  UNION ALL (SELECT * FROM cleaner_alias_proc EXCEPT SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p))
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM cleaner_alias_members)
  UNION ALL (SELECT * FROM cleaner_alias_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS((SELECT oid,nspacl FROM pg_namespace EXCEPT SELECT * FROM cleaner_alias_schema)
  UNION ALL (SELECT * FROM cleaner_alias_schema EXCEPT SELECT oid,nspacl FROM pg_namespace))
 OR NOT EXISTS(
  SELECT 1 FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure
   AND position('guard_submission.id::text=split_part(p_path' IN prosrc)>0
   AND position('public.order_submissions s WHERE s.id::text=split_part(p_path' IN prosrc)=0
 )
 THEN
  RAISE EXCEPTION 'File Cleaner legacy deadline changed protected metadata' USING ERRCODE='55000';
 END IF;
END $post$;
COMMIT;
