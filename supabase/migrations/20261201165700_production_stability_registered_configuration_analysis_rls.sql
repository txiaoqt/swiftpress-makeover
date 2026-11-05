-- SP-STAB-01: narrow Registered Colored configuration-owner analysis read contract.
-- Existing file RLS enforces registered storage scope; no storage_scope column grant is added.
-- expires_at is the existing trigger-maintained immutable-created_at + 24h deadline.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='60s';
CREATE TEMP TABLE stab07_policy_before ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_policy p;
CREATE TEMP TABLE stab07_functions_before ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE stab07_members_before ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE stab07_relations_before ON COMMIT DROP AS SELECT oid,relowner,relacl,relrowsecurity,relforcerowsecurity FROM pg_class WHERE relnamespace='public'::regnamespace;
CREATE TEMP TABLE stab07_columns_before ON COMMIT DROP AS SELECT attrelid,attnum,attacl FROM pg_attribute WHERE attrelid IN (SELECT oid FROM stab07_relations_before);
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('row_security')<>'on'
 OR (SELECT md5(jsonb_agg(jsonb_build_object('table',polrelid::regclass::text,'name',polname,'command',polcmd,'permissive',polpermissive,'roles',(SELECT jsonb_agg(rolname ORDER BY rolname) FROM pg_roles WHERE oid=ANY(polroles)),'using',pg_get_expr(polqual,polrelid),'check',pg_get_expr(polwithcheck,polrelid)) ORDER BY polrelid::regclass::text,polname)::text) FROM pg_policy WHERE polrelid IN ('public.file_analyses'::regclass,'public.file_page_analyses'::regclass,'public.order_files'::regclass,'public.order_submissions'::regclass))<>'85375a90ef56026e6269eb994b8a1882'
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_customer_configuration_owner' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolbypassrls AND NOT rolsuper)
 OR EXISTS(SELECT 1 FROM pg_class WHERE oid IN ('public.file_analyses'::regclass,'public.file_page_analyses'::regclass) AND (relowner<>'postgres'::regrole OR NOT relrowsecurity))
 OR has_table_privilege('swiftpress_customer_configuration_owner','public.file_analyses','SELECT')
 OR has_table_privilege('swiftpress_customer_configuration_owner','public.file_page_analyses','SELECT')
 THEN RAISE EXCEPTION 'SP-STAB-01 Registered configuration RLS predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
CREATE POLICY file_analyses_registered_colored_configuration_select ON public.file_analyses FOR SELECT TO swiftpress_customer_configuration_owner
USING (public.current_user_role()='customer' AND public.current_profile_id() IS NOT NULL
  AND file_analyses.service_code='colored_print' AND file_analyses.status='completed'
  AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
    WHERE f.id=file_analyses.file_id AND f.order_id IS NULL AND f.deleted_at IS NULL
      AND f.validation_status='valid' AND f.page_count>0 AND f.canonical_sha256_hex IS NOT NULL
      AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.guest_session_id IS NULL
      AND s.service_code='colored_print' AND s.status='draft'
      AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
      AND s.expires_at>clock_timestamp()));
CREATE POLICY file_page_analyses_registered_colored_configuration_select ON public.file_page_analyses FOR SELECT TO swiftpress_customer_configuration_owner
USING (EXISTS(SELECT 1 FROM public.file_analyses a WHERE a.id=file_page_analyses.file_analysis_id AND public.current_user_role()='customer' AND public.current_profile_id() IS NOT NULL
  AND a.service_code='colored_print' AND a.status='completed'
  AND EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
    WHERE f.id=a.file_id AND f.order_id IS NULL AND f.deleted_at IS NULL
      AND f.validation_status='valid' AND f.page_count>0 AND f.canonical_sha256_hex IS NOT NULL
      AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.guest_session_id IS NULL
      AND s.service_code='colored_print' AND s.status='draft'
      AND s.branch_locked_at IS NOT NULL AND s.configuration_locked_at IS NULL
      AND s.expires_at>clock_timestamp())));
DO $post$ BEGIN
 IF (SELECT count(*) FROM pg_policy p WHERE NOT EXISTS(SELECT 1 FROM stab07_policy_before b WHERE b.oid=p.oid))<>2
 OR EXISTS(SELECT 1 FROM pg_policy p WHERE NOT EXISTS(SELECT 1 FROM stab07_policy_before b WHERE b.oid=p.oid) AND (p.polname NOT IN ('file_analyses_registered_colored_configuration_select','file_page_analyses_registered_colored_configuration_select') OR p.polcmd<>'r' OR p.polroles<>ARRAY['swiftpress_customer_configuration_owner'::regrole::oid] OR NOT p.polpermissive))
 OR EXISTS(SELECT 1 FROM stab07_policy_before b LEFT JOIN pg_policy p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p))
 OR EXISTS((SELECT oid,to_jsonb(p) FROM pg_proc p EXCEPT SELECT * FROM stab07_functions_before) UNION ALL (SELECT * FROM stab07_functions_before EXCEPT SELECT oid,to_jsonb(p) FROM pg_proc p))
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM stab07_members_before) UNION ALL (SELECT * FROM stab07_members_before EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM stab07_relations_before b JOIN pg_class c USING(oid) WHERE ROW(b.relowner,b.relacl,b.relrowsecurity,b.relforcerowsecurity) IS DISTINCT FROM ROW(c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity))
 OR EXISTS(SELECT 1 FROM stab07_columns_before b JOIN pg_attribute a ON a.attrelid=b.attrelid AND a.attnum=b.attnum WHERE b.attacl IS DISTINCT FROM a.attacl)
 THEN RAISE EXCEPTION 'SP-STAB-01 RLS correction exceeded two SELECT policies' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
