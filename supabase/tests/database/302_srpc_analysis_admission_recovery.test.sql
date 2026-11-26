-- SRPC Test 302: rollback-only synthetic identities; no Storage bytes or broker messages.
BEGIN;
SET LOCAL ROLE postgres;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();

-- Current onboarding fixture follows Test 272's protected owner/service protocol.
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000300001','SRPC 300','Synthetic branch',false),
 ('00000000-0000-4000-8000-000000300002','SRPC other 300','Synthetic other branch',false);
UPDATE public.branches SET operating_hours=(
 SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
 FROM generate_series(1,7) day)
WHERE id IN ('00000000-0000-4000-8000-000000300001','00000000-0000-4000-8000-000000300002');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000030001'||n)::uuid,'authenticated','authenticated',
 'srpc300-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(1,4) n;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000300011','SRPC admin','branch_admin','00000000-0000-4000-8000-000000300001',true),
 ('00000000-0000-4000-8000-000000300012','SRPC other admin','branch_admin','00000000-0000-4000-8000-000000300002',true),
 ('00000000-0000-4000-8000-000000300013','SRPC customer','customer',NULL,true),
 ('00000000-0000-4000-8000-000000300014','SRPC foreign customer','customer',NULL,true);
GRANT swiftpress_super_admin_branch_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE swiftpress_super_admin_branch_owner;
UPDATE public.branches SET staff_onboarding=jsonb_build_object('state','pending','current',
 jsonb_build_object('profile_id',CASE WHEN id='00000000-0000-4000-8000-000000300001'::uuid
 THEN '00000000-0000-4000-8000-000000300011' ELSE '00000000-0000-4000-8000-000000300012' END,
 'invitation_required',true,'generation',gen_random_uuid()))
WHERE id IN ('00000000-0000-4000-8000-000000300001','00000000-0000-4000-8000-000000300002');
RESET ROLE;
RESET SESSION AUTHORIZATION;
SET LOCAL ROLE postgres;
CREATE TEMP TABLE onboarding_300 AS SELECT id,staff_onboarding FROM public.branches
 WHERE id IN ('00000000-0000-4000-8000-000000300001','00000000-0000-4000-8000-000000300002');
GRANT SELECT ON onboarding_300 TO service_role;
SET SESSION AUTHORIZATION authenticator;
SET LOCAL ROLE service_role;
DO $onboard$
DECLARE b record; p uuid; g uuid; s uuid;
BEGIN
 FOR b IN SELECT * FROM onboarding_300 LOOP
  p:=(b.staff_onboarding->'current'->>'profile_id')::uuid;
  g:=(b.staff_onboarding->'current'->>'generation')::uuid; s:=gen_random_uuid();
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,s,'accepted');
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,s,'setup');
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,s,'signout');
  PERFORM public.swiftpress_record_staff_onboarding(p,b.id,g,gen_random_uuid(),'login');
 END LOOP;
END $onboard$;
RESET ROLE;
RESET SESSION AUTHORIZATION;
SET LOCAL ROLE postgres;
REVOKE swiftpress_super_admin_branch_owner FROM postgres GRANTED BY postgres;

SELECT ok((SELECT bool_and(b.is_active AND b.staff_onboarding->>'state'='completed') FROM onboarding_300 o
 JOIN public.branches b USING(id)),'synthetic branches complete the current onboarding guard');
SELECT ok(NOT has_function_privilege('authenticated','public.queue_registered_customer_file_analysis(uuid)','EXECUTE')
 AND NOT has_function_privilege('anon','public.queue_registered_customer_file_analysis(uuid)','EXECUTE'),
 'browsers cannot invoke service admission directly');
