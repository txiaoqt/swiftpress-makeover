-- PROVISIONAL / UNAPPLIED. Existing engines are extended in place at their
-- exact pinned prosrc digest. No pricing/analysis implementation is copied.
BEGIN;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE mr09_engine_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_engine_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
CREATE TEMP TABLE mr09_engine_metadata(oid oid,proowner oid,proacl aclitem[],proconfig text[],prosecdef boolean,provolatile "char") ON COMMIT DROP;
DO $g$ BEGIN IF current_user<>'postgres' OR to_regprocedure('public.issue_manual_upload_link(uuid,timestamptz)') IS NULL
 OR EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('swiftpress_function_owner','swiftpress_registered_order_owner','swiftpress_customer_configuration_owner','swiftpress_file_analysis_owner','swiftpress_file_validation_owner','swiftpress_bw_cost_owner','swiftpress_colored_cost_owner','swiftpress_book_binding_cost_owner','swiftpress_photo_cost_owner')
  AND (rolcanlogin OR rolbypassrls OR rolsuper OR has_schema_privilege(oid,'public','CREATE')))
 OR EXISTS(SELECT 1 FROM mr09_engine_members WHERE roleid IN ('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole,'swiftpress_customer_configuration_owner'::regrole,'swiftpress_file_analysis_owner'::regrole,'swiftpress_file_validation_owner'::regrole,'swiftpress_bw_cost_owner'::regrole,'swiftpress_colored_cost_owner'::regrole,'swiftpress_book_binding_cost_owner'::regrole,'swiftpress_photo_cost_owner'::regrole)
  AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Manual service predecessor/authority differs' USING ERRCODE='55000'; END IF; END $g$;
GRANT swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_file_validation_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_file_validation_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_branch_is_open(uuid,timestamptz) TO swiftpress_function_owner;
-- Nested file RLS reads the assigned branch under the validation owner.
GRANT SELECT(branch_id) ON public.order_submissions TO swiftpress_file_validation_owner;
SET LOCAL ROLE swiftpress_registered_order_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_is_service_role_request() TO swiftpress_file_validation_owner;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_branch_id() TO swiftpress_file_analysis_owner;
-- Existing reporting views use the registered owner's RLS, while expression
-- functions execute in the invoking reporting role's context.
GRANT EXECUTE ON FUNCTION public.swiftpress_manual_actor_for(uuid,uuid) TO swiftpress_super_admin_reporting_owner;
CREATE FUNCTION public.swiftpress_manual_processing_for(p_submission_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(public.swiftpress_is_service_role_request() AND EXISTS(
  SELECT 1 FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id
  WHERE s.id=p_submission_id AND s.origin='staff_initiated' AND s.order_type='walk_in'
   AND s.customer_id IS NULL AND s.guest_session_id IS NULL AND s.status='draft'
   AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL AND b.is_active IS TRUE
   AND NOT EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=s.id)),false)
$f$;
REVOKE ALL ON FUNCTION public.swiftpress_manual_processing_for(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_manual_processing_for(uuid) TO swiftpress_file_analysis_owner,swiftpress_file_validation_owner,swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_manual_processing_for(uuid) TO swiftpress_super_admin_reporting_owner;
RESET ROLE;
CREATE POLICY mr09_engine_submission_select ON public.order_submissions FOR SELECT TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_file_validation_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner
 USING(public.swiftpress_manual_actor_for(id,branch_id) OR public.swiftpress_manual_processing_for(id));
CREATE POLICY mr09_engine_submission_update ON public.order_submissions FOR UPDATE TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner
 USING(public.swiftpress_manual_actor_for(id,branch_id)) WITH CHECK(public.swiftpress_manual_actor_for(id,branch_id));
-- Analysis admission serializes with Leave/quote locking, but does not mutate
-- the submission. Retain the canonical column UPDATE grant solely for its lock.
CREATE POLICY mr09_analysis_submission_lock ON public.order_submissions FOR UPDATE TO swiftpress_file_analysis_owner
 USING(status='draft' AND configuration_locked_at IS NULL
  AND (public.swiftpress_manual_actor_for(id,branch_id) OR public.swiftpress_manual_processing_for(id)))
 WITH CHECK(false);
CREATE POLICY mr09_engine_file_select ON public.order_files FOR SELECT TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_file_validation_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id
  AND (public.swiftpress_manual_actor_for(s.id,s.branch_id) OR public.swiftpress_manual_processing_for(s.id))));
CREATE POLICY mr09_validation_file_update ON public.order_files FOR UPDATE TO swiftpress_file_validation_owner
 USING(public.swiftpress_manual_processing_for(submission_id)) WITH CHECK(public.swiftpress_manual_processing_for(submission_id));
-- The canonical Colored release-metrics helper runs as the analysis owner.
-- Staff-scoped reads must survive conversion; service processing stays draft-only.
CREATE POLICY mr09_analysis_read ON public.file_analyses FOR SELECT TO swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner
 USING(EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE f.id=file_analyses.file_id AND (public.swiftpress_manual_actor_for(s.id,s.branch_id) OR public.swiftpress_manual_processing_for(s.id))));
