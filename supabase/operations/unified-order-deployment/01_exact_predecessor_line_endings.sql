-- Deployment prerequisite, NOT a historical migration or a ledger repair.
-- Run only with separately authorized hosted maintenance and verified recovery.
-- Changes only four exact, known CRLF predecessor representations before183000.
-- Record this file's SHA256 and actual execution separately; do not add fake history.
BEGIN;
SET LOCAL search_path=pg_catalog;
CREATE TEMP TABLE deployment_line_ending_spec (
 signature text PRIMARY KEY, raw_md5 text, lf_md5 text, expected_owner text,
 expected_acl text, security_definer boolean, volatility "char"
) ON COMMIT DROP;
INSERT INTO deployment_line_ending_spec VALUES
  ('public.current_profile_id()','1f0cbfa48087f87070daddf1a1be2130','aa54084b8fb15ba8dc0521caf13b3fa4','swiftpress_function_owner','{swiftpress_function_owner=X/swiftpress_function_owner,authenticated=X/swiftpress_function_owner,swiftpress_customer_configuration_owner=X/swiftpress_function_owner,swiftpress_registered_order_owner=X/swiftpress_function_owner,swiftpress_file_analysis_owner=X/swiftpress_function_owner,swiftpress_secure_file_authorization_owner=X/swiftpress_function_owner,swiftpress_super_admin_branch_owner=X/swiftpress_function_owner,swiftpress_super_admin_staff_owner=X/swiftpress_function_owner,swiftpress_super_admin_configuration_owner=X/swiftpress_function_owner,swiftpress_super_admin_inventory_owner=X/swiftpress_function_owner,swiftpress_super_admin_reporting_owner=X/swiftpress_function_owner,swiftpress_inventory_finishing_owner=X/swiftpress_function_owner,swiftpress_notification_owner=X/swiftpress_function_owner,swiftpress_transfer_owner=X/swiftpress_function_owner,swiftpress_mr05_broadcast_owner=X/swiftpress_function_owner,swiftpress_release_receipt_owner=X/swiftpress_function_owner}',true,'s'),
  ('public.guard_customer_removal_pending_active_file()','3d52c96d0ff8c99ece86f174207433db','b453a79f55d9668d8ca57026cf62bd2e','swiftpress_file_removal_owner','{swiftpress_file_removal_owner=X/swiftpress_file_removal_owner}',true,'v'),
  ('public.guard_customer_removal_pending_continuation()','9396b5d93aded4728b1d84d3fcabc39c','552c182a2ae9d5dbe3fd026876aa8f90','swiftpress_file_removal_owner','{swiftpress_file_removal_owner=X/swiftpress_file_removal_owner}',true,'v'),
  ('public.validate_service_file_limit()','991d700afce926307ffb23566bba9f36','67492ad3a5f7f1c09971068a76434ac8','swiftpress_function_owner','{swiftpress_function_owner=X/swiftpress_function_owner}',false,'v');
CREATE TEMP TABLE deployment_line_ending_functions ON COMMIT DROP AS
 SELECT p.oid,to_jsonb(p)-'prosrc' AS metadata
 FROM pg_proc p JOIN deployment_line_ending_spec s ON p.oid=to_regprocedure(s.signature);
