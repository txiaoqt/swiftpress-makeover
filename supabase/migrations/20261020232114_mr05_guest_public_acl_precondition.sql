-- UNVERSIONED: exact production ACL precondition for MR05-GUEST-V1.
-- After pinned production definitions; BEFORE unchanged mr05_guest_order_broadcast.sql.
-- No release version allocated. Application first; authorized database successor second.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
SET LOCAL search_path=pg_catalog,pg_temp;

-- Body fingerprints are LF-normalized prosrc extracted from production d8d63530.
-- The last two rows guard legitimate service-only wrappers; their ACLs are not changed.
CREATE TEMP TABLE guest_acl_contract (
 signature text PRIMARY KEY, expected_owner name, body_md5 text,
 result_type text, volatility "char", settings text[], target boolean, photo boolean
) ON COMMIT DROP;
INSERT INTO guest_acl_contract VALUES
 ('public.enrich_canonical_artifact_snapshot()','swiftpress_registered_order_owner','088940f69e01f011d15a0d5142b9a70c','trigger','v',ARRAY['search_path=pg_catalog'],true,false),
 ('public.prevent_locked_canonical_artifact_mutation()','swiftpress_registered_order_owner','a269ecb5878c26f3337d39658974fe22','trigger','v',ARRAY['search_path=pg_catalog'],true,false),
 ('public.clear_file_analysis_worker_ownership()','swiftpress_file_analysis_owner','cbab4c18dac217eb872eeea4ea0cbd00','trigger','v',ARRAY['search_path=pg_catalog'],true,false),
 ('public.guard_file_analysis_completion_against_cancellation()','swiftpress_file_analysis_owner','318fc9448063465bf57ab7efcda41b8a','trigger','v',ARRAY['search_path=pg_catalog'],true,false),
 ('public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid)','swiftpress_customer_configuration_owner','b57cf04cc148720875dea2855793f9f8','jsonb','s',ARRAY['search_path=pg_catalog'],true,true),
 ('public.set_photo_print_configuration_engine(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text)','swiftpress_customer_configuration_owner','70a4a3bc5e4d0765ea98e6db980d89eb','jsonb','v',ARRAY['search_path=pg_catalog','statement_timeout=60s'],true,true),
 ('public.get_guest_photo_print_configuration(uuid,text,uuid)','swiftpress_function_owner','8fbf4c6d7389b368b1a7e0c1cb2fe73a','jsonb','s',ARRAY['search_path=pg_catalog'],false,false),
 ('public.set_guest_photo_print_configuration(uuid,text,uuid,text,text,public.photo_material,integer,jsonb,text)','swiftpress_function_owner','e265c37dc0bdb1ef8266fab86b40503d','jsonb','v',ARRAY['search_path=pg_catalog','statement_timeout=60s'],false,false);

DO $preflight$
BEGIN
 IF current_user<>'postgres' OR session_user<>'postgres'
  OR EXISTS(SELECT FROM guest_acl_contract c LEFT JOIN pg_proc p ON p.oid=to_regprocedure(c.signature)
   WHERE p.oid IS NULL OR pg_get_userbyid(p.proowner)<>c.expected_owner
    OR NOT p.prosecdef OR p.prokind<>'f'
    OR p.prolang<>(SELECT oid FROM pg_language WHERE lanname='plpgsql')
    OR p.proconfig IS DISTINCT FROM c.settings
    OR p.provolatile<>c.volatility OR p.prorettype<>to_regtype(c.result_type)
    OR md5(replace(p.prosrc,E'\r\n',E'\n'))<>c.body_md5)
 THEN RAISE EXCEPTION 'Guest ACL source/owner/metadata precondition failed' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT FROM pg_roles WHERE rolname IN (
    'swiftpress_registered_order_owner','swiftpress_file_analysis_owner',
    'swiftpress_customer_configuration_owner','swiftpress_function_owner')
   AND (rolsuper OR rolcanlogin OR rolinherit OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls))
  OR EXISTS(SELECT FROM pg_auth_members m WHERE
    (m.roleid IN (SELECT expected_owner::regrole FROM guest_acl_contract)
      AND (m.member<>'postgres'::regrole OR m.inherit_option OR m.set_option
        OR (m.grantor='supabase_admin'::regrole AND NOT m.admin_option)
        OR m.grantor NOT IN ('postgres'::regrole,'supabase_admin'::regrole)))
    OR m.member IN (SELECT expected_owner::regrole FROM guest_acl_contract))
 THEN RAISE EXCEPTION 'Unexpected protected owner membership/attributes' USING ERRCODE='55000'; END IF;
 -- Accept only original defaults or this exact corrected ACL (safe reapplication).
 -- Do not silently remove unknown explicit principals or grant options.
 IF EXISTS(SELECT FROM guest_acl_contract c JOIN pg_proc p ON p.oid=to_regprocedure(c.signature)
   CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
   WHERE a.grantor<>p.proowner OR a.privilege_type<>'EXECUTE' OR a.is_grantable
    OR NOT (a.grantee=p.proowner
      OR (c.target AND a.grantee=0)
      OR (c.photo AND a.grantee='swiftpress_function_owner'::regrole)
      OR (NOT c.target AND a.grantee='service_role'::regrole)))
  OR EXISTS(SELECT FROM guest_acl_contract c WHERE NOT c.target
    AND NOT has_function_privilege('service_role',to_regprocedure(c.signature),'EXECUTE'))
 THEN RAISE EXCEPTION 'Unexpected Guest ACL privilege baseline' USING ERRCODE='55000'; END IF;
END $preflight$;