SELECT ok(has_function_privilege('service_role','public.queue_registered_customer_file_analysis(uuid)','EXECUTE')
 AND has_function_privilege('service_role','public.queue_guest_file_analysis(uuid)','EXECUTE'),
 'existing server-only admission grants remain available');

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at)
VALUES
 ('00000000-0000-4000-8000-000000300101','00000000-0000-4000-8000-000000300001','00000000-0000-4000-8000-000000300013','book_binding','registered','draft',now()),
 ('00000000-0000-4000-8000-000000300102','00000000-0000-4000-8000-000000300001','00000000-0000-4000-8000-000000300014','book_binding','registered','draft',now());
CREATE TEMP TABLE context_300(label text PRIMARY KEY,value jsonb);
GRANT SELECT,INSERT,UPDATE ON context_300 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300013"}',true);
SET SESSION AUTHORIZATION authenticator;
SET LOCAL ROLE authenticated;
INSERT INTO context_300 VALUES('own',public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000300101'));
RESET ROLE;
RESET SESSION AUTHORIZATION;
SET LOCAL ROLE postgres;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300014"}',true);
SET SESSION AUTHORIZATION authenticator;
SET LOCAL ROLE authenticated;
INSERT INTO context_300 VALUES('foreign',public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000300102'));
RESET ROLE;
RESET SESSION AUTHORIZATION;
SET LOCAL ROLE postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,
 original_bucket,original_object_path,page_count,validation_status,sha256_hex,canonical_sha256_hex)
SELECT ('00000000-0000-4000-8000-00000030020'||n)::uuid,('00000000-0000-4000-8000-00000030010'||n)::uuid,
 1,'registered','srpc.pdf','application/pdf','pdf',1000,'order-files',
 (SELECT value->>'next_storage_object_name' FROM context_300 WHERE label=CASE WHEN n=1 THEN 'own' ELSE 'foreign' END),
 1,'valid',repeat('a',64),repeat('a',64) FROM generate_series(1,2)n;

SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300013"}',true);
SET SESSION AUTHORIZATION authenticator;
SET LOCAL ROLE authenticated;
INSERT INTO context_300 VALUES('sibling-context',public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000300101'));
RESET ROLE;
RESET SESSION AUTHORIZATION;
SET LOCAL ROLE postgres;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,
 original_bucket,original_object_path,page_count,validation_status,sha256_hex,canonical_sha256_hex)
SELECT '00000000-0000-4000-8000-000000300203','00000000-0000-4000-8000-000000300101',
 2,'registered','sibling.pdf','application/pdf','pdf',1000,'order-files',value->>'next_storage_object_name',
 1,'valid',repeat('b',64),repeat('b',64) FROM context_300 WHERE label='sibling-context';

CREATE FUNCTION pg_temp.srpc_error(statement text) RETURNS text LANGUAGE plpgsql AS $f$
BEGIN EXECUTE statement; RETURN NULL; EXCEPTION WHEN OTHERS THEN RETURN SQLSTATE; END $f$;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300013"}',true);
SET SESSION AUTHORIZATION authenticator;
SET LOCAL ROLE authenticated;
SELECT is(public.current_user_role()::text,'customer','current active Customer authority is required');
SELECT ok(public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000300101')::text
 LIKE '%00000000-0000-4000-8000-000000300201%','authorized context exposes the exact current own file');
SELECT ok(pg_temp.srpc_error($q$SELECT public.get_registered_customer_upload_context('00000000-0000-4000-8000-000000300102')$q$)
 =ANY(ARRAY['42501','P0002','55000']),'foreign draft never supplies service-admission identities');
SELECT is(pg_temp.srpc_error($q$SELECT public.queue_registered_customer_file_analysis('00000000-0000-4000-8000-000000300201')$q$),
 '42501','authenticated caller cannot bypass the application authorization gate');
RESET ROLE;
RESET SESSION AUTHORIZATION;
SET LOCAL ROLE postgres;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET SESSION AUTHORIZATION authenticator;
SET LOCAL ROLE service_role;
INSERT INTO context_300 VALUES('admitted',to_jsonb(public.queue_registered_customer_file_analysis('00000000-0000-4000-8000-000000300201')));
SELECT is(to_jsonb(public.queue_registered_customer_file_analysis('00000000-0000-4000-8000-000000300201')),
 (SELECT value FROM context_300 WHERE label='admitted'),'lost admission replies reconcile to the same durable analysis identity');
INSERT INTO context_300 VALUES('dispatch',public.prepare_file_analysis_dispatch('00000000-0000-4000-8000-000000300201','srpc-isolated',3,10,10485760));
SELECT is(public.prepare_file_analysis_dispatch('00000000-0000-4000-8000-000000300201','srpc-isolated',3,10,10485760),
 (SELECT value FROM context_300 WHERE label='dispatch'),'repeated dispatch retains the durable event identity');
SELECT public.queue_registered_customer_file_analysis('00000000-0000-4000-8000-000000300203');
INSERT INTO context_300 VALUES('sibling',public.prepare_file_analysis_dispatch('00000000-0000-4000-8000-000000300203','srpc-isolated',3,10,10485760));
SELECT is((SELECT value->'lanes' FROM context_300 WHERE label='sibling'),'[]'::jsonb,
 'second validated file is durably admitted without competing broker notification');
SELECT is(public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,
 'srpc-early-sibling','srpc-isolated','general',120,3)->>'state','parked',
 'same-submission successor cannot overtake its predecessor') FROM context_300 WHERE label='sibling';
