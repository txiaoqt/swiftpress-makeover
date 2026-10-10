BEGIN;
-- The shared lock keeps multi-page B&W calculations on one pricing state.
-- This changes no V9 classification, charge component or historical snapshot.
CREATE TEMP TABLE mr02_bw_pricing_metadata ON COMMIT DROP AS
SELECT oid,proowner,proacl,prosecdef,provolatile,proconfig,proargtypes,prorettype
FROM pg_catalog.pg_proc WHERE oid='public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure;
DO $guard$ BEGIN
 IF pg_catalog.has_schema_privilege('swiftpress_bw_cost_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_bw_cost_owner'::regrole AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)) THEN RAISE EXCEPTION 'MR-02 B&W temporary owner authority differs from baseline' USING ERRCODE='55000'; END IF;
 IF (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc WHERE oid='public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure) IS DISTINCT FROM 'swiftpress_bw_cost_owner' THEN RAISE EXCEPTION 'Unexpected B&W cost owner' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_bw_cost_owner;
GRANT swiftpress_bw_cost_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_bw_cost_owner;
DO $patch$
DECLARE definition text; target text;
BEGIN
 definition:=pg_catalog.pg_get_functiondef('public.calculate_bw_print_cost_engine(uuid,uuid,uuid,uuid)'::regprocedure);
 target:=pg_catalog.regexp_replace(definition,E'\nBEGIN\r?\n',E'\nBEGIN\n  PERFORM pg_catalog.pg_advisory_xact_lock_shared(pg_catalog.hashtextextended(''swiftpress:super-admin:global-configuration'',0));\n');
 IF target=definition OR definition LIKE '%pg_advisory_xact_lock_shared%swiftpress:super-admin:global-configuration%' THEN RAISE EXCEPTION 'Unexpected B&W pricing read-lock baseline' USING ERRCODE='55000'; END IF;
 EXECUTE target;
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_bw_cost_owner;
REVOKE swiftpress_bw_cost_owner FROM postgres GRANTED BY postgres;
DO $metadata$ BEGIN
 IF EXISTS(SELECT 1 FROM mr02_bw_pricing_metadata b JOIN pg_catalog.pg_proc p ON p.oid=b.oid WHERE ROW(p.proowner,p.proacl,p.prosecdef,p.provolatile,p.proconfig,p.proargtypes,p.prorettype) IS DISTINCT FROM ROW(b.proowner,b.proacl,b.prosecdef,b.provolatile,b.proconfig,b.proargtypes,b.prorettype)) THEN RAISE EXCEPTION 'MR-02 changed protected B&W metadata' USING ERRCODE='55000'; END IF;
END $metadata$;
COMMIT;