CREATE POLICY mr09_analysis_service ON public.file_analyses FOR ALL TO swiftpress_file_analysis_owner
 USING(EXISTS(SELECT 1 FROM public.order_files f WHERE f.id=file_analyses.file_id AND public.swiftpress_manual_processing_for(f.submission_id)))
 WITH CHECK(EXISTS(SELECT 1 FROM public.order_files f WHERE f.id=file_analyses.file_id AND public.swiftpress_manual_processing_for(f.submission_id)));
CREATE POLICY mr09_analysis_pages_read ON public.file_page_analyses FOR SELECT TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner
 USING(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE a.id=file_page_analyses.file_analysis_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)));
CREATE POLICY mr09_analysis_pages_service ON public.file_page_analyses FOR ALL TO swiftpress_file_analysis_owner
 USING(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=file_page_analyses.file_analysis_id AND public.swiftpress_manual_processing_for(f.submission_id)))
 WITH CHECK(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=file_page_analyses.file_analysis_id AND public.swiftpress_manual_processing_for(f.submission_id)));
CREATE POLICY mr09_cost_items ON public.submission_cost_items FOR ALL TO swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)))
 WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_cost_items.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)));
CREATE POLICY mr09_finishing_items ON public.submission_finishing_items FOR ALL TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)))
 WITH CHECK(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=submission_finishing_items.submission_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)));
-- GENERATED ADMISSION PATCHES follow. Each has a pinned source digest and
-- unchanged catalog metadata check; Registered/Guest predicates are retained.
GRANT SELECT(file_id,status,total_pages) ON public.file_analyses TO swiftpress_function_owner;
GRANT SELECT(file_analysis_id,page_number,analysis_payload) ON public.file_page_analyses TO swiftpress_function_owner;
CREATE POLICY mr09_pages_staff_read ON public.file_page_analyses FOR SELECT TO swiftpress_function_owner
 USING(EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE a.id=file_page_analyses.file_analysis_id AND public.swiftpress_manual_actor_for(s.id,s.branch_id)));
CREATE POLICY mr09_analysis_staff_queue ON public.file_analyses FOR INSERT TO swiftpress_file_analysis_owner
 WITH CHECK(status='queued' AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
  WHERE f.id=file_analyses.file_id AND s.service_code=file_analyses.service_code AND s.service_code IN ('bw_print','colored_print','book_binding')
   AND s.status='draft' AND s.configuration_locked_at IS NULL AND public.swiftpress_manual_actor_for(s.id,s.branch_id)));
CREATE POLICY mr09_validation_storage_read ON storage.objects FOR SELECT TO swiftpress_file_validation_owner
 USING(bucket_id='order-files' AND public.swiftpress_is_service_role_request() AND EXISTS(SELECT 1 FROM public.order_files f
  WHERE public.swiftpress_manual_processing_for(f.submission_id) AND
   ((f.original_bucket=objects.bucket_id AND f.original_object_path=objects.name) OR (f.preview_bucket=objects.bucket_id AND f.preview_object_path=objects.name))));
-- GENERATED PATCH REGISTRY: pinned CP commit 6f4abd6a94d29d81fa462839d670bad0461ee9c0

