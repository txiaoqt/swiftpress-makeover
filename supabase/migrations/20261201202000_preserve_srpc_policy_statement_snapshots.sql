-- Preserve calling-statement snapshots for the new SRPC invoker predicates.
-- Additive correction; neither preceding local migration is rewritten.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE srpc_snapshot_functions ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE srpc_snapshot_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE srpc_snapshot_policies ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_00984568e0f2(public.file_analyses)'::regprocedure
 AND proowner='swiftpress_function_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='0b0cb82d1a0b0e3c16b303dbeea89efe')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_00984568e0f2' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_42ff2ef93969(public.file_analyses)'::regprocedure
 AND proowner='swiftpress_function_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='34debe931d0001c3b354a4185de00714')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_42ff2ef93969' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_cda4701011db(public.order_files)'::regprocedure
 AND proowner='swiftpress_function_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='b0a2c1eddc5d41835925ef4b6481f997')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_cda4701011db' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_e51dcf0edc40(public.order_files)'::regprocedure
 AND proowner='swiftpress_function_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='c153479682d0fe4d5f77e8927a91cbf6')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_e51dcf0edc40' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_3cf9766cbafa(public.file_analyses)'::regprocedure
 AND proowner='swiftpress_file_analysis_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='4946e534a3eaf27a0d5d407b58ee9db4')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_3cf9766cbafa' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_0d5ad68c6440(public.file_analyses)'::regprocedure
 AND proowner='swiftpress_file_analysis_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='58b0dd4b19e9e463ab4e3c5b0452188c')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_0d5ad68c6440' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_df5e5a9290ed(public.file_analyses)'::regprocedure
 AND proowner='swiftpress_file_analysis_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='8dfac0e118c87b12a2c66200670bac9a')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_df5e5a9290ed' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_219b0edf4d2b(public.order_files)'::regprocedure
 AND proowner='swiftpress_file_analysis_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='de43bc264a20740a168eef47fabd6c96')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_219b0edf4d2b' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_e042f619a4ec(public.order_files)'::regprocedure
 AND proowner='swiftpress_file_analysis_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='82feaa463f7cc8005a1277d15329a55f')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_e042f619a4ec' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.swiftpress_srpc_rls_2e262931482d(public.order_files)'::regprocedure
 AND proowner='swiftpress_file_analysis_owner'::regrole AND NOT prosecdef AND provolatile='v'
 AND proconfig=ARRAY['search_path=pg_catalog'] AND md5(pg_get_functiondef(oid))='ad5a4d3cb3acff1f36a0ad46a5c567d8')
 THEN RAISE EXCEPTION 'Unexpected SRPC snapshot baseline: swiftpress_srpc_rls_2e262931482d' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option))
 THEN RAISE EXCEPTION 'Unexpected SRPC owner membership' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
ALTER FUNCTION public.swiftpress_srpc_rls_00984568e0f2(public.file_analyses) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_42ff2ef93969(public.file_analyses) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_cda4701011db(public.order_files) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_e51dcf0edc40(public.order_files) STABLE;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_file_analysis_owner'::regrole AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option))
 THEN RAISE EXCEPTION 'Unexpected SRPC owner membership' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_file_analysis_owner;
ALTER FUNCTION public.swiftpress_srpc_rls_3cf9766cbafa(public.file_analyses) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_0d5ad68c6440(public.file_analyses) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_df5e5a9290ed(public.file_analyses) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_219b0edf4d2b(public.order_files) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_e042f619a4ec(public.order_files) STABLE;
ALTER FUNCTION public.swiftpress_srpc_rls_2e262931482d(public.order_files) STABLE;
RESET ROLE;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS(SELECT 1 FROM srpc_snapshot_functions b FULL JOIN (SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace) p USING(oid)
 WHERE (CASE WHEN b.metadata->>'proname' LIKE 'swiftpress_srpc_rls_%' THEN b.metadata-'provolatile' ELSE b.metadata END)
 IS DISTINCT FROM (CASE WHEN b.metadata->>'proname' LIKE 'swiftpress_srpc_rls_%' THEN p.metadata-'provolatile' ELSE p.metadata END))
 OR EXISTS(SELECT 1 FROM srpc_snapshot_policies b FULL JOIN pg_policy p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p))
 OR EXISTS((SELECT * FROM srpc_snapshot_members EXCEPT SELECT * FROM pg_auth_members) UNION ALL (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM srpc_snapshot_members))
 OR (SELECT count(*) FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname LIKE 'swiftpress_srpc_rls_%' AND provolatile='s')<>10
 THEN RAISE EXCEPTION 'SRPC snapshot correction changed protected metadata' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
