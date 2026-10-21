-- Coordinated correction: bound repeated protected SELECT planning without changing authorization.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='2s';
CREATE TEMP TABLE rls_correction_members_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE rls_correction_schema_before ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE oid='public'::regnamespace;
CREATE TEMP TABLE rls_correction_functions_before ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p WHERE pronamespace='public'::regnamespace;
CREATE TEMP TABLE rls_correction_tables_before ON COMMIT DROP AS SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r';
CREATE TEMP TABLE rls_correction_columns_before ON COMMIT DROP AS SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attrelid IN (SELECT oid FROM rls_correction_tables_before) AND attnum>0 AND NOT attisdropped;
CREATE TEMP TABLE rls_correction_policies_before ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
DO $preflight$ BEGIN IF has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_registered_order_owner'::regrole AND member='postgres'::regrole AND (grantor='postgres'::regrole OR inherit_option OR set_option)) OR (SELECT count(*) FROM rls_correction_tables_before)<>41 THEN RAISE EXCEPTION 'Protected SELECT correction requires the approved authority baseline' USING ERRCODE='55000'; END IF; END $preflight$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_book_binding_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='0e9d34c8e013744ab64aa8b2c95cda7f') OR to_regprocedure('public.swiftpress_rls_file_analyses_95662ae082(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_book_binding_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_bw_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='94978256908e50ba945ebab41de224df') OR to_regprocedure('public.swiftpress_rls_file_analyses_40ba10e602(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_bw_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_bw_reg_owner_payment_gateway_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='ef46a2c5babe1f981dbe39f3a8b00cdb') OR to_regprocedure('public.swiftpress_rls_file_analyses_fb3eb8b1a0(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_bw_reg_owner_payment_gateway_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_bw_registered_order_owner_customer_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='b3c20ee66b9e2fc3204806d260fe310b') OR to_regprocedure('public.swiftpress_rls_file_analyses_68c952bbb5(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_bw_registered_order_owner_customer_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_bw_registered_order_owner_operations_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='35ea2329dbcc1ba97374c6bb66646aca') OR to_regprocedure('public.swiftpress_rls_file_analyses_5f69c2f3a0(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_bw_registered_order_owner_operations_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_colored_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='1ef4e097bdf28b531a15ee601dc4aa12') OR to_regprocedure('public.swiftpress_rls_file_analyses_bb581d25c6(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_colored_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_colored_registered_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='8ebd5a3b4156c89066ad106b9369b296') OR to_regprocedure('public.swiftpress_rls_file_analyses_f622aa2782(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_colored_registered_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_photo_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='f5a70d19908344dbaba825e73f9ee269') OR to_regprocedure('public.swiftpress_rls_file_analyses_f7f4e12a08(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_photo_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_photo_registered_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='89f75e39326e47e77a7795ca387ba2a3') OR to_regprocedure('public.swiftpress_rls_file_analyses_15cf4bbe64(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_photo_registered_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_analyses'::regclass AND polname='file_analyses_registered_order_owner_customer_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='a6f0020268811bc69d34aa5e888ccfb6') OR to_regprocedure('public.swiftpress_rls_file_analyses_a5de8daa03(public.file_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_analyses_registered_order_owner_customer_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_page_analyses'::regclass AND polname='file_page_analyses_bw_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='bd34da0848fabd36fc5917ff682a8a27') OR to_regprocedure('public.swiftpress_rls_file_page_analyses_7d99a6bfb2(public.file_page_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_page_analyses_bw_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_page_analyses'::regclass AND polname='file_page_analyses_bw_reg_owner_payment_gateway_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='141984d25f2b260e0376ed5eb3c7854b') OR to_regprocedure('public.swiftpress_rls_file_page_analyses_4443ac7cfa(public.file_page_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_page_analyses_bw_reg_owner_payment_gateway_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_page_analyses'::regclass AND polname='file_page_analyses_bw_registered_order_owner_customer_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='01a106d7c318ec9b04c0df3dc0bbc4b8') OR to_regprocedure('public.swiftpress_rls_file_page_analyses_05050526eb(public.file_page_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_page_analyses_bw_registered_order_owner_customer_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_page_analyses'::regclass AND polname='file_page_analyses_bw_registered_order_owner_operations_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='d43a4cff19b08a72adaed07fe8654ade') OR to_regprocedure('public.swiftpress_rls_file_page_analyses_014072eb3e(public.file_page_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_page_analyses_bw_registered_order_owner_operations_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_page_analyses'::regclass AND polname='file_page_analyses_colored_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='df861a1c420d47eccb9e92e3b92f3dee') OR to_regprocedure('public.swiftpress_rls_file_page_analyses_ff616ca3ef(public.file_page_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_page_analyses_colored_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.file_page_analyses'::regclass AND polname='file_page_analyses_colored_registered_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='220f9e93a352e2512807d978a500d3ce') OR to_regprocedure('public.swiftpress_rls_file_page_analyses_291190b49d(public.file_page_analyses)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: file_page_analyses_colored_registered_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_book_binding_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='1982a1297d00afd09c7f18566e96c09d') OR to_regprocedure('public.swiftpress_rls_order_files_cfa73fa7bc(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_book_binding_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_bw_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='5ba2b37f4f98aa06524b238319312026') OR to_regprocedure('public.swiftpress_rls_order_files_f2c2d3a6fb(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_bw_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_bw_reg_owner_payment_gateway_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='c78db28e32b4a45d2958d5699498b2f0') OR to_regprocedure('public.swiftpress_rls_order_files_b005e2308a(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_bw_reg_owner_payment_gateway_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_bw_registered_order_owner_customer_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='e5f69dc76319e64e1cd20531bf5a9f2d') OR to_regprocedure('public.swiftpress_rls_order_files_1f06faaea4(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_bw_registered_order_owner_customer_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_canonical_secure_viewer_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='c3e9c48ea361ba62a7bd50751ddb1f7b') OR to_regprocedure('public.swiftpress_rls_order_files_05eac9cb66(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_canonical_secure_viewer_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_colored_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='6c336827048804388b65281e2d898082') OR to_regprocedure('public.swiftpress_rls_order_files_9769493e46(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_colored_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_colored_registered_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='c91407e13564db61cf2d9a448af1bfb9') OR to_regprocedure('public.swiftpress_rls_order_files_b8a6037d96(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_colored_registered_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_customer_order_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='8d35bb43ec87c53e2373a1a65833f60b') OR to_regprocedure('public.swiftpress_rls_order_files_51b019d419(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_customer_order_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_guest_payment_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='486941478cc0bf3aa8808276421b3048') OR to_regprocedure('public.swiftpress_rls_order_files_f002f09ebe(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_guest_payment_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_operations_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='b07d81b217bc7baad4a38b99ec7b25d7') OR to_regprocedure('public.swiftpress_rls_order_files_2d7acbf249(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_operations_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_photo_cost_engine_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='ad075b2f66eb1fdb66758bbe7917d3a0') OR to_regprocedure('public.swiftpress_rls_order_files_4e3ad114e3(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_photo_cost_engine_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_photo_registered_owner_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='5013d4aee107c0dc1d9aae5e6ccf505e') OR to_regprocedure('public.swiftpress_rls_order_files_01bcdeb2e5(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_photo_registered_owner_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='order_files_registered_order_owner_customer_select' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='00b4c32be60e96d3f0cef0b345a4053a') OR to_regprocedure('public.swiftpress_rls_order_files_e7ccb4ad1c(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: order_files_registered_order_owner_customer_select' USING ERRCODE='55000'; END IF; END $guard$;
DO $guard$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='public.order_files'::regclass AND polname='tarpaulin_file_read' AND polroles=ARRAY['swiftpress_registered_order_owner'::regrole::oid] AND polcmd='r' AND polpermissive AND polwithcheck IS NULL AND md5(pg_get_expr(polqual,polrelid))='cfa5198b9bf4a8dca803b1a1472cc719') OR to_regprocedure('public.swiftpress_rls_order_files_4e07c5123b(public.order_files)') IS NOT NULL THEN RAISE EXCEPTION 'Unexpected policy baseline: tarpaulin_file_read' USING ERRCODE='55000'; END IF; END $guard$;
GRANT CREATE ON SCHEMA public TO swiftpress_registered_order_owner;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_registered_order_owner;
-- Exact original file_analyses_book_binding_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_95662ae082(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'book_binding'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = 'book_binding'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_95662ae082(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_bw_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_40ba10e602(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'bw_print'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = 'bw_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_40ba10e602(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_bw_reg_owner_payment_gateway_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_fb3eb8b1a0(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (public.swiftpress_is_service_role_request() AND (service_code = 'bw_print'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'registered'::public.storage_scope) AND (file_record.deleted_at IS NULL) AND (submission_record.service_code = 'bw_print'::text) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.guest_session_id IS NULL) AND (submission_record.status = 'payment_pending'::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_fb3eb8b1a0(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_bw_registered_order_owner_customer_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_68c952bbb5(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'bw_print'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.service_code = 'bw_print'::text) AND (public.current_user_role() = 'customer'::public.user_role))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_68c952bbb5(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_bw_registered_order_owner_operations_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_5f69c2f3a0(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'bw_print'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.orders order_record ON ((order_record.id = file_record.order_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND public.can_access_branch(order_record.branch_id))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_5f69c2f3a0(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_colored_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_bb581d25c6(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'colored_print'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = 'colored_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_bb581d25c6(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_colored_registered_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_f622aa2782(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'colored_print'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = 'customer'::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request()))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_f622aa2782(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_photo_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_f7f4e12a08(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'photo_print'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.service_code = 'photo_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp()))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_f7f4e12a08(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_photo_registered_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_15cf4bbe64(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'photo_print'::text) AND (public.swiftpress_is_service_role_request() OR (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.service_code = 'photo_print'::text) AND (public.current_user_role() = 'customer'::public.user_role)))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_15cf4bbe64(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_analyses_registered_order_owner_customer_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_analyses_a5de8daa03(p_row public.file_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((service_code = 'book_binding'::text) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'registered'::public.storage_scope) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.service_code = 'book_binding'::text) AND (public.current_user_role() = 'customer'::public.user_role))))) FROM (SELECT (p_row).*) AS file_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_analyses_a5de8daa03(public.file_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_page_analyses_bw_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_page_analyses_7d99a6bfb2(p_row public.file_page_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM ((public.file_analyses a
     JOIN public.order_files f ON ((f.id = a.file_id)))
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((a.id = file_page_analyses.file_analysis_id) AND (a.service_code = 'bw_print'::text) AND (s.service_code = 'bw_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))) FROM (SELECT (p_row).*) AS file_page_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_page_analyses_7d99a6bfb2(public.file_page_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_page_analyses_bw_reg_owner_payment_gateway_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_page_analyses_4443ac7cfa(p_row public.file_page_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (public.swiftpress_is_service_role_request() AND (EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = 'bw_print'::text) AND (file_record.storage_scope = 'registered'::public.storage_scope) AND (file_record.deleted_at IS NULL) AND (submission_record.service_code = 'bw_print'::text) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.guest_session_id IS NULL) AND (submission_record.status = 'payment_pending'::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL))))) FROM (SELECT (p_row).*) AS file_page_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_page_analyses_4443ac7cfa(public.file_page_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_page_analyses_bw_registered_order_owner_customer_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_page_analyses_05050526eb(p_row public.file_page_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = 'bw_print'::text) AND (submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = 'customer'::public.user_role)))) FROM (SELECT (p_row).*) AS file_page_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_page_analyses_05050526eb(public.file_page_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_page_analyses_bw_registered_order_owner_operations_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_page_analyses_014072eb3e(p_row public.file_page_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.orders order_record ON ((order_record.id = file_record.order_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = 'bw_print'::text) AND public.can_access_branch(order_record.branch_id)))) FROM (SELECT (p_row).*) AS file_page_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_page_analyses_014072eb3e(public.file_page_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_page_analyses_colored_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_page_analyses_ff616ca3ef(p_row public.file_page_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM ((public.file_analyses a
     JOIN public.order_files f ON ((f.id = a.file_id)))
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((a.id = file_page_analyses.file_analysis_id) AND (a.service_code = 'colored_print'::text) AND (s.service_code = 'colored_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))) FROM (SELECT (p_row).*) AS file_page_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_page_analyses_ff616ca3ef(public.file_page_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original file_page_analyses_colored_registered_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_file_page_analyses_291190b49d(p_row public.file_page_analyses) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM ((public.file_analyses analysis_record
     JOIN public.order_files file_record ON ((file_record.id = analysis_record.file_id)))
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((analysis_record.id = file_page_analyses.file_analysis_id) AND (analysis_record.service_code = 'colored_print'::text) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = 'customer'::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request())))) FROM (SELECT (p_row).*) AS file_page_analyses); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_file_page_analyses_291190b49d(public.file_page_analyses) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_book_binding_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_cfa73fa7bc(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = 'book_binding'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.branch_locked_at IS NOT NULL) AND (s.expires_at > clock_timestamp())))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_cfa73fa7bc(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_bw_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_f2c2d3a6fb(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = 'bw_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_f2c2d3a6fb(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_bw_reg_owner_payment_gateway_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_b005e2308a(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (public.swiftpress_is_service_role_request() AND (storage_scope = 'registered'::public.storage_scope) AND (deleted_at IS NULL) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = 'bw_print'::text) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.guest_session_id IS NULL) AND (submission_record.status = 'payment_pending'::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_b005e2308a(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_bw_registered_order_owner_customer_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_1f06faaea4(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'registered'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.service_code = 'bw_print'::text) AND (public.current_user_role() = 'customer'::public.user_role))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_1f06faaea4(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_canonical_secure_viewer_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_05eac9cb66(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (public.swiftpress_is_service_role_request() AND (deleted_at IS NULL) AND (validation_status = 'valid'::public.file_validation_status) AND (canonical_sha256_hex IS NOT NULL) AND (page_count > 0) AND ((storage_scope = 'registered'::public.storage_scope) OR ((storage_scope = 'walk_in_temporary'::public.storage_scope) AND (order_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM (public.order_submissions submission_record
     JOIN public.orders order_record ON (((order_record.id = order_files.order_id) AND (order_record.submission_id = submission_record.id))))
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND (submission_record.service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text])) AND (order_record.order_type = 'walk_in'::public.order_type) AND (order_record.customer_id IS NULL) AND (order_record.guest_session_id = submission_record.guest_session_id) AND (order_record.branch_id = submission_record.branch_id) AND (order_record.service_code = submission_record.service_code) AND (order_record.status = ANY (ARRAY['confirmed'::public.order_status, 'processing'::public.order_status, 'ready_for_claiming'::public.order_status, 'completed'::public.order_status])) AND (order_record.queue_lane = 'standard'::public.queue_lane) AND (EXISTS ( SELECT 1
           FROM jsonb_array_elements((order_record.pricing_snapshot -> 'files'::text)) snapshot(value)
          WHERE (((snapshot.value ->> 'file_id'::text) = (order_files.id)::text) AND ((snapshot.value ->> 'canonical_sha256_hex'::text) = order_files.canonical_sha256_hex))))))))) AND
CASE extension
    WHEN 'pdf'::text THEN ((mime_type = 'application/pdf'::text) AND (sha256_hex = canonical_sha256_hex) AND (original_bucket IS NOT NULL) AND (original_object_path IS NOT NULL))
    WHEN 'docx'::text THEN ((mime_type = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'::text) AND (preview_bucket IS NOT NULL) AND (preview_object_path IS NOT NULL) AND (preview_generated_at IS NOT NULL))
    WHEN 'png'::text THEN ((storage_scope = 'registered'::public.storage_scope) AND (mime_type = 'image/png'::text) AND (page_count = 1) AND (sha256_hex = canonical_sha256_hex))
    WHEN 'jpg'::text THEN ((storage_scope = 'registered'::public.storage_scope) AND (mime_type = 'image/jpeg'::text) AND (page_count = 1) AND (sha256_hex = canonical_sha256_hex))
    WHEN 'jpeg'::text THEN ((storage_scope = 'registered'::public.storage_scope) AND (mime_type = 'image/jpeg'::text) AND (page_count = 1) AND (sha256_hex = canonical_sha256_hex))
    ELSE false
END) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_05eac9cb66(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_colored_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_9769493e46(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = 'colored_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_9769493e46(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_colored_registered_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_b8a6037d96(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'registered'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = 'colored_print'::text) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = 'customer'::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request()))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_b8a6037d96(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_customer_order_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_51b019d419(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((order_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM public.orders order_record
  WHERE ((order_record.id = order_files.order_id) AND (order_record.customer_id = public.current_profile_id()) AND (order_record.order_type = 'registered'::public.order_type) AND (public.current_user_role() = 'customer'::public.user_role))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_51b019d419(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_guest_payment_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_f002f09ebe(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'walk_in_temporary'::public.storage_scope) AND (deleted_at IS NULL) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND public.swiftpress_is_service_role_request() AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND (submission_record.service_code = ANY (ARRAY['book_binding'::text, 'bw_print'::text, 'colored_print'::text, 'photo_print'::text])) AND (submission_record.status = 'payment_pending'::public.submission_status) AND (submission_record.configuration_locked_at IS NOT NULL))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_f002f09ebe(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_operations_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_2d7acbf249(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((order_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM public.orders order_record
  WHERE ((order_record.id = order_files.order_id) AND public.is_branch_admin_for(order_record.branch_id))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_2d7acbf249(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_photo_cost_engine_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_4e3ad114e3(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = 'photo_print'::text) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND (s.expires_at > clock_timestamp())))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_4e3ad114e3(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_photo_registered_owner_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_01bcdeb2e5(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'registered'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = 'photo_print'::text) AND (((submission_record.customer_id = public.current_profile_id()) AND (public.current_user_role() = 'customer'::public.user_role)) OR public.can_access_branch(submission_record.branch_id) OR public.swiftpress_is_service_role_request()))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_01bcdeb2e5(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original order_files_registered_order_owner_customer_select predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_e7ccb4ad1c(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'registered'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.customer_id = public.current_profile_id()) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.service_code = 'book_binding'::text) AND (public.current_user_role() = 'customer'::public.user_role))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_e7ccb4ad1c(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
-- Exact original tarpaulin_file_read predicate; nested SELECTs still enforce caller RLS.
CREATE FUNCTION public.swiftpress_rls_order_files_4e07c5123b(p_row public.order_files) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $predicate$
BEGIN RETURN (SELECT ((storage_scope = 'registered'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.service_code = 'tarpaulin_printing'::text))))) FROM (SELECT (p_row).*) AS order_files); END;
$predicate$;
REVOKE ALL ON FUNCTION public.swiftpress_rls_order_files_4e07c5123b(public.order_files) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_registered_order_owner;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;
ALTER POLICY file_analyses_book_binding_engine_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_95662ae082(file_analyses));
ALTER POLICY file_analyses_bw_cost_engine_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_40ba10e602(file_analyses));
ALTER POLICY file_analyses_bw_reg_owner_payment_gateway_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_fb3eb8b1a0(file_analyses));
ALTER POLICY file_analyses_bw_registered_order_owner_customer_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_68c952bbb5(file_analyses));
ALTER POLICY file_analyses_bw_registered_order_owner_operations_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_5f69c2f3a0(file_analyses));
ALTER POLICY file_analyses_colored_cost_engine_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_bb581d25c6(file_analyses));
ALTER POLICY file_analyses_colored_registered_owner_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_f622aa2782(file_analyses));
ALTER POLICY file_analyses_photo_cost_engine_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_f7f4e12a08(file_analyses));
ALTER POLICY file_analyses_photo_registered_owner_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_15cf4bbe64(file_analyses));
ALTER POLICY file_analyses_registered_order_owner_customer_select ON public.file_analyses USING (public.swiftpress_rls_file_analyses_a5de8daa03(file_analyses));
ALTER POLICY file_page_analyses_bw_cost_engine_select ON public.file_page_analyses USING (public.swiftpress_rls_file_page_analyses_7d99a6bfb2(file_page_analyses));
ALTER POLICY file_page_analyses_bw_reg_owner_payment_gateway_select ON public.file_page_analyses USING (public.swiftpress_rls_file_page_analyses_4443ac7cfa(file_page_analyses));
ALTER POLICY file_page_analyses_bw_registered_order_owner_customer_select ON public.file_page_analyses USING (public.swiftpress_rls_file_page_analyses_05050526eb(file_page_analyses));
ALTER POLICY file_page_analyses_bw_registered_order_owner_operations_select ON public.file_page_analyses USING (public.swiftpress_rls_file_page_analyses_014072eb3e(file_page_analyses));
ALTER POLICY file_page_analyses_colored_cost_engine_select ON public.file_page_analyses USING (public.swiftpress_rls_file_page_analyses_ff616ca3ef(file_page_analyses));
ALTER POLICY file_page_analyses_colored_registered_owner_select ON public.file_page_analyses USING (public.swiftpress_rls_file_page_analyses_291190b49d(file_page_analyses));
ALTER POLICY order_files_book_binding_engine_select ON public.order_files USING (public.swiftpress_rls_order_files_cfa73fa7bc(order_files));
ALTER POLICY order_files_bw_cost_engine_select ON public.order_files USING (public.swiftpress_rls_order_files_f2c2d3a6fb(order_files));
ALTER POLICY order_files_bw_reg_owner_payment_gateway_select ON public.order_files USING (public.swiftpress_rls_order_files_b005e2308a(order_files));
ALTER POLICY order_files_bw_registered_order_owner_customer_select ON public.order_files USING (public.swiftpress_rls_order_files_1f06faaea4(order_files));
ALTER POLICY order_files_canonical_secure_viewer_owner_select ON public.order_files USING (public.swiftpress_rls_order_files_05eac9cb66(order_files));
ALTER POLICY order_files_colored_cost_engine_select ON public.order_files USING (public.swiftpress_rls_order_files_9769493e46(order_files));
ALTER POLICY order_files_colored_registered_owner_select ON public.order_files USING (public.swiftpress_rls_order_files_b8a6037d96(order_files));
ALTER POLICY order_files_customer_order_owner_select ON public.order_files USING (public.swiftpress_rls_order_files_51b019d419(order_files));
ALTER POLICY order_files_guest_payment_owner_select ON public.order_files USING (public.swiftpress_rls_order_files_f002f09ebe(order_files));
ALTER POLICY order_files_operations_owner_select ON public.order_files USING (public.swiftpress_rls_order_files_2d7acbf249(order_files));
ALTER POLICY order_files_photo_cost_engine_select ON public.order_files USING (public.swiftpress_rls_order_files_4e3ad114e3(order_files));
ALTER POLICY order_files_photo_registered_owner_select ON public.order_files USING (public.swiftpress_rls_order_files_01bcdeb2e5(order_files));
ALTER POLICY order_files_registered_order_owner_customer_select ON public.order_files USING (public.swiftpress_rls_order_files_e7ccb4ad1c(order_files));
ALTER POLICY tarpaulin_file_read ON public.order_files USING (public.swiftpress_rls_order_files_4e07c5123b(order_files));
DO $verify$ BEGIN IF EXISTS(SELECT 1 FROM rls_correction_functions_before b JOIN pg_proc p ON p.oid=b.oid WHERE to_jsonb(p) IS DISTINCT FROM b.metadata) OR EXISTS(SELECT 1 FROM rls_correction_tables_before b JOIN pg_class c ON c.oid=b.oid WHERE ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) IS DISTINCT FROM ROW(b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity)) OR EXISTS(SELECT 1 FROM rls_correction_columns_before b JOIN pg_attribute a ON a.attrelid=b.attrelid AND a.attnum=b.attnum WHERE a.attacl IS DISTINCT FROM b.attacl) OR EXISTS(SELECT 1 FROM rls_correction_policies_before b JOIN pg_policy p ON p.oid=b.oid WHERE (to_jsonb(p)-'polqual') IS DISTINCT FROM (b.metadata-'polqual')) OR (SELECT count(*) FROM pg_policy)<>(SELECT count(*) FROM rls_correction_policies_before) OR EXISTS((SELECT * FROM rls_correction_members_before EXCEPT SELECT * FROM pg_auth_members) UNION ALL (SELECT * FROM pg_auth_members EXCEPT SELECT * FROM rls_correction_members_before)) OR EXISTS(SELECT 1 FROM rls_correction_schema_before b JOIN pg_namespace n ON n.oid='public'::regnamespace WHERE n.nspacl IS DISTINCT FROM b.nspacl) THEN RAISE EXCEPTION 'Protected SELECT correction changed protected authority metadata' USING ERRCODE='55000'; END IF; END $verify$;
COMMIT;
