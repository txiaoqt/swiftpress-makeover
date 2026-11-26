-- SRPC: bound the measured status-read policy scans without changing predicates.
-- CLI-generated skeleton was ordered after the canonical 20261201194500 baseline.
-- Same SECURITY INVOKER / VOLATILE predicate boundary as 20261012140000.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE srpc_policies_before ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE srpc_functions_before ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE srpc_members_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE srpc_tables_before ON COMMIT DROP AS SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r';
CREATE TEMP TABLE srpc_schema_before ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
DO $guard$ BEGIN
 IF (SELECT count(*) FROM srpc_tables_before)<>43
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option))
 THEN RAISE EXCEPTION 'SRPC requires the canonical authority baseline' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='cp03a_owner_analysis_visibility' AND polroles=ARRAY['swiftpress_function_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='6a8e0dcce1b593405c245c76fd10763c')
 OR to_regprocedure('public.swiftpress_srpc_rls_00984568e0f2(public.file_analyses)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: cp03a_owner_analysis_visibility' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_protected_owner_select_registered_setup' AND polroles=ARRAY['swiftpress_function_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='aa06063c423ff690a3425454f174045f')
 OR to_regprocedure('public.swiftpress_srpc_rls_42ff2ef93969(public.file_analyses)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: file_analyses_protected_owner_select_registered_setup' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='cp03a_owner_file_visibility' AND polroles=ARRAY['swiftpress_function_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='c623a3d19915058b80d66c2b419c05d7')
 OR to_regprocedure('public.swiftpress_srpc_rls_cda4701011db(public.order_files)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: cp03a_owner_file_visibility' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_protected_owner_select_registered_setup' AND polroles=ARRAY['swiftpress_function_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='4a27c9ffa52fd47d3a3c269c1f5be91d')
 OR to_regprocedure('public.swiftpress_srpc_rls_e51dcf0edc40(public.order_files)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: order_files_protected_owner_select_registered_setup' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
-- Exact original cp03a_owner_analysis_visibility; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_00984568e0f2(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (public.swiftpress_is_service_role_request() OR (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.customer_id = public.current_profile_id()))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_00984568e0f2(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_protected_owner_select_registered_setup; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_42ff2ef93969(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text])) AND (EXISTS ( SELECT 1
   FROM public.order_files file_record
  WHERE (file_record.id = file_analyses.file_id)))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_42ff2ef93969(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original cp03a_owner_file_visibility; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_cda4701011db(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (public.swiftpress_is_service_role_request() OR (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.customer_id = public.current_profile_id()))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_cda4701011db(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_protected_owner_select_registered_setup; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_e51dcf0edc40(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((public.current_user_role() = 'customer'::public.user_role) AND (storage_scope = 'registered'::public.storage_scope) AND (order_id IS NULL) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.status = 'draft'::public.submission_status) AND (submission_record.configuration_locked_at IS NULL))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_e51dcf0edc40(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
ALTER POLICY cp03a_owner_analysis_visibility ON public.file_analyses USING (public.swiftpress_srpc_rls_00984568e0f2(file_analyses));
ALTER POLICY file_analyses_protected_owner_select_registered_setup ON public.file_analyses USING (public.swiftpress_srpc_rls_42ff2ef93969(file_analyses));
ALTER POLICY cp03a_owner_file_visibility ON public.order_files USING (public.swiftpress_srpc_rls_cda4701011db(order_files));
ALTER POLICY order_files_protected_owner_select_registered_setup ON public.order_files USING (public.swiftpress_srpc_rls_e51dcf0edc40(order_files));
DO $verify$ BEGIN
 IF EXISTS(SELECT 1 FROM srpc_functions_before b FULL JOIN (SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace) p USING(oid) WHERE b.oid IS NOT NULL AND b.metadata IS DISTINCT FROM p.metadata)
 OR EXISTS(SELECT 1 FROM srpc_tables_before b FULL JOIN pg_class c USING(oid) WHERE b.oid IS NOT NULL AND ROW(b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity) IS DISTINCT FROM ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity))
 OR EXISTS(SELECT 1 FROM srpc_policies_before b FULL JOIN pg_policy p USING(oid) WHERE b.oid IS NULL OR p.oid IS NULL OR (b.metadata-'polqual') IS DISTINCT FROM (to_jsonb(p)-'polqual'))
 OR EXISTS((SELECT * FROM srpc_members_before EXCEPT SELECT * FROM pg_auth_members) UNION ALL (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM srpc_members_before))
 OR EXISTS(SELECT 1 FROM srpc_schema_before b JOIN pg_namespace n ON n.oid='public'::regnamespace WHERE b.nspacl IS DISTINCT FROM n.nspacl)
 THEN RAISE EXCEPTION 'SRPC changed protected authority metadata' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
