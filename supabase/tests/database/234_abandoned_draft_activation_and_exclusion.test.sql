-- ISOLATED ONLY. Requires separate approval of the migration AND this temporary
-- fixture authority. PGOPTIONS=-c swiftpress.cp03a_isolated_tests=on is an
-- explicit operator opt-in after independently verifying the disposable target.
-- No Storage writes/deletes. Synthetic resolved ledger entries test metadata
-- predicates ONLY and are not evidence of physical byte-write finality.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Explicit disposable test opt-in required'; END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(24);
CREATE TEMP TABLE cp234_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF EXISTS(SELECT 1 FROM cp234_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Unexpected test membership baseline'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
-- The membership table above materializes this backend's temporary schema.
-- pg_temp is a lookup alias, not the catalog name accepted by GRANT ON SCHEMA.
-- CREATE is needed only for the restricted-owner test helper; all rolls back.
DO $fixture_temp_schema$
DECLARE v_schema name;
BEGIN
 SELECT nspname INTO STRICT v_schema FROM pg_catalog.pg_namespace
  WHERE oid=pg_catalog.pg_my_temp_schema();
 EXECUTE pg_catalog.format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',v_schema);
END $fixture_temp_schema$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION pg_temp.cp234_fixture(p_action text,p_submission uuid DEFAULT NULL,p_file uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v jsonb; f record;
BEGIN
 IF p_submission IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.order_submissions
  WHERE id=p_submission AND customer_id='00000000-0000-4000-8000-000000234010') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Synthetic fixture required'; END IF;
 IF p_action IN ('enable','disable','config') THEN
  IF p_action<>'config' THEN UPDATE swiftpress_abandoned_drafts.coordinator
   SET lifecycle_enabled=(p_action='enable'),eligibility_enabled=false,deletion_enabled=false,schedule_enabled=false WHERE singleton; END IF;
  SELECT to_jsonb(c) INTO v FROM swiftpress_abandoned_drafts.coordinator c WHERE singleton;
 ELSIF p_action='session' THEN SELECT to_jsonb(s) INTO v FROM swiftpress_abandoned_drafts.sessions s WHERE submission_id=p_submission;
 ELSIF p_action='age' THEN
  UPDATE swiftpress_abandoned_drafts.sessions SET automatic_armed=true,disconnect_after=clock_timestamp()-interval '16 minutes' WHERE submission_id=p_submission;
  UPDATE swiftpress_abandoned_drafts.participants SET expires_at=clock_timestamp()-interval '16 minutes' WHERE submission_id=p_submission;
 ELSIF p_action='live' THEN
  UPDATE swiftpress_abandoned_drafts.participants SET expires_at=clock_timestamp()+interval '15 minutes' WHERE submission_id=p_submission;
 ELSIF p_action='preview_uncertain' THEN
  SELECT id,file_sequence INTO f FROM public.order_files WHERE id=p_file AND submission_id=p_submission;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Synthetic file required'; END IF;
  INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer)
  VALUES(p_submission,f.id,f.file_sequence,'order-files','validation-previews/registered/'||p_submission::text||'/'||f.id::text||'.pdf','validator');
 ELSIF p_action IN ('resolved','uncertain') THEN
  SELECT original_bucket,original_object_path INTO f FROM public.order_files WHERE id=p_file AND submission_id=p_submission;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Synthetic file required'; END IF;
  INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,bucket,object_path,writer,state,
   admission_closed_at,finality_verified_at,finality_reference)
  VALUES(p_submission,f.original_bucket,f.original_object_path,'registered_direct',p_action,
   CASE WHEN p_action='resolved' THEN clock_timestamp() END,
   CASE WHEN p_action='resolved' THEN clock_timestamp() END,
   CASE WHEN p_action='resolved' THEN 'SYNTHETIC PREDICATE FIXTURE; NO PHYSICAL PROOF' END);
 ELSE RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Unknown fixture action'; END IF;
 RETURN coalesce(v,'{}'::jsonb);
END $f$;
REVOKE ALL ON FUNCTION pg_temp.cp234_fixture(text,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION pg_temp.cp234_fixture(text,uuid,uuid) TO postgres;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000234001','CP234 isolated','Synthetic',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000234010','authenticated','authenticated','cp234@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000234010','Synthetic CP234','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000234101','00000000-0000-4000-8000-000000234001','00000000-0000-4000-8000-000000234010','bw_print','registered','draft');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000234010"}',true);
CREATE TEMP TABLE cp234_created(kind text,id uuid);
GRANT INSERT,SELECT ON cp234_created TO authenticated;
SET LOCAL ROLE authenticated;
INSERT INTO cp234_created VALUES('legacy',public.create_registered_customer_submission('00000000-0000-4000-8000-000000234001','bw_print'));
INSERT INTO cp234_created VALUES('wrapper',public.create_registered_customer_ordering_session('00000000-0000-4000-8000-000000234001','bw_print'));
RESET ROLE;
-- 1-4: both entry points, disabled defaults and membership restoration.
SELECT ok(pg_temp.cp234_fixture('session',id)->>'submission_id'=id::text,'legacy RPC atomically initializes a session') FROM cp234_created WHERE kind='legacy';
SELECT ok(pg_temp.cp234_fixture('session',id)->>'submission_id'=id::text,'wrapper shares the same INSERT initialization') FROM cp234_created WHERE kind='wrapper';
SELECT is(pg_temp.cp234_fixture('config')->>'lifecycle_enabled','false','automatic maintenance defaults off');
SELECT is((SELECT count(*) FROM ((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp234_members)
 UNION ALL (SELECT * FROM cp234_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)) d),0::bigint,'temporary test membership restored exactly');