INSERT INTO context_300 SELECT 'claim',public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,
 'srpc-owner','srpc-isolated','general',120,3) FROM context_300 WHERE label='dispatch';
SELECT is((SELECT value->>'state' FROM context_300 WHERE label='claim'),'claimed','an admitted request reaches one protected worker owner');
SELECT ok(public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,
 'srpc-duplicate','srpc-isolated','general',120,3)->>'state'<> 'claimed','duplicate delivery cannot acquire a second owner')
 FROM context_300 WHERE label='dispatch';
SELECT is(pg_temp.srpc_error(format('SELECT public.complete_registered_customer_file_analysis_attempt(%L,%L,1,%L::jsonb,%L::jsonb)',
 (SELECT value->>'analysis_id' FROM context_300 WHERE label='dispatch'),'wrong-owner','{}','[]')),
 'P0002','completion preserves the current worker fence');
SELECT public.complete_registered_customer_file_analysis_attempt((value->>'analysis_id')::uuid,'srpc-owner',1,
 '{"processor":"book_binding","result":"canonical_pdf_page_count"}'::jsonb,'[]'::jsonb)
 FROM context_300 WHERE label='dispatch';
SELECT is(public.get_registered_customer_file_analysis_state((value->>'analysis_id')::uuid)->>'status','completed',
 'a lost completion reply is recoverable from authoritative persisted state') FROM context_300 WHERE label='dispatch';
INSERT INTO context_300 SELECT 'continuation',public.continue_file_analysis_dispatch(
 (value->>'analysis_id')::uuid,(value->>'event_id')::uuid,'srpc-isolated',3) FROM context_300 WHERE label='dispatch';
SELECT is((SELECT value->>'analysis_id' FROM context_300 WHERE label='continuation'),
 (SELECT value->>'analysis_id' FROM context_300 WHERE label='sibling'),
 'completion wakes the exact durably admitted second file');
SELECT is(public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,
 'srpc-sibling-owner','srpc-isolated','general',120,3)->>'state','claimed',
 'second file acquires authority after the predecessor completes') FROM context_300 WHERE label='sibling';
SELECT public.complete_registered_customer_file_analysis_attempt((value->>'analysis_id')::uuid,'srpc-sibling-owner',1,
 '{"processor":"book_binding","result":"canonical_pdf_page_count"}'::jsonb,'[]'::jsonb)
 FROM context_300 WHERE label='sibling';
SELECT is(public.get_registered_customer_file_analysis_state((value->>'analysis_id')::uuid)->>'status','completed',
 'both files finish through persisted worker and continuation authority') FROM context_300 WHERE label='sibling';
