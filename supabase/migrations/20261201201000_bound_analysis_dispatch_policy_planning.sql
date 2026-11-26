-- SRPC: bound the measured dispatch policy scans without changing predicates.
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
 OR has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_file_analysis_owner'::regrole AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option))
 THEN RAISE EXCEPTION 'SRPC requires the canonical authority baseline' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_file_analysis_owner_select' AND polroles=ARRAY['swiftpress_file_analysis_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='5ff8e0346ddcb28d3ded5f0f3f555e3a')
 OR to_regprocedure('public.swiftpress_srpc_rls_3cf9766cbafa(public.file_analyses)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: file_analyses_file_analysis_owner_select' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_file_analysis_owner_select_colored_walkin_release' AND polroles=ARRAY['swiftpress_file_analysis_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='3e5ac4d3704d845e64f5ed10114e12c6')
 OR to_regprocedure('public.swiftpress_srpc_rls_0d5ad68c6440(public.file_analyses)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: file_analyses_file_analysis_owner_select_colored_walkin_release' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_file_analysis_owner_select_walk_in' AND polroles=ARRAY['swiftpress_file_analysis_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='b0edd5f5adfa3c65cbecb094a714ae3e')
 OR to_regprocedure('public.swiftpress_srpc_rls_df5e5a9290ed(public.file_analyses)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: file_analyses_file_analysis_owner_select_walk_in' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_file_analysis_owner_select' AND polroles=ARRAY['swiftpress_file_analysis_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='f9e2d54ed1ac846f8c9b58e1c19290b4')
 OR to_regprocedure('public.swiftpress_srpc_rls_219b0edf4d2b(public.order_files)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: order_files_file_analysis_owner_select' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_file_analysis_owner_select_colored_walkin_release' AND polroles=ARRAY['swiftpress_file_analysis_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='7b7285071ba2281a153a58969485ede7')
 OR to_regprocedure('public.swiftpress_srpc_rls_e042f619a4ec(public.order_files)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: order_files_file_analysis_owner_select_colored_walkin_release' USING ERRCODE='55000'; END IF;
END $guard$;
DO $guard$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_file_analysis_owner_select_walk_in' AND polroles=ARRAY['swiftpress_file_analysis_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='40a6ac5c87469c1f95caab49151450ab')
 OR to_regprocedure('public.swiftpress_srpc_rls_2e262931482d(public.order_files)') IS NOT NULL
 THEN RAISE EXCEPTION 'Unexpected SRPC policy baseline: order_files_file_analysis_owner_select_walk_in' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_file_analysis_owner;