CREATE TEMP TABLE deployment_line_ending_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE deployment_line_ending_schemas ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace WHERE nspname='public';
CREATE TEMP TABLE deployment_line_ending_policies ON COMMIT DROP AS SELECT * FROM pg_policy;
CREATE TEMP TABLE deployment_line_ending_relations ON COMMIT DROP AS SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relpersistence<>'t';
CREATE TEMP TABLE deployment_line_ending_attributes ON COMMIT DROP AS SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attacl IS NOT NULL;
CREATE TEMP TABLE deployment_line_ending_triggers ON COMMIT DROP AS SELECT * FROM pg_trigger;
DO $guard$
DECLARE r record; p pg_proc%ROWTYPE; definition text;
BEGIN
 IF current_user<>'postgres' THEN
  RAISE EXCEPTION 'Deployment prerequisite requires authorized postgres installer' USING ERRCODE='PT409';
 END IF;
 IF (SELECT count(*) FROM deployment_line_ending_functions)<>4 THEN
  RAISE EXCEPTION 'Deployment prerequisite missing predecessor' USING ERRCODE='PT409';
 END IF;
 FOR r IN SELECT * FROM deployment_line_ending_spec LOOP
  SELECT * INTO STRICT p FROM pg_proc WHERE oid=to_regprocedure(r.signature);
  definition:=pg_get_functiondef(p.oid);
  IF md5(definition) NOT IN(r.raw_md5,r.lf_md5)
   OR md5(replace(definition,E'\r\n',E'\n'))<>r.lf_md5
   OR pg_get_userbyid(p.proowner)<>r.expected_owner
   OR p.proacl::text IS DISTINCT FROM r.expected_acl
   OR p.proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']
   OR p.prosecdef IS DISTINCT FROM r.security_definer OR p.provolatile<>r.volatility
   OR p.proparallel<>'u' OR p.proisstrict OR p.proleakproof OR p.procost<>100
   OR p.prorows<>0 OR p.proretset OR p.prosupport<>0
   OR EXISTS(SELECT 1 FROM pg_roles WHERE oid=p.proowner AND (rolcanlogin OR rolsuper OR rolbypassrls))
   OR has_schema_privilege(r.expected_owner,'public','CREATE')
   OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=p.proowner AND member='postgres'::regrole AND grantor='postgres'::regrole)
  THEN RAISE EXCEPTION 'Exact deployment predecessor/security differs: %',r.signature USING ERRCODE='PT409';
  END IF;
 END LOOP;
END $guard$;
-- Same transaction-scoped installer pattern used by the unchanged approved migrations.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT swiftpress_file_removal_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_file_removal_owner;
DO $normalize$
DECLARE r record; definition text;
BEGIN
 FOR r IN SELECT * FROM deployment_line_ending_spec ORDER BY signature LOOP
  definition:=pg_get_functiondef(to_regprocedure(r.signature));
  IF md5(definition)<>r.lf_md5 THEN
   EXECUTE format('SET LOCAL ROLE %I',r.expected_owner);
   EXECUTE replace(definition,E'\r\n',E'\n');
   RESET ROLE;
  END IF;
 END LOOP;
END $normalize$;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_file_removal_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
REVOKE swiftpress_file_removal_owner FROM postgres GRANTED BY postgres;
DO $verify$
BEGIN
 IF EXISTS(SELECT 1 FROM deployment_line_ending_spec s WHERE md5(pg_get_functiondef(to_regprocedure(s.signature)))<>s.lf_md5)
 OR EXISTS(SELECT 1 FROM deployment_line_ending_functions b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc')
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM deployment_line_ending_members) UNION ALL (SELECT * FROM deployment_line_ending_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS((SELECT oid,nspacl FROM pg_namespace WHERE nspname='public' EXCEPT SELECT * FROM deployment_line_ending_schemas) UNION ALL (SELECT * FROM deployment_line_ending_schemas EXCEPT SELECT oid,nspacl FROM pg_namespace WHERE nspname='public'))
 OR EXISTS((SELECT * FROM pg_policy EXCEPT SELECT * FROM deployment_line_ending_policies) UNION ALL (SELECT * FROM deployment_line_ending_policies EXCEPT SELECT * FROM pg_policy))
 OR EXISTS((SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relpersistence<>'t' EXCEPT SELECT * FROM deployment_line_ending_relations WHERE oid IN(SELECT oid FROM pg_class WHERE relpersistence<>'t')) UNION ALL (SELECT * FROM deployment_line_ending_relations WHERE oid IN(SELECT oid FROM pg_class WHERE relpersistence<>'t') EXCEPT SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relpersistence<>'t'))
 OR EXISTS((SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attacl IS NOT NULL EXCEPT SELECT * FROM deployment_line_ending_attributes) UNION ALL (SELECT * FROM deployment_line_ending_attributes EXCEPT SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attacl IS NOT NULL))
 OR EXISTS((SELECT * FROM pg_trigger EXCEPT SELECT * FROM deployment_line_ending_triggers) UNION ALL (SELECT * FROM deployment_line_ending_triggers EXCEPT SELECT * FROM pg_trigger))
 THEN RAISE EXCEPTION 'Deployment prerequisite changed security metadata or missed exact representation' USING ERRCODE='PT409';
 END IF;
END $verify$;
COMMIT;