RESET ROLE;
RESET SESSION AUTHORIZATION;
SET LOCAL ROLE postgres;
SELECT is((SELECT count(*) FROM public.file_analyses WHERE file_id='00000000-0000-4000-8000-000000300201'),1::bigint,
 'admission, duplicate delivery and completion create exactly one analysis');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE file_id='00000000-0000-4000-8000-000000300202'),0::bigint,
 'foreign file remains untouched');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_super_admin_branch_owner'::regrole
 AND member='postgres'::regrole AND grantor='postgres'::regrole),'fixture installer membership is restored');

-- Independent, frozen pre-correction predicates; never reconstruct these from
-- the installed helper body. Materialized rows include denied contexts.
CREATE TEMP TABLE expected_srpc_policy(table_name text,policy_name text,function_name text,original_predicate text,owner_name text DEFAULT 'swiftpress_function_owner');
INSERT INTO expected_srpc_policy(table_name,policy_name,function_name,original_predicate) VALUES
('file_analyses','cp03a_owner_analysis_visibility','swiftpress_srpc_rls_00984568e0f2',$original$(public.swiftpress_is_service_role_request() OR (EXISTS ( SELECT 1
   FROM (public.order_files f
     JOIN public.order_submissions s ON ((s.id = f.submission_id)))
  WHERE ((f.id = file_analyses.file_id) AND (s.customer_id = public.current_profile_id())))))$original$),
('file_analyses','file_analyses_protected_owner_select_registered_setup','swiftpress_srpc_rls_42ff2ef93969',$original$((service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text])) AND (EXISTS ( SELECT 1
   FROM public.order_files file_record
  WHERE (file_record.id = file_analyses.file_id))))$original$),
('order_files','cp03a_owner_file_visibility','swiftpress_srpc_rls_cda4701011db',$original$(public.swiftpress_is_service_role_request() OR (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.customer_id = public.current_profile_id())))))$original$),
('order_files','order_files_protected_owner_select_registered_setup','swiftpress_srpc_rls_e51dcf0edc40',$original$((public.current_user_role() = 'customer'::public.user_role) AND (storage_scope = 'registered'::public.storage_scope) AND (order_id IS NULL) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.status = 'draft'::public.submission_status) AND (submission_record.configuration_locked_at IS NULL)))))$original$);
CREATE TEMP TABLE srpc_fixture_files AS SELECT * FROM public.order_files;
CREATE TEMP TABLE srpc_fixture_analyses AS SELECT * FROM public.file_analyses;
GRANT SELECT ON expected_srpc_policy,srpc_fixture_files,srpc_fixture_analyses TO swiftpress_function_owner;
SELECT ok((SELECT count(*) FROM srpc_fixture_files)>1 AND (SELECT count(*) FROM srpc_fixture_analyses)>0,
 'predicate comparison has populated positive and negative row candidates');
SELECT ok((SELECT count(*)=4 AND bool_and(NOT p.prosecdef AND p.provolatile='s'
 AND p.proowner='swiftpress_function_owner'::regrole AND p.proconfig=ARRAY['search_path=pg_catalog']
 AND NOT has_function_privilege('anon',p.oid,'EXECUTE')
 AND NOT has_function_privilege('authenticated',p.oid,'EXECUTE')
 AND NOT has_function_privilege('service_role',p.oid,'EXECUTE'))
 FROM pg_proc p WHERE p.proname IN (SELECT function_name FROM expected_srpc_policy)),
 'four predicate boundaries retain private invoker authority and fixed search path');
CREATE FUNCTION pg_temp.compare_srpc_policy() RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $compare$
DECLARE e record; valid boolean;
BEGIN
 FOR e IN SELECT * FROM pg_temp.expected_srpc_policy WHERE owner_name=current_user LOOP
  EXECUTE format('SELECT bool_and((%s) IS NOT DISTINCT FROM public.%I(jsonb_populate_record(NULL::public.%I,to_jsonb(%I)))) FROM pg_temp.%I AS %I',
   e.original_predicate,e.function_name,e.table_name,e.table_name,
   CASE e.table_name WHEN 'order_files' THEN 'srpc_fixture_files' ELSE 'srpc_fixture_analyses' END,e.table_name) INTO valid;
  IF valid IS DISTINCT FROM true THEN RETURN false; END IF;
 END LOOP;
 RETURN true;
