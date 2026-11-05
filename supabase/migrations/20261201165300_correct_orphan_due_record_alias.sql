-- SP-STAB-01: only disambiguate the injected absolute-deadline predicate.
-- Disposable local review only. No cleanup eligibility/control/data changes.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE stab01_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p;
CREATE TEMP TABLE stab01_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE stab01_schemas ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
DO $guard$
BEGIN
 IF current_user<>'postgres' OR NOT EXISTS(SELECT 1 FROM pg_proc
  WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure
   AND md5(replace(prosrc,E'\r\n',E'\n'))='b8b43f53990d26d7d16b956cb943b331'
   AND proowner='swiftpress_function_owner'::regrole AND prosecdef AND provolatile='s'
   AND prorettype='timestamptz'::regtype AND proconfig=ARRAY['search_path=pg_catalog'])
  OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls
   AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')
   AND has_function_privilege(oid,'swiftpress_abandoned_drafts.orphan_due(uuid)','EXECUTE'))
  OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
   AND member='postgres'::regrole AND grantor='postgres'::regrole)
  OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role')
   AND has_schema_privilege(oid,'swiftpress_abandoned_drafts','USAGE')) THEN
  RAISE EXCEPTION 'SP-STAB-01 orphan predecessor requires review' USING ERRCODE='55000';
 END IF;
END $guard$;
-- The private schema is already owned by this role; no schema CREATE grant.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
DO $replace$
DECLARE definition text; body text; corrected text;
BEGIN
 SELECT pg_get_functiondef(oid),prosrc INTO STRICT definition,body FROM pg_proc
  WHERE oid='swiftpress_abandoned_drafts.orphan_due(uuid)'::regprocedure;
 corrected:=replace(body,
  $old$SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id WHERE w.attempt_id=p_attempt_id AND s.created_at+interval '24 hours'>statement_timestamp()$old$,
  $new$SELECT 1 FROM swiftpress_abandoned_drafts.writes guard_write JOIN public.order_submissions guard_submission ON guard_submission.id=guard_write.submission_id WHERE guard_write.attempt_id=p_attempt_id AND guard_submission.created_at+interval '24 hours'>statement_timestamp()$new$);
 IF corrected=body THEN RAISE EXCEPTION 'SP-STAB-01 predicate anchor missing' USING ERRCODE='55000'; END IF;
 EXECUTE replace(definition,body,corrected);
END $replace$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$
BEGIN
 IF EXISTS((SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p EXCEPT SELECT * FROM stab01_functions)
  UNION ALL (SELECT * FROM stab01_functions EXCEPT SELECT oid,to_jsonb(p)-'prosrc' FROM pg_proc p))
  OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM stab01_members)
   UNION ALL (SELECT * FROM stab01_members EXCEPT SELECT * FROM pg_auth_members))
  OR EXISTS((SELECT oid,nspacl FROM pg_namespace EXCEPT SELECT * FROM stab01_schemas)
   UNION ALL (SELECT * FROM stab01_schemas EXCEPT SELECT oid,nspacl FROM pg_namespace)) THEN
  RAISE EXCEPTION 'SP-STAB-01 function/authority metadata changed' USING ERRCODE='55000';
 END IF;
END $post$;
COMMIT;
