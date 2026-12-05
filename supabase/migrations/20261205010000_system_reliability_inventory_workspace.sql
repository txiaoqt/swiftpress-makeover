-- Additive, app-first read contract. Existing protected routines and grants stay intact.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
CREATE TEMP TABLE inventory_workspace_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE inventory_workspace_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE inventory_workspace_originals ON COMMIT DROP AS SELECT oid,pg_get_functiondef(oid) definition,proacl FROM pg_proc
 WHERE oid IN ('public.get_super_admin_inventory(uuid)'::regprocedure,'public.get_super_admin_inventory_transactions(uuid,integer)'::regprocedure,'public.get_super_admin_inventory_reconciliation(uuid)'::regprocedure);
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_super_admin_inventory_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'Inventory workspace installer authority requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_super_admin_inventory_owner;
GRANT swiftpress_super_admin_inventory_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
CREATE FUNCTION public.get_super_admin_inventory_workspace(p_branch_id uuid DEFAULT NULL, p_page integer DEFAULT 1)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path=pg_catalog
AS $f$
 SELECT pg_catalog.jsonb_build_object(
   'inventory', public.get_super_admin_inventory(p_branch_id),
   'transactions', public.get_super_admin_inventory_transactions(p_branch_id,p_page),
   'reconciliation', public.get_super_admin_inventory_reconciliation(p_branch_id)
 )
$f$;
REVOKE ALL ON FUNCTION public.get_super_admin_inventory_workspace(uuid,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_super_admin_inventory_workspace(uuid,integer) TO authenticated;
COMMENT ON FUNCTION public.get_super_admin_inventory_workspace(uuid,integer) IS
 'One statement snapshot over existing protected Super Admin projections; no additional table authority.';
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_super_admin_inventory_owner;
REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM inventory_workspace_members) UNION ALL (SELECT * FROM inventory_workspace_members EXCEPT SELECT * FROM pg_auth_members))
 OR (SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace) IS DISTINCT FROM (SELECT nspacl FROM inventory_workspace_schema)
 OR EXISTS(SELECT 1 FROM inventory_workspace_originals old JOIN pg_proc p USING(oid) WHERE old.definition IS DISTINCT FROM pg_get_functiondef(p.oid) OR old.proacl IS DISTINCT FROM p.proacl)
 THEN RAISE EXCEPTION 'Inventory workspace changed protected authority' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