END $compare$;
GRANT EXECUTE ON FUNCTION pg_temp.compare_srpc_policy() TO swiftpress_function_owner;
-- Installer context is not postgres SESSION_USER, matching PostgREST's lack of
-- the historical operator-review exception. Each nested read uses actual RLS.
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300013"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'all four independent original predicates agree for the owning active customer');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300014"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'all four predicates agree for the other customer and foreign draft');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000399999"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'all four predicates agree for an unknown subject');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'all four predicates agree with missing subject');
SELECT set_config('request.jwt.claims','{"role":"anon"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'all four predicates agree for anonymous claims');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'all four predicates agree for the existing service-role request');
RESET ROLE;
SET LOCAL ROLE postgres;
UPDATE public.profiles SET is_active=false WHERE id='00000000-0000-4000-8000-000000300013';
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300013"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'all four predicates agree after active-profile authority is revoked');
RESET ROLE;
SET LOCAL ROLE postgres;

INSERT INTO expected_srpc_policy VALUES
('file_analyses','file_analyses_file_analysis_owner_select','swiftpress_srpc_rls_3cf9766cbafa',$original$((service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text])) AND (EXISTS ( SELECT 1
   FROM public.order_files file_record
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'registered'::public.storage_scope)))))$original$,'swiftpress_file_analysis_owner'),
('file_analyses','file_analyses_file_analysis_owner_select_colored_walkin_release','swiftpress_srpc_rls_0d5ad68c6440',$original$((service_code = 'colored_print'::text) AND (status = 'completed'::public.analysis_status) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'walk_in_temporary'::public.storage_scope) AND (file_record.order_id IS NOT NULL) AND (file_record.deleted_at IS NULL) AND (file_record.validation_status = 'valid'::public.file_validation_status) AND (submission_record.service_code = 'colored_print'::text) AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND ((submission_record.status = 'converted'::public.submission_status) OR ((submission_record.status = 'payment_pending'::public.submission_status) AND public.swiftpress_colored_walkin_release_analysis_eligible(submission_record.id, submission_record.branch_id, submission_record.guest_session_id, file_record.order_id))) AND (submission_record.configuration_locked_at IS NOT NULL)))))$original$,'swiftpress_file_analysis_owner'),
('file_analyses','file_analyses_file_analysis_owner_select_walk_in','swiftpress_srpc_rls_df5e5a9290ed',$original$((service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text])) AND (EXISTS ( SELECT 1
   FROM (public.order_files file_record
     JOIN public.order_submissions submission_record ON ((submission_record.id = file_record.submission_id)))
  WHERE ((file_record.id = file_analyses.file_id) AND (file_record.storage_scope = 'walk_in_temporary'::public.storage_scope) AND (file_record.order_id IS NULL) AND (file_record.deleted_at IS NULL) AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND (((submission_record.status = 'draft'::public.submission_status) AND (submission_record.configuration_locked_at IS NULL) AND (submission_record.expires_at > clock_timestamp())) OR ((submission_record.status = 'expired'::public.submission_status) AND ((file_analyses.status = 'processing'::public.analysis_status) OR ((file_analyses.status = 'failed'::public.analysis_status) AND (file_analyses.error_code = 'canceled'::text) AND (file_analyses.completed_at IS NOT NULL) AND (file_analyses.worker_id IS NULL) AND (file_analyses.lease_expires_at IS NULL)))))))))$original$,'swiftpress_file_analysis_owner'),