SELECT pg_temp.cp234_fixture('age','00000000-0000-4000-8000-000000234101');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.coordinate_abandoned_draft_cleanup(10,10),'{"protocol":1,"ready":false}'::jsonb,'disabled run cannot dispatch');
RESET ROLE;
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000234101'),'draft','disabled run cannot expire an overdue draft');
SELECT pg_temp.cp234_fixture('enable');
SET LOCAL ROLE service_role;
SELECT is(public.coordinate_abandoned_draft_cleanup(10,10),'{"protocol":1,"ready":false}'::jsonb,'maintenance activation does not enable physical dispatch');
RESET ROLE;
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000234101'),'expired','enabled maintenance expires eligible disconnected draft');
SELECT is(pg_temp.cp234_fixture('config')->>'deletion_enabled','false','physical deletion remains independently off');
SELECT pg_temp.cp234_fixture('disable');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000234010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.cancel_registered_draft_for_exit((SELECT id FROM cp234_created WHERE kind='legacy')),'accepted','explicit LEAVE still works with maintenance off');
SELECT is(public.cancel_registered_customer_drafts_for_logout(10)->>'accepted','1','explicit logout still works with maintenance off');
SELECT throws_ok($$SELECT public.create_registered_customer_submission(NULL,'bw_print')$$,'22004',NULL,'invalid branch rejected by unchanged creation contract');
SELECT throws_ok($$SELECT public.create_registered_customer_submission('00000000-0000-4000-8000-000000234001','unknown_cp234')$$,'P0002',NULL,'invalid service rejected by unchanged creation contract');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.create_registered_customer_submission('00000000-0000-4000-8000-000000234001','bw_print')$$,'42501',NULL,'anonymous legacy creation remains denied');
RESET ROLE;

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234001','00000000-0000-4000-8000-000000234010','bw_print','registered','draft');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
 VALUES('00000000-0000-4000-8000-000000234201','00000000-0000-4000-8000-000000234102',1,'registered','synthetic.pdf','application/pdf','pdf',1,'order-files','registered/00000000-0000-4000-8000-000000234010/00000000-0000-4000-8000-000000234102/1'),
 ('00000000-0000-4000-8000-000000234202','00000000-0000-4000-8000-000000234102',2,'registered','synthetic.pdf','application/pdf','pdf',1,'order-files','registered/00000000-0000-4000-8000-000000234010/00000000-0000-4000-8000-000000234102/2');
SELECT pg_temp.cp234_fixture('resolved','00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234201');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT ok(NOT public.has_unresolved_draft_writes('00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234201'),'active session alone does not override file-specific synthetic finality');
SELECT ok(public.has_unresolved_draft_writes('00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234202'),'missing legacy ledger evidence fails closed');
RESET ROLE;
SELECT pg_temp.cp234_fixture('uncertain','00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234202');
SET LOCAL ROLE service_role;
SELECT ok(public.has_unresolved_draft_writes('00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234202'),'unresolved exact file is excluded');
SELECT ok(NOT public.has_unresolved_draft_writes('00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234201'),'another file uncertainty does not contaminate resolved file');
RESET ROLE;
SELECT pg_temp.cp234_fixture('preview_uncertain','00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234201');
SET LOCAL ROLE service_role;
SELECT ok(public.has_unresolved_draft_writes('00000000-0000-4000-8000-000000234102','00000000-0000-4000-8000-000000234201'),'in-flight preview blocks removal before preview registration');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$UPDATE swiftpress_abandoned_drafts.coordinator SET lifecycle_enabled=true$$,'42501',NULL,'ordinary callers cannot activate maintenance');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000234999"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.open_registered_draft_session('00000000-0000-4000-8000-000000234102')$$,'42501',NULL,'foreign/inactive identity cannot manage another customer session');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000234010"}',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status)
 VALUES('00000000-0000-4000-8000-000000234103','00000000-0000-4000-8000-000000234001','00000000-0000-4000-8000-000000234010','bw_print','registered','draft');
SET LOCAL ROLE authenticated;
SELECT public.registered_draft_participation('00000000-0000-4000-8000-000000234103','00000000-0000-4000-8000-000000234301',NULL,'join');
SELECT public.registered_draft_participation('00000000-0000-4000-8000-000000234103','00000000-0000-4000-8000-000000234302',NULL,'join');
SELECT throws_ok($$SELECT public.registered_draft_participation('00000000-0000-4000-8000-000000234103','00000000-0000-4000-8000-000000234301','00000000-0000-4000-8000-000000234999','close')$$,'PT409','Stale participation','stale close cannot change newer participation');
RESET ROLE;
SELECT pg_temp.cp234_fixture('age','00000000-0000-4000-8000-000000234103');
SELECT pg_temp.cp234_fixture('live','00000000-0000-4000-8000-000000234103');
SELECT pg_temp.cp234_fixture('enable');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.coordinate_abandoned_draft_cleanup(10,10);
RESET ROLE;
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000234103'),'draft','recheck preserves live tabs even with a stale discovery deadline');
SELECT pg_temp.cp234_fixture('age','00000000-0000-4000-8000-000000234103');
SET LOCAL ROLE service_role;
SELECT public.coordinate_abandoned_draft_cleanup(10,10);
RESET ROLE;
SELECT is((SELECT status::text FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000234103'),'expired','fallback works when every participant grace has elapsed');
SELECT * FROM finish();
ROLLBACK;