-- Also includes the effective 20261010122000 MR02 shared pricing read lock.
-- calculate_bw_print_cost_engine: supabase/migrations/20261009082657_mr01_commercial_policy_and_page_cost_identity.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_bw_print_cost_engine';
SET LOCAL ROLE swiftpress_bw_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_bw_print_cost_engine' AND proowner='swiftpress_bw_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'a7fcb79815ec7ca9c55dd505b4d6f87e' THEN RAISE EXCEPTION 'Pinned service admission differs: calculate_bw_print_cost_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$guest_session_id = p_guest_session_id$oldpart$,$newpart$(guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- proceed_bw_print_submission_engine: supabase/migrations/20261008205709_mr01_bw_v9_coverage_contract.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_bw_print_submission_engine';
SET LOCAL ROLE swiftpress_bw_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_bw_print_submission_engine' AND proowner='swiftpress_bw_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'bd46040fee19612b5c721da99b1723d4' THEN RAISE EXCEPTION 'Pinned service admission differs: proceed_bw_print_submission_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$guest_session_id = p_guest_session_id$oldpart$,$newpart$(guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_bw_print_cost_preview_engine: supabase/migrations/20261009082657_mr01_commercial_policy_and_page_cost_identity.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_bw_print_cost_preview_engine';
SET LOCAL ROLE swiftpress_bw_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_bw_print_cost_preview_engine' AND proowner='swiftpress_bw_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'c01558879ab318864d450d71ac50e809' THEN RAISE EXCEPTION 'Pinned service admission differs: get_bw_print_cost_preview_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- calculate_colored_print_cost_engine: supabase/migrations/20261013123000_mr02_colored_v8_accepting_contract.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_colored_print_cost_engine';
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_colored_print_cost_engine' AND proowner='swiftpress_colored_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'e8063337793ccc57d39e37e28ca6544f' THEN RAISE EXCEPTION 'Pinned service admission differs: calculate_colored_print_cost_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$guest_session_id = p_guest_session_id$oldpart$,$newpart$(guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- proceed_colored_print_submission_engine: supabase/migrations/20261005190000_eliminate_application_40001_retry_hazards.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_colored_print_submission_engine';
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_colored_print_submission_engine' AND proowner='swiftpress_colored_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'a0cb2ca6c3607159a064b07523b889aa' THEN RAISE EXCEPTION 'Pinned service admission differs: proceed_colored_print_submission_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$guest_session_id = p_guest_session_id$oldpart$,$newpart$(guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_colored_print_cost_preview_engine: supabase/migrations/20261013123000_mr02_colored_v8_accepting_contract.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_colored_print_cost_preview_engine';
SET LOCAL ROLE swiftpress_colored_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_colored_print_cost_preview_engine' AND proowner='swiftpress_colored_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'dfdb3928ca843b6bef78d5e0298c478d' THEN RAISE EXCEPTION 'Pinned service admission differs: get_colored_print_cost_preview_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- calculate_book_binding_cost_engine: supabase/migrations/20260925010000_isolate_book_binding_commercial_execution.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_book_binding_cost_engine';
SET LOCAL ROLE swiftpress_book_binding_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_book_binding_cost_engine' AND proowner='swiftpress_book_binding_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '564f7d4c2fb12da71005bd23aec7c449' THEN RAISE EXCEPTION 'Pinned service admission differs: calculate_book_binding_cost_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- proceed_book_binding_submission_engine: supabase/migrations/20261005190000_eliminate_application_40001_retry_hazards.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_book_binding_submission_engine';
SET LOCAL ROLE swiftpress_book_binding_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_book_binding_submission_engine' AND proowner='swiftpress_book_binding_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '8b7a5b89bdf181daf46cf633fc1144cb' THEN RAISE EXCEPTION 'Pinned service admission differs: proceed_book_binding_submission_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_book_binding_cost_preview_engine: supabase/migrations/20260925010000_isolate_book_binding_commercial_execution.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_book_binding_cost_preview_engine';
SET LOCAL ROLE swiftpress_book_binding_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_book_binding_cost_preview_engine' AND proowner='swiftpress_book_binding_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'bd5f82cf4cb928303e354f818167b0d2' THEN RAISE EXCEPTION 'Pinned service admission differs: get_book_binding_cost_preview_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- calculate_photo_print_cost_engine: supabase/migrations/20261004120000_v5_physical_ink_etc_defaults_correction.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_photo_print_cost_engine';
SET LOCAL ROLE swiftpress_photo_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='calculate_photo_print_cost_engine' AND proowner='swiftpress_photo_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'bad57bcca938b6beedb7f24f678389d3' THEN RAISE EXCEPTION 'Pinned service admission differs: calculate_photo_print_cost_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$x.guest_session_id=p_guest_session_id$oldpart$,$newpart$(x.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$x.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(x.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- proceed_photo_print_submission_engine: supabase/migrations/20261005190000_eliminate_application_40001_retry_hazards.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_photo_print_submission_engine';
SET LOCAL ROLE swiftpress_photo_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='proceed_photo_print_submission_engine' AND proowner='swiftpress_photo_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '7a602408901ff65780196d78ed03e8be' THEN RAISE EXCEPTION 'Pinned service admission differs: proceed_photo_print_submission_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$x.guest_session_id=p_guest_session_id$oldpart$,$newpart$(x.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$x.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(x.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_photo_print_cost_preview_engine: supabase/migrations/20260925030000_isolate_photo_commercial_execution.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_photo_print_cost_preview_engine';
SET LOCAL ROLE swiftpress_photo_cost_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_photo_print_cost_preview_engine' AND proowner='swiftpress_photo_cost_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'b48a75cb880501bd5eaf7f6660742222' THEN RAISE EXCEPTION 'Pinned service admission differs: get_photo_print_cost_preview_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.guest_session_id=p_guest_session_id$oldpart$,$newpart$(s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_bw_print_configuration_engine: supabase/migrations/20261006190000_defense_guest_print_read_reliability.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_bw_print_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_bw_print_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'e9ac39599d994f18ad9d16b0b40ae415' THEN RAISE EXCEPTION 'Pinned service admission differs: get_bw_print_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.guest_session_id=p_guest_session_id$oldpart$,$newpart$(s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>clock_timestamp()$oldpart$,$newpart$(s.expires_at>clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- set_bw_print_configuration_engine: supabase/migrations/20261005190000_eliminate_application_40001_retry_hazards.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_bw_print_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_bw_print_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '24258095435fa1a5f6d2c6266f6a4a4c' THEN RAISE EXCEPTION 'Pinned service admission differs: set_bw_print_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.guest_session_id=p_guest_session_id$oldpart$,$newpart$(s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_colored_print_configuration_engine: supabase/migrations/20261013123000_mr02_colored_v8_accepting_contract.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_colored_print_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_colored_print_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '08bd884ce6ce0aa2c24321c8ab2631f1' THEN RAISE EXCEPTION 'Pinned service admission differs: get_colored_print_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- set_colored_print_configuration_engine: supabase/migrations/20261013123000_mr02_colored_v8_accepting_contract.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_colored_print_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_colored_print_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '2ea03a3b5d3e96328331c97accff1487' THEN RAISE EXCEPTION 'Pinned service admission differs: set_colored_print_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- book_binding_configuration_engine: supabase/migrations/20260924140000_isolate_guest_book_binding_configuration_execution.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='book_binding_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='book_binding_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '74b68a7ea467b557a88dfa77c7293a9b' THEN RAISE EXCEPTION 'Pinned service admission differs: book_binding_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id = p_guest_session_id$oldpart$,$newpart$(submission_record.guest_session_id = p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- set_book_binding_configuration_engine: supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_book_binding_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_book_binding_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'f8bdcbf627c42ff5f0f557aad68fa29a' THEN RAISE EXCEPTION 'Pinned service admission differs: set_book_binding_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.guest_session_id=p_guest_session_id$oldpart$,$newpart$(s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>clock_timestamp()$oldpart$,$newpart$(s.expires_at>clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_photo_print_configuration_engine: supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_photo_print_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_photo_print_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'b57cf04cc148720875dea2855793f9f8' THEN RAISE EXCEPTION 'Pinned service admission differs: get_photo_print_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.guest_session_id=p_guest_session_id$oldpart$,$newpart$(s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- set_photo_print_configuration_engine: supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_photo_print_configuration_engine';
SET LOCAL ROLE swiftpress_customer_configuration_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='set_photo_print_configuration_engine' AND proowner='swiftpress_customer_configuration_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '70a4a3bc5e4d0765ea98e6db980d89eb' THEN RAISE EXCEPTION 'Pinned service admission differs: set_photo_print_configuration_engine' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$p_guest_session_id IS NULL$oldpart$,$newpart$(p_guest_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.guest_session_id=p_guest_session_id$oldpart$,$newpart$(s.guest_session_id=p_guest_session_id OR (p_guest_session_id IS NULL AND public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id)))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_actor_for(p_submission_id,p_guest_branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_guest_file_validation_context: supabase/migrations/20260916130000_integrate_guest_session_upload_validation.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_guest_file_validation_context';
SET LOCAL ROLE swiftpress_file_validation_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_guest_file_validation_context' AND proowner='swiftpress_file_validation_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '46efb535dd830c472f6481ed1c555b09' THEN RAISE EXCEPTION 'Pinned service admission differs: get_guest_file_validation_context' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$s.guest_session_id IS NOT NULL$oldpart$,$newpart$(s.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(s.id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(s.id))$newpart$);
 v_new:=replace(v_new,$oldpart$f.original_object_path LIKE 'walk-in/%'$oldpart$,$newpart$(f.original_object_path LIKE 'walk-in/%' OR (f.original_object_path LIKE 'manual/%' AND public.swiftpress_manual_processing_for(s.id)))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- complete_guest_file_validation: supabase/migrations/20260916130000_integrate_guest_session_upload_validation.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='complete_guest_file_validation';
SET LOCAL ROLE swiftpress_file_validation_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='complete_guest_file_validation' AND proowner='swiftpress_file_validation_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '18b281ac785eed022bd4e66efc017ee4' THEN RAISE EXCEPTION 'Pinned service admission differs: complete_guest_file_validation' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(s.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_guest_canonical_artifact_state: supabase/migrations/20260916130000_integrate_guest_session_upload_validation.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_guest_canonical_artifact_state';
SET LOCAL ROLE swiftpress_file_validation_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_guest_canonical_artifact_state' AND proowner='swiftpress_file_validation_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '90556e230fb3c7f6f98d24fe0335df44' THEN RAISE EXCEPTION 'Pinned service admission differs: get_guest_canonical_artifact_state' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$s.guest_session_id IS NOT NULL$oldpart$,$newpart$(s.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(s.id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(s.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- record_guest_canonical_artifact: supabase/migrations/20260916130000_integrate_guest_session_upload_validation.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='record_guest_canonical_artifact';
SET LOCAL ROLE swiftpress_file_validation_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='record_guest_canonical_artifact' AND proowner='swiftpress_file_validation_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'cde3defff52437e09bb0e57654cd3f8f' THEN RAISE EXCEPTION 'Pinned service admission differs: record_guest_canonical_artifact' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$s.guest_session_id IS NOT NULL$oldpart$,$newpart$(s.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(s.id))$newpart$);
 v_new:=replace(v_new,$oldpart$s.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(s.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(s.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- queue_guest_file_analysis: supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='queue_guest_file_analysis';
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='queue_guest_file_analysis' AND proowner='swiftpress_file_analysis_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'd72159a045bfce5d7c69f42e3f3dd619' THEN RAISE EXCEPTION 'Pinned service admission differs: queue_guest_file_analysis' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(submission_record.id) OR public.swiftpress_manual_actor_for(submission_record.id,submission_record.branch_id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(submission_record.id) OR public.swiftpress_manual_actor_for(submission_record.id,submission_record.branch_id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- claim_next_guest_file_analysis_lane: supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='claim_next_guest_file_analysis_lane';
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='claim_next_guest_file_analysis_lane' AND proowner='swiftpress_file_analysis_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '541c05efc95a7ddc94323d0e2d018b97' THEN RAISE EXCEPTION 'Pinned service admission differs: claim_next_guest_file_analysis_lane' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(submission_record.id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at > pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at > pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(submission_record.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- get_guest_canonical_analysis_artifact: supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_guest_canonical_analysis_artifact';
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='get_guest_canonical_analysis_artifact' AND proowner='swiftpress_file_analysis_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'c279a9b978027a91c2a5f61d99dda364' THEN RAISE EXCEPTION 'Pinned service admission differs: get_guest_canonical_analysis_artifact' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(submission_record.id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(submission_record.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;
-- complete_guest_file_analysis_attempt: no ownership/admission predicate to extend; unchanged.

-- release_guest_file_analysis_attempt: supabase/migrations/20260916131000_integrate_guest_analysis_configuration.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='release_guest_file_analysis_attempt';
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='release_guest_file_analysis_attempt' AND proowner='swiftpress_file_analysis_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM '8e4007da76170712461af02a144cc53b' THEN RAISE EXCEPTION 'Pinned service admission differs: release_guest_file_analysis_attempt' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(submission_record.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;

-- complete_guest_file_analysis: supabase/migrations/20261013123000_mr02_colored_v8_accepting_contract.sql; owner preserved.
INSERT INTO mr09_engine_metadata SELECT oid,proowner,proacl,proconfig,prosecdef,provolatile FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='complete_guest_file_analysis';
SET LOCAL ROLE swiftpress_file_analysis_owner;
DO $patch$ DECLARE v_oid oid;v_old text;v_new text;BEGIN
 SELECT oid,prosrc INTO STRICT v_oid,v_old FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname='complete_guest_file_analysis' AND proowner='swiftpress_file_analysis_owner'::regrole;
 IF md5(replace(v_old,E'\r\n',E'\n')) IS DISTINCT FROM 'bbe772f1b4aa81318a7bc98f0a1c2c72' THEN RAISE EXCEPTION 'Pinned service admission differs: complete_guest_file_analysis' USING ERRCODE='55000'; END IF;
 v_new:=replace(v_old,E'\r\n',E'\n');
 v_new:=replace(v_new,$oldpart$submission_record.guest_session_id IS NOT NULL$oldpart$,$newpart$(submission_record.guest_session_id IS NOT NULL OR public.swiftpress_manual_processing_for(submission_record.id))$newpart$);
 v_new:=replace(v_new,$oldpart$submission_record.expires_at>pg_catalog.clock_timestamp()$oldpart$,$newpart$(submission_record.expires_at>pg_catalog.clock_timestamp() OR public.swiftpress_manual_processing_for(submission_record.id))$newpart$);
 EXECUTE replace(pg_get_functiondef(v_oid),v_old,v_new);
END $patch$;
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
CREATE FUNCTION public.request_manual_file_analysis(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE f record; n integer:=0;
BEGIN
 IF public.swiftpress_manual_actor_for(p_submission_id,public.current_branch_id()) IS NOT TRUE THEN
  RAISE EXCEPTION 'Manual analysis authority required' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND status='draft' AND configuration_locked_at IS NULL
  AND service_code IN ('bw_print','colored_print','book_binding') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Manual document analysis unavailable' USING ERRCODE='55000'; END IF;
 FOR f IN SELECT id FROM public.order_files WHERE submission_id=p_submission_id AND deleted_at IS NULL ORDER BY file_sequence LOOP
  PERFORM public.queue_guest_file_analysis(f.id); n:=n+1;
 END LOOP;
 IF n=0 THEN RAISE EXCEPTION 'No validated documents available' USING ERRCODE='55000'; END IF;
 RETURN jsonb_build_object('submission_id',p_submission_id,'queued_files',n);
END $f$;
REVOKE ALL ON FUNCTION public.request_manual_file_analysis(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_manual_file_analysis(uuid) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_manual_service_configuration(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b uuid;s text;
BEGIN b:=swiftpress_manual.staff_scope(p_submission_id);
 IF EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id) THEN RAISE EXCEPTION 'Manual terminal submission cannot resume configuration' USING ERRCODE='55000'; END IF;
 SELECT service_code INTO s FROM public.order_submissions WHERE id=p_submission_id;
 CASE s WHEN 'bw_print' THEN RETURN public.get_bw_print_configuration_engine(p_submission_id,b,NULL);
 WHEN 'colored_print' THEN RETURN public.get_colored_print_configuration_engine(p_submission_id,b,NULL);
 WHEN 'book_binding' THEN RETURN public.book_binding_configuration_engine(p_submission_id,b,NULL);
 WHEN 'photo_print' THEN RETURN public.get_photo_print_configuration_engine(p_submission_id,NULL,NULL,b);
 ELSE RAISE EXCEPTION 'Manual service unavailable' USING ERRCODE='55000'; END CASE;
END $f$;
CREATE FUNCTION public.set_manual_service_configuration(p_submission_id uuid,p_configuration jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE b uuid;s text;c jsonb:=p_configuration;
BEGIN b:=swiftpress_manual.staff_scope(p_submission_id);
 IF c IS NULL OR jsonb_typeof(c)<>'object' THEN RAISE EXCEPTION 'Service configuration required' USING ERRCODE='22023'; END IF;
 SELECT service_code INTO s FROM public.order_submissions WHERE id=p_submission_id;
 CASE s
 WHEN 'bw_print' THEN RETURN public.set_bw_print_configuration_engine(p_submission_id,b,NULL,(c->>'paper_size')::public.paper_size,(c->>'quantity')::integer,c->>'finishing_code',(c->>'folder_quantity')::integer,coalesce(c->'lamination_targets','[]'::jsonb));
 WHEN 'colored_print' THEN RETURN public.set_colored_print_configuration_engine(p_submission_id,b,NULL,(c->>'paper_size')::public.paper_size,(c->>'paper_stock')::public.colored_paper_stock,(c->>'quantity')::integer,c->>'finishing_code',(c->>'folder_quantity')::integer,coalesce(c->'lamination_targets','[]'::jsonb));
 WHEN 'book_binding' THEN RETURN public.set_book_binding_configuration_engine(p_submission_id,b,NULL,(c->>'paper_size')::public.paper_size,(c->>'quantity')::integer,(c->>'book_title_line_count')::smallint,(c->>'book_name_count')::smallint);
 WHEN 'photo_print' THEN RETURN public.set_photo_print_configuration_engine(p_submission_id,NULL,NULL,b,c->>'mode',c->>'option_code',(c->>'material')::public.photo_material,(c->>'quantity')::integer,c->'add_ons',c->>'name_to_display');
 ELSE RAISE EXCEPTION 'Manual service unavailable' USING ERRCODE='55000'; END CASE;
END $f$;
CREATE FUNCTION public.get_manual_cost_summary(p_submission_id uuid,p_operation text DEFAULT 'preview') RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='60s' AS $f$
DECLARE b uuid;s text;r jsonb;
BEGIN b:=swiftpress_manual.staff_scope(p_submission_id);
 IF p_operation IS NULL OR p_operation NOT IN ('calculate','preview','lock') THEN RAISE EXCEPTION 'Invalid quotation operation' USING ERRCODE='22023'; END IF;
 SELECT service_code INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 IF p_operation='lock' THEN
  IF public.swiftpress_branch_is_open(b,clock_timestamp()) IS NOT TRUE OR EXISTS(
   SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE submission_id=p_submission_id AND managed
    AND logical_file_id IS NULL AND registration_blocked_at IS NULL AND writer_phase<>'no_write') THEN
   RAISE EXCEPTION 'Resolve admitted uploads and verify branch hours before locking' USING ERRCODE='PT409'; END IF;
 END IF;
 CASE s
 WHEN 'bw_print' THEN CASE p_operation WHEN 'calculate' THEN r:=public.calculate_bw_print_cost_engine(p_submission_id,NULL,NULL,b); WHEN 'lock' THEN r:=public.proceed_bw_print_submission_engine(p_submission_id,NULL,NULL,b); ELSE r:=public.get_bw_print_cost_preview_engine(p_submission_id,NULL,NULL,b); END CASE;
 WHEN 'colored_print' THEN CASE p_operation WHEN 'calculate' THEN r:=public.calculate_colored_print_cost_engine(p_submission_id,NULL,NULL,b); WHEN 'lock' THEN r:=public.proceed_colored_print_submission_engine(p_submission_id,NULL,NULL,b); ELSE r:=public.get_colored_print_cost_preview_engine(p_submission_id,NULL,NULL,b); END CASE;
 WHEN 'book_binding' THEN CASE p_operation WHEN 'calculate' THEN r:=public.calculate_book_binding_cost_engine(p_submission_id,NULL,NULL,b); WHEN 'lock' THEN r:=public.proceed_book_binding_submission_engine(p_submission_id,NULL,NULL,b); ELSE r:=public.get_book_binding_cost_preview_engine(p_submission_id,NULL,NULL,b); END CASE;
 WHEN 'photo_print' THEN CASE p_operation WHEN 'calculate' THEN r:=public.calculate_photo_print_cost_engine(p_submission_id,NULL,NULL,b); WHEN 'lock' THEN r:=public.proceed_photo_print_submission_engine(p_submission_id,NULL,NULL,b); ELSE r:=public.get_photo_print_cost_preview_engine(p_submission_id,NULL,NULL,b); END CASE;
 ELSE RAISE EXCEPTION 'Manual service unavailable' USING ERRCODE='55000'; END CASE;
 IF p_operation='lock' THEN UPDATE swiftpress_manual.capabilities SET revoked_at=clock_timestamp() WHERE submission_id=p_submission_id AND revoked_at IS NULL; END IF;
 RETURN r;
END $f$;
CREATE FUNCTION public.get_manual_processing_state(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN PERFORM swiftpress_manual.staff_scope(p_submission_id);
 RETURN jsonb_build_object('submission_id',p_submission_id,'files',coalesce((SELECT jsonb_agg(jsonb_build_object(
  'id',f.id,'name',f.original_file_name,'validation_status',f.validation_status,'validation_message',f.validation_message,
  'analysis_status',a.status,'total_pages',a.total_pages) ORDER BY f.file_sequence)
  FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id
  WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL),'[]'::jsonb));
END $f$;
CREATE FUNCTION public.get_manual_document_pages(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN PERFORM swiftpress_manual.staff_scope(p_submission_id);
 RETURN coalesce((SELECT jsonb_agg(jsonb_build_object('file_id',f.id,'page_number',p.page_number,
  'is_blank',CASE a.service_code WHEN 'bw_print' THEN (p.analysis_payload->>'is_blank')::boolean
   ELSE p.analysis_payload->>'page_classification'='BLANK' END) ORDER BY f.file_sequence,p.page_number)
  FROM public.order_files f JOIN public.file_analyses a ON a.file_id=f.id JOIN public.file_page_analyses p ON p.file_analysis_id=a.id
  WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL AND a.status='completed' AND a.service_code IN ('bw_print','colored_print')),'[]'::jsonb);
END $f$;
REVOKE ALL ON FUNCTION public.get_manual_service_configuration(uuid),public.set_manual_service_configuration(uuid,jsonb),public.get_manual_cost_summary(uuid,text),public.get_manual_processing_state(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_manual_document_pages(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_manual_document_pages(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_manual_service_configuration(uuid),public.set_manual_service_configuration(uuid,jsonb),public.get_manual_cost_summary(uuid,text),public.get_manual_processing_state(uuid) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_file_validation_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner;
REVOKE swiftpress_function_owner,swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,swiftpress_file_validation_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner FROM postgres GRANTED BY postgres;
DO $v$ BEGIN
 IF EXISTS((SELECT * FROM mr09_engine_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)
 UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_engine_members))
 OR EXISTS(SELECT nspacl FROM mr09_engine_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public')
 OR EXISTS(SELECT 1 FROM mr09_engine_metadata old JOIN pg_proc p USING(oid)
  WHERE (old.proowner,old.proacl,old.proconfig,old.prosecdef,old.provolatile) IS DISTINCT FROM (p.proowner,p.proacl,p.proconfig,p.prosecdef,p.provolatile)) THEN
 RAISE EXCEPTION 'Manual engine authority metadata changed' USING ERRCODE='55000'; END IF;
END $v$;
NOTIFY pgrst,'reload schema'; COMMIT;