('order_files','order_files_file_analysis_owner_select','swiftpress_srpc_rls_219b0edf4d2b',$original$((storage_scope = 'registered'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.order_type = 'registered'::public.order_type) AND (submission_record.customer_id IS NOT NULL) AND (submission_record.guest_session_id IS NULL)))))$original$,'swiftpress_file_analysis_owner'),
('order_files','order_files_file_analysis_owner_select_colored_walkin_release','swiftpress_srpc_rls_e042f619a4ec',$original$((storage_scope = 'walk_in_temporary'::public.storage_scope) AND (order_id IS NOT NULL) AND (deleted_at IS NULL) AND (validation_status = 'valid'::public.file_validation_status) AND (EXISTS ( SELECT 1
   FROM public.order_submissions submission_record
  WHERE ((submission_record.id = order_files.submission_id) AND (submission_record.service_code = 'colored_print'::text) AND (submission_record.order_type = 'walk_in'::public.order_type) AND (submission_record.customer_id IS NULL) AND (submission_record.guest_session_id IS NOT NULL) AND ((submission_record.status = 'converted'::public.submission_status) OR ((submission_record.status = 'payment_pending'::public.submission_status) AND public.swiftpress_colored_walkin_release_analysis_eligible(submission_record.id, submission_record.branch_id, submission_record.guest_session_id, order_files.order_id))) AND (submission_record.configuration_locked_at IS NOT NULL)))))$original$,'swiftpress_file_analysis_owner'),
('order_files','order_files_file_analysis_owner_select_walk_in','swiftpress_srpc_rls_2e262931482d',$original$((storage_scope = 'walk_in_temporary'::public.storage_scope) AND (EXISTS ( SELECT 1
   FROM public.order_submissions s
  WHERE ((s.id = order_files.submission_id) AND (s.order_type = 'walk_in'::public.order_type) AND (s.customer_id IS NULL) AND (s.guest_session_id IS NOT NULL) AND ((s.expires_at > clock_timestamp()) OR ((s.status = 'expired'::public.submission_status) AND (s.service_code = ANY (ARRAY['bw_print'::text, 'colored_print'::text, 'book_binding'::text]))) OR ((s.service_code = 'colored_print'::text) AND (s.status = 'converted'::public.submission_status) AND (s.configuration_locked_at IS NOT NULL)))))))$original$,'swiftpress_file_analysis_owner');
GRANT SELECT ON expected_srpc_policy,srpc_fixture_files,srpc_fixture_analyses TO swiftpress_file_analysis_owner;
GRANT EXECUTE ON FUNCTION pg_temp.compare_srpc_policy() TO swiftpress_file_analysis_owner;
GRANT USAGE ON SCHEMA extensions TO swiftpress_file_analysis_owner;
SELECT ok((SELECT count(*)=6 AND bool_and(NOT p.prosecdef AND p.provolatile='s'
 AND p.proowner='swiftpress_file_analysis_owner'::regrole AND p.proconfig=ARRAY['search_path=pg_catalog']
 AND NOT has_function_privilege('anon',p.oid,'EXECUTE')
 AND NOT has_function_privilege('authenticated',p.oid,'EXECUTE')
 AND NOT has_function_privilege('service_role',p.oid,'EXECUTE'))
 FROM pg_proc p WHERE p.proname IN (SELECT function_name FROM expected_srpc_policy WHERE owner_name='swiftpress_file_analysis_owner')),
 'six dispatch predicate boundaries retain private invoker authority');
RESET ROLE;
SET LOCAL ROLE swiftpress_file_analysis_owner;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'six original dispatch predicates agree for the service route');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300013"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'six original dispatch predicates agree for the now-inactive owner');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000300014"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'six original dispatch predicates agree for the other active customer');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000399999"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'six original dispatch predicates agree for an unknown subject');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'six original dispatch predicates agree with missing subject');
SELECT set_config('request.jwt.claims','{"role":"anon"}',true);
SELECT ok(pg_temp.compare_srpc_policy(),'six original dispatch predicates agree for anonymous claims');
RESET ROLE;
SET LOCAL ROLE postgres;

SELECT * FROM finish();
ROLLBACK;