GRANT swiftpress_file_analysis_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_file_analysis_owner;
-- Exact original file_analyses_file_analysis_owner_select; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_3cf9766cbafa(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text])) AND (EXISTS ( SELECT 1
   FROM public.order_files file_record
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'registered'::public.storage_scope))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_3cf9766cbafa(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_file_analysis_owner_select_colored_walkin_release; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_0d5ad68c6440(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'colored_print'::text) AND (status = 'completed'::public.analysis_status) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'walk_in_temporary'::public.storage_scope) AND (file_record.order_id IS NOT NULL) AND (file_record.deleted_at IS NULL) AND (file_record.validation_status = 'valid'::public.file_validation_status) AND (submission_record.service_code = 'colored_print'::text) AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND ((submission_record.status = 'converted'::public.submission_status) OR ((submission_record.status = 'payment_pending'::public.submission_status) AND public.swiftpress_colored_walkin_release_analysis_eligible(submission_record.id, submission_record.branch_id, submission_record.guest_session_id, file_record.order_id))) AND (submission_record.configuration_locked_at IS NOT NULL))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_0d5ad68c6440(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_file_analysis_owner_select_walk_in; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_df5e5a9290ed(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text])) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'walk_in_temporary'::public.storage_scope) AND (file_record.order_id IS NULL) AND (file_record.deleted_at IS NULL) AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND (((submission_record.status = 'draft'::public.submission_status) AND (submission_record.configuration_locked_at IS NULL) AND (submission_record.expires_at > clock_timestamp())) OR ((submission_record.status = 'expired'::public.submission_status) AND ((file_analyses.status = 'processing'::public.analysis_status) OR ((file_analyses.status = 'failed'::public.analysis_status) AND (file_analyses.error_code = 'canceled'::text) AND (file_analyses.completed_at IS NOT NULL) AND (file_analyses.worker_id IS NULL) AND (file_analyses.lease_expires_at IS NULL))))))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_df5e5a9290ed(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_file_analysis_owner_select; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_219b0edf4d2b(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'registered'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.customer_id IS NOT NULL) AND (submission_record.guest_session_id IS NULL))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_219b0edf4d2b(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_file_analysis_owner_select_colored_walkin_release; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_e042f619a4ec(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'walk_in_temporary'::public.storage_scope) AND (order_id IS NOT NULL) AND (deleted_at IS NULL) AND (validation_status = 'valid'::public.file_validation_status) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = 'colored_print'::text) AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND ((submission_record.status = 'converted'::public.submission_status) OR ((submission_record.status = 'payment_pending'::public.submission_status) AND public.swiftpress_colored_walkin_release_analysis_eligible(submission_record.id, submission_record.branch_id, submission_record.guest_session_id, order_files.order_id))) AND (submission_record.configuration_locked_at IS NOT NULL))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_e042f619a4ec(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_file_analysis_owner_select_walk_in; nested reads retain caller RLS.
CREATE FUNCTION public.swiftpress_srpc_rls_2e262931482d(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'walk_in_temporary'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND ((s.expires_at > clock_timestamp()) OR ((s.status = 'expired'::public.submission_status) AND (s.service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text]))) OR ((s.service_code = 'colored_print'::text) AND (s.status = 'converted'::public.submission_status) AND (s.configuration_locked_at IS NOT NULL))))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_srpc_rls_2e262931482d(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_analysis_owner;
REVOKE swiftpress_file_analysis_owner FROM postgres GRANTED BY postgres;
ALTER POLICY file_analyses_file_analysis_owner_select ON public.file_analyses USING (public.swiftpress_srpc_rls_3cf9766cbafa(file_analyses));
ALTER POLICY file_analyses_file_analysis_owner_select_colored_walkin_release ON public.file_analyses USING (public.swiftpress_srpc_rls_0d5ad68c6440(file_analyses));
ALTER POLICY file_analyses_file_analysis_owner_select_walk_in ON public.file_analyses USING (public.swiftpress_srpc_rls_df5e5a9290ed(file_analyses));
ALTER POLICY order_files_file_analysis_owner_select ON public.order_files USING (public.swiftpress_srpc_rls_219b0edf4d2b(order_files));
ALTER POLICY order_files_file_analysis_owner_select_colored_walkin_release ON public.order_files USING (public.swiftpress_srpc_rls_e042f619a4ec(order_files));
ALTER POLICY order_files_file_analysis_owner_select_walk_in ON public.order_files USING (public.swiftpress_srpc_rls_2e262931482d(order_files));
DO $verify$ BEGIN
 IF EXISTS(SELECT 1 FROM srpc_functions_before b FULL JOIN (SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace) p USING(oid) WHERE b.oid IS NOT NULL AND b.metadata IS DISTINCT FROM p.metadata)
 OR EXISTS(SELECT 1 FROM srpc_tables_before b FULL JOIN pg_class c USING(oid) WHERE b.oid IS NOT NULL AND ROW(b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity) IS DISTINCT FROM ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity))
 OR EXISTS(SELECT 1 FROM srpc_policies_before b FULL JOIN pg_policy p USING(oid) WHERE b.oid IS NULL OR p.oid IS NULL OR (b.metadata-'polqual') IS DISTINCT FROM (to_jsonb(p)-'polqual'))
 OR EXISTS((SELECT * FROM srpc_members_before EXCEPT SELECT * FROM pg_auth_members) UNION ALL (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM srpc_members_before))
 OR EXISTS(SELECT 1 FROM srpc_schema_before b JOIN pg_namespace n ON n.oid='public'::regnamespace WHERE b.nspacl IS DISTINCT FROM n.nspacl)
 THEN RAISE EXCEPTION 'SRPC changed protected authority metadata' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
