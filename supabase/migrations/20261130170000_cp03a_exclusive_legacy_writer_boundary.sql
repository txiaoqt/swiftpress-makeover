BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- LOCAL ONLY: F1/F2 authorization correction. No activation or provider-write
-- closure is asserted. Outstanding signed capabilities remain a separate risk.
-- CLI-created skeleton was ordered after the existing 20261130160000 package.
CREATE TEMP TABLE cp03a_boundary_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
CREATE TEMP TABLE cp03a_boundary_functions ON COMMIT DROP AS
 SELECT p.oid,to_jsonb(p)-'prosrc' AS metadata,replace(p.prosrc,chr(13),'') AS body
 FROM pg_catalog.pg_proc p WHERE p.oid IN (
 'public.can_stage_registered_customer_storage_object(text)'::regprocedure,
 'public.register_guest_staged_file(uuid,text,text,text)'::regprocedure);
CREATE TEMP TABLE cp03a_boundary_policies ON COMMIT DROP AS
 SELECT to_jsonb(p) AS metadata FROM pg_catalog.pg_policy p
 WHERE polrelid IN ('storage.objects'::regclass,'public.order_files'::regclass);
DO $guard$ BEGIN
 IF current_user<>'postgres'
  OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_boundary_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
    AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls
    AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
  OR (SELECT count(*) FROM cp03a_boundary_functions)<>2
  OR EXISTS(SELECT 1 FROM pg_catalog.pg_proc WHERE oid IN (SELECT oid FROM cp03a_boundary_functions)
    AND (proowner<>'swiftpress_function_owner'::regrole OR NOT prosecdef
      OR NOT ('search_path=pg_catalog'=ANY(coalesce(proconfig,ARRAY[]::text[])))))
  OR md5((SELECT body FROM cp03a_boundary_functions WHERE oid='public.can_stage_registered_customer_storage_object(text)'::regprocedure))<>'d7be5fe22f9a06a6cf59abcba02df65d'
  OR md5((SELECT body FROM cp03a_boundary_functions WHERE oid='public.register_guest_staged_file(uuid,text,text,text)'::regprocedure))<>'a6271955ded7024cfa4732966cedb069'
  OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton
    AND NOT lifecycle_enabled AND NOT eligibility_enabled AND NOT deletion_enabled
    AND NOT schedule_enabled AND NOT writer_boundary_enabled AND NOT identity_mapping_ready AND NOT writer_model_accepted)
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Writer boundary correction baseline/authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
-- Capture definitions before SET ROLE; the restricted owner cannot read the
-- operator's temporary tables. Existing function metadata/grants remain exact.
DO $replace$ DECLARE staging text; guest text; BEGIN
 staging:=replace(pg_catalog.pg_get_functiondef('public.can_stage_registered_customer_storage_object(text)'::regprocedure),chr(13),'');
 guest:=replace(pg_catalog.pg_get_functiondef('public.register_guest_staged_file(uuid,text,text,text)'::regprocedure),chr(13),'');
 staging:=replace(staging,'BEGIN'||chr(10)||'  v_customer_id :=',
   'BEGIN'||chr(10)||
   '  -- Database gate fences stale browsers independently of application flags.'||chr(10)||
   '  IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND NOT writer_boundary_enabled) THEN'||chr(10)||
   '    RETURN false;'||chr(10)||'  END IF;'||chr(10)||'  v_customer_id :=');
 guest:=replace(guest,'parts:=pg_catalog.string_to_array($3,''/'');',
   'parts:=pg_catalog.string_to_array($3,''/'');'||chr(10)||
   '  -- Credential validation above is preserved; older service facades cannot adopt legacy files.'||chr(10)||
   '  IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND NOT writer_boundary_enabled) THEN'||chr(10)||
   '    RAISE EXCEPTION USING ERRCODE=''55000'',MESSAGE=''Managed upload registration required'';'||chr(10)||'  END IF;');
 IF position('Database gate fences stale browsers' IN staging)=0 OR position('older service facades' IN guest)=0 THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Writer boundary correction anchor missing'; END IF;
 EXECUTE 'SET LOCAL ROLE swiftpress_function_owner';
 EXECUTE staging;
 EXECUTE guest;
 EXECUTE 'RESET ROLE';
END $replace$;
SET LOCAL ROLE swiftpress_function_owner;
-- Policy-only gate reader: exposes no rows/credentials and fails closed when
-- the singleton is absent. Browsers never receive private-schema privileges.
CREATE FUNCTION public.cp03a_legacy_storage_writes_allowed() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator
  WHERE singleton AND NOT writer_boundary_enabled)
$f$;
REVOKE ALL ON FUNCTION public.cp03a_legacy_storage_writes_allowed() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.cp03a_legacy_storage_writes_allowed() TO anon,authenticated;
RESET ROLE;
-- Restrictive AND fences apply even if another permissive browser policy
-- admits a legacy prefix (including the historical QA test-prefix policy).
-- Backend service operations retain existing authority; this is NOT a token
-- revocation or provider-finality mechanism. No Storage CRUD grant is added.
CREATE POLICY cp03a_no_browser_legacy_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO anon,authenticated
 WITH CHECK(bucket_id<>'order-files' OR name!~'^(registered|walk-in)/[^/]+/[^/]+/[1-9][0-9]*$'
  OR public.cp03a_legacy_storage_writes_allowed());
CREATE POLICY cp03a_no_browser_legacy_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon,authenticated
 USING(bucket_id<>'order-files' OR name!~'^(registered|walk-in)/[^/]+/[^/]+/[1-9][0-9]*$'
  OR public.cp03a_legacy_storage_writes_allowed())
 WITH CHECK(bucket_id<>'order-files' OR name!~'^(registered|walk-in)/[^/]+/[^/]+/[1-9][0-9]*$'
  OR public.cp03a_legacy_storage_writes_allowed());
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_boundary_members)
   UNION ALL (SELECT * FROM cp03a_boundary_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
  OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN cp03a_boundary_functions b ON b.oid=p.oid WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata)
  OR EXISTS((SELECT metadata FROM cp03a_boundary_policies EXCEPT SELECT to_jsonb(p) FROM pg_catalog.pg_policy p
    WHERE polrelid IN ('storage.objects'::regclass,'public.order_files'::regclass)
      AND polname NOT IN ('cp03a_no_browser_legacy_insert','cp03a_no_browser_legacy_update')) UNION ALL
    (SELECT to_jsonb(p) FROM pg_catalog.pg_policy p WHERE polrelid IN ('storage.objects'::regclass,'public.order_files'::regclass)
      AND polname NOT IN ('cp03a_no_browser_legacy_insert','cp03a_no_browser_legacy_update')
      EXCEPT SELECT metadata FROM cp03a_boundary_policies))
  OR (SELECT count(*) FROM pg_catalog.pg_policy WHERE polrelid='storage.objects'::regclass
    AND polname IN ('cp03a_no_browser_legacy_insert','cp03a_no_browser_legacy_update')
    AND NOT polpermissive AND polroles=ARRAY['anon'::regrole::oid,'authenticated'::regrole::oid])<>2
  OR (SELECT proowner<>'swiftpress_function_owner'::regrole OR NOT prosecdef
    OR proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[]
    FROM pg_catalog.pg_proc WHERE oid='public.cp03a_legacy_storage_writes_allowed()'::regprocedure)
  OR pg_catalog.has_function_privilege('service_role','public.cp03a_legacy_storage_writes_allowed()','EXECUTE')
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled
    OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted)
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Writer boundary correction postcondition failed'; END IF;
END $post$;
COMMIT;