-- No schema CREATE or table authority is required. Preserve every membership row,
-- including prior inactive postgres-granted rows and ADMIN-only other-grantor rows.
CREATE TEMP TABLE guest_acl_members_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE guest_acl_schema_before ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
CREATE TEMP TABLE guest_acl_proc_before ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE guest_acl_trigger_before ON COMMIT DROP AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
DO $enter_owners$
DECLARE r record; b record;
BEGIN
 FOR r IN SELECT DISTINCT expected_owner FROM guest_acl_contract WHERE target LOOP
  SELECT * INTO b FROM pg_temp.guest_acl_members_before
   WHERE roleid=r.expected_owner::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole;
  EXECUTE format('GRANT %I TO postgres WITH ADMIN %s, INHERIT %s, SET TRUE GRANTED BY postgres',
   r.expected_owner,CASE WHEN b.admin_option THEN 'TRUE' ELSE 'FALSE' END,
   CASE WHEN b.inherit_option THEN 'TRUE' ELSE 'FALSE' END);
 END LOOP;
END $enter_owners$;

-- Preserve the legitimate token-validating wrappers BEFORE removing PUBLIC.
SET LOCAL ROLE swiftpress_customer_configuration_owner;
GRANT EXECUTE ON FUNCTION public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid),
 public.set_photo_print_configuration_engine(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text)
 TO swiftpress_function_owner;
DO $wrapper_grant$
BEGIN
 IF (SELECT count(*) FROM pg_proc p
   CROSS JOIN LATERAL aclexplode(p.proacl) a
   WHERE p.oid IN ('public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid)'::regprocedure,
     'public.set_photo_print_configuration_engine(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text)'::regprocedure)
    AND a.grantor='swiftpress_customer_configuration_owner'::regrole
    AND a.grantee='swiftpress_function_owner'::regrole AND a.privilege_type='EXECUTE' AND NOT a.is_grantable)<>2
 THEN RAISE EXCEPTION 'Explicit Photo wrapper execution not established' USING ERRCODE='55000'; END IF;
END $wrapper_grant$;
REVOKE EXECUTE ON FUNCTION public.get_photo_print_configuration_engine(uuid,uuid,uuid,uuid),
 public.set_photo_print_configuration_engine(uuid,uuid,uuid,uuid,text,text,public.photo_material,integer,jsonb,text) FROM PUBLIC;
RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
REVOKE EXECUTE ON FUNCTION public.enrich_canonical_artifact_snapshot(),public.prevent_locked_canonical_artifact_mutation() FROM PUBLIC;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
REVOKE EXECUTE ON FUNCTION public.clear_file_analysis_worker_ownership(),public.guard_file_analysis_completion_against_cancellation() FROM PUBLIC;
RESET ROLE;

DO $restore_owners$
DECLARE r record; b record;
BEGIN
 FOR r IN SELECT DISTINCT expected_owner FROM guest_acl_contract WHERE target LOOP
  SELECT * INTO b FROM pg_temp.guest_acl_members_before
   WHERE roleid=r.expected_owner::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole;
  IF NOT FOUND THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.expected_owner);
  ELSE EXECUTE format('GRANT %I TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',
    r.expected_owner,CASE WHEN b.admin_option THEN 'TRUE' ELSE 'FALSE' END,
    CASE WHEN b.inherit_option THEN 'TRUE' ELSE 'FALSE' END,
    CASE WHEN b.set_option THEN 'TRUE' ELSE 'FALSE' END); END IF;
 END LOOP;
END $restore_owners$;

DO $verify$
BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM guest_acl_members_before)
    UNION ALL(SELECT * FROM guest_acl_members_before EXCEPT SELECT * FROM pg_auth_members))
  OR EXISTS((SELECT oid,nspacl FROM pg_namespace EXCEPT SELECT * FROM guest_acl_schema_before)
    UNION ALL(SELECT * FROM guest_acl_schema_before EXCEPT SELECT oid,nspacl FROM pg_namespace))
  OR EXISTS((SELECT oid,to_jsonb(t) FROM pg_trigger t EXCEPT SELECT * FROM guest_acl_trigger_before)
    UNION ALL(SELECT * FROM guest_acl_trigger_before EXCEPT SELECT oid,to_jsonb(t) FROM pg_trigger t))
  OR EXISTS(SELECT FROM guest_acl_proc_before b FULL JOIN pg_proc p USING(oid)
    WHERE b.oid IS NULL OR p.oid IS NULL OR
      CASE WHEN p.oid IN (SELECT to_regprocedure(signature) FROM guest_acl_contract WHERE target)
       THEN b.metadata-'proacl' IS DISTINCT FROM to_jsonb(p)-'proacl'
       ELSE b.metadata IS DISTINCT FROM to_jsonb(p) END)
 THEN RAISE EXCEPTION 'Guest ACL metadata/membership/schema/trigger preservation failed' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT FROM guest_acl_contract c JOIN pg_proc p ON p.oid=to_regprocedure(c.signature)
    CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
    WHERE c.target AND (a.grantee=0 OR a.grantor<>p.proowner OR a.is_grantable
      OR a.privilege_type<>'EXECUTE' OR NOT(a.grantee=p.proowner
        OR (c.photo AND a.grantee='swiftpress_function_owner'::regrole))))
  OR EXISTS(SELECT FROM guest_acl_contract c CROSS JOIN unnest(ARRAY['anon','authenticated','service_role']) r
    WHERE c.target AND has_function_privilege(r,to_regprocedure(c.signature),'EXECUTE'))
  OR EXISTS(SELECT FROM guest_acl_contract c WHERE c.photo
    AND NOT has_function_privilege('swiftpress_function_owner',to_regprocedure(c.signature),'EXECUTE'))
 THEN RAISE EXCEPTION 'Guest ACL effective isolation verification failed' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
