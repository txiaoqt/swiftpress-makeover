BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT ok(NOT has_schema_privilege('anon','swiftpress_afa_dispatch','USAGE') AND NOT has_schema_privilege('authenticated','swiftpress_afa_dispatch','USAGE') AND NOT has_schema_privilege('service_role','swiftpress_afa_dispatch','USAGE'),'private dispatch schema is absent from application role access');
SELECT ok(NOT has_table_privilege('anon','swiftpress_afa_dispatch.events','SELECT') AND NOT has_table_privilege('authenticated','swiftpress_afa_dispatch.events','SELECT') AND NOT has_table_privilege('service_role','swiftpress_afa_dispatch.events','SELECT'),'no direct dispatch table read grants');
SELECT ok((SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='swiftpress_afa_dispatch.events'::regclass),'private dispatch table forces RLS');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN ('public.prepare_file_analysis_dispatch(uuid,text,integer,integer,integer)'::regprocedure,'public.claim_file_analysis_event(uuid,uuid,text,text,text,integer,integer)'::regprocedure) AND prosecdef AND pg_get_userbyid(proowner)='swiftpress_file_analysis_owner' AND proconfig=ARRAY['search_path=pg_catalog']),2::bigint,'both narrow RPCs have the existing restrictive owner and fixed path');
SELECT ok(NOT has_function_privilege('anon','public.prepare_file_analysis_dispatch(uuid,text,integer,integer,integer)','EXECUTE') AND NOT has_function_privilege('authenticated','public.prepare_file_analysis_dispatch(uuid,text,integer,integer,integer)','EXECUTE'),'browser roles cannot register dispatch');
SELECT ok(NOT has_function_privilege('anon','public.claim_file_analysis_event(uuid,uuid,text,text,text,integer,integer)','EXECUTE') AND NOT has_function_privilege('authenticated','public.claim_file_analysis_event(uuid,uuid,text,text,text,integer,integer)','EXECUTE'),'browser roles cannot claim events');
SELECT ok(has_function_privilege('service_role','public.prepare_file_analysis_dispatch(uuid,text,integer,integer,integer)','EXECUTE') AND has_function_privilege('service_role','public.claim_file_analysis_event(uuid,uuid,text,text,text,integer,integer)','EXECUTE'),'only internal service route is executable');
SELECT is((SELECT md5(prosrc) FROM pg_proc WHERE oid='public.claim_next_registered_customer_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure),'eb12200cf0813b2f18726db76c2b7ce4','Registered legacy claim remains unchanged');
SELECT is((SELECT md5(prosrc) FROM pg_proc WHERE oid='public.claim_next_guest_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure),'365d63b85f9965d8d4fd17b33be653d2','Guest/Manual legacy claim remains unchanged');
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-0000-0000-000000273001','Durable Worker Branch 273','Worker Test Address',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES('00000000-0000-0000-0000-000000273002','authenticated','authenticated','durable-worker-273@example.invalid','',pg_catalog.now(),'{}','{}',pg_catalog.now(),pg_catalog.now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-0000-0000-000000273002','Durable Worker Customer 273','customer',true);

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at,configuration_locked_at) VALUES
('00000000-0000-0000-0000-000000273101','00000000-0000-0000-0000-000000273001','00000000-0000-0000-0000-000000273002','bw_print','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000273102','00000000-0000-0000-0000-000000273001','00000000-0000-0000-0000-000000273002','bw_print','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000273103','00000000-0000-0000-0000-000000273001','00000000-0000-0000-0000-000000273002','book_binding','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000273104','00000000-0000-0000-0000-000000273001','00000000-0000-0000-0000-000000273002','book_binding','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000273105','00000000-0000-0000-0000-000000273001','00000000-0000-0000-0000-000000273002','book_binding','registered','draft',pg_catalog.now(),NULL),
('00000000-0000-0000-0000-000000273106','00000000-0000-0000-0000-000000273001','00000000-0000-0000-0000-000000273002','book_binding','registered','draft',pg_catalog.now(),NULL);

INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status) VALUES
('00000000-0000-0000-0000-000000273201','00000000-0000-0000-0000-000000273101',1,'registered','oldest.pdf','application/pdf','pdf',1000,'order-files','test/273/oldest',1,'valid'),
('00000000-0000-0000-0000-000000273202','00000000-0000-0000-0000-000000273102',1,'registered','second.pdf','application/pdf','pdf',1000,'order-files','test/273/second',1,'valid'),
('00000000-0000-0000-0000-000000273203','00000000-0000-0000-0000-000000273103',1,'registered','single.pdf','application/pdf','pdf',1000,'order-files','test/273/single',1,'valid'),
('00000000-0000-0000-0000-000000273204','00000000-0000-0000-0000-000000273104',1,'registered','canceled.pdf','application/pdf','pdf',1000,'order-files','test/273/canceled',1,'valid'),
('00000000-0000-0000-0000-000000273205','00000000-0000-0000-0000-000000273105',1,'registered','locked.pdf','application/pdf','pdf',1000,'order-files','test/273/locked',1,'valid'),
('00000000-0000-0000-0000-000000273206','00000000-0000-0000-0000-000000273106',1,'registered','retry.pdf','application/pdf','pdf',1000,'order-files','test/273/retry',1,'valid');


CREATE TEMP TABLE dispatch273(label text PRIMARY KEY,value jsonb);
GRANT SELECT,INSERT,UPDATE ON dispatch273 TO service_role;
SELECT is((SELECT count(*) FROM swiftpress_afa_dispatch.events e JOIN public.file_analyses a ON a.id=e.analysis_id JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id::text LIKE '%27310%'),0::bigint,'ordinary uploaded files generate no dispatch record');
UPDATE public.order_files SET page_count=11,size_bytes=12000000 WHERE id IN ('00000000-0000-0000-0000-000000273203','00000000-0000-0000-0000-000000273204');
UPDATE public.order_files SET page_count=11,size_bytes=50000000 WHERE id='00000000-0000-0000-0000-000000273205';
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'request-'||n,public.prepare_file_analysis_dispatch(('00000000-0000-0000-0000-00000027320'||n)::uuid,'dispatch-test',3,10,10485760) FROM generate_series(1,6)n;
INSERT INTO dispatch273 SELECT 'repeat',public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273201','dispatch-test',3,10,10485760);
RESET ROLE;
SELECT is((SELECT count(*) FROM dispatch273 WHERE label LIKE 'request-%' AND value->>'state'='queued'),6::bigint,'all six authorized requests are durably queued');
SELECT is((SELECT value FROM dispatch273 WHERE label='request-1'),(SELECT value FROM dispatch273 WHERE label='repeat'),'repeated request reuses the same analysis and dispatch identities');
SELECT is((SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id::text LIKE '%27310%' AND a.status='processing'),0::bigint,'registration alone does not start processing');
SET LOCAL ROLE service_role;
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-1'),gen_random_uuid(),'worker-1','dispatch-test','general',120,3)->>'state','invalid','unknown notification cannot authorize work');
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-1'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='request-1'),'worker-1','wrong-engine','general',120,3)->>'state','invalid','incorrect engine cannot claim');
SELECT throws_ok($$SELECT public.claim_file_analysis_event(NULL,NULL,'','dispatch-test','general',120,3)$$,'22023',NULL,'invalid worker/input fails closed');
INSERT INTO dispatch273 SELECT 'claim-'||n,public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,'worker-'||n,'dispatch-test','general',120,3) FROM generate_series(1,5)n JOIN dispatch273 ON label='request-'||n;
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-1'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='request-1'),'duplicate-owner','dispatch-test','general',120,3)->>'state','parked','duplicate notification cannot create second owner');
INSERT INTO dispatch273 SELECT 'processing',public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273201','dispatch-test',3,10,10485760);
RESET ROLE;
SELECT is((SELECT count(*) FROM dispatch273 WHERE label LIKE 'claim-%' AND value->>'state'='claimed'),5::bigint,'five independent submissions obtain five claims');
SELECT is((SELECT count(DISTINCT a.worker_id) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id::text LIKE '%27310%' AND a.status='processing'),5::bigint,'five distinct database worker identities');
SELECT is((SELECT value->>'state' FROM dispatch273 WHERE label='processing'),'processing','return during live processing reconciles ownership');
SELECT is((SELECT value->'lanes' FROM dispatch273 WHERE label='processing'),'[]'::jsonb,'processing request produces no redispatch routes');
SELECT is((SELECT attempt_count FROM public.file_analyses WHERE id=(SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-1')),1,'duplicate delivery does not increase attempt count');
SELECT ok((SELECT bool_and(value->'lanes'='["general"]'::jsonb) FROM dispatch273 WHERE label LIKE 'request-%'),'small and heavy files use the same General queue');
SELECT is((SELECT size_bytes FROM public.order_files WHERE id='00000000-0000-0000-0000-000000273205'),50000000::bigint,'exact uploaded-source ceiling is included in successful General claims');
UPDATE public.order_files SET size_bytes=50000001 WHERE id='00000000-0000-0000-0000-000000273206';
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273206','dispatch-test',3,10,10485760)$$,'P0002',NULL,'source size 50000001 is rejected at dispatch admission');
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-6'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='request-6'),'oversize-worker','dispatch-test','general',120,3)->>'state','invalid','previous notification cannot bypass authoritative source-size ceiling');
RESET ROLE;
UPDATE public.order_files SET size_bytes=50000000 WHERE id='00000000-0000-0000-0000-000000273206';
-- A new file in the first submission must still wait for its sibling.
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-0000-0000-000000273207','00000000-0000-0000-0000-000000273101',2,'registered','sibling.pdf','application/pdf','pdf',1000,'order-files','test/273/sibling',1,'valid');
UPDATE public.order_files SET page_count=11 WHERE id='00000000-0000-0000-0000-000000273206';
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'sibling',public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273207','dispatch-test',3,10,10485760);
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='sibling'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='sibling'),'sibling-worker','dispatch-test','general',120,3)->>'state','parked','submission-level concurrency restriction remains enforced');
INSERT INTO dispatch273 SELECT 'heavy',public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273206','dispatch-test',3,10,10485760);
SELECT is((SELECT value->'lanes' FROM dispatch273 WHERE label='heavy'),'["general"]'::jsonb,'all documents route to the General pool');
SELECT throws_ok(format('SELECT public.claim_file_analysis_event(%L::uuid,%L::uuid,%L,%L,%L,120,3)',
 (SELECT value->>'analysis_id' FROM dispatch273 WHERE label='heavy'),
 (SELECT value->>'event_id' FROM dispatch273 WHERE label='heavy'),'wrong-lane','dispatch-test','interactive'),
 '22023',NULL,'candidate exact claims reject the inactive Interactive lane');
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='heavy'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='heavy'),'general-worker','dispatch-test','general',120,3)->>'state','claimed','General can claim the same exact large document');
RESET ROLE;
UPDATE public.file_analyses SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE id=(SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-1');
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'recovered',public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273201','dispatch-test',3,10,10485760);
RESET ROLE;
SELECT is((SELECT value->>'state' FROM dispatch273 WHERE label='recovered'),'queued','explicit request recovers the exact expired lease');
SELECT is((SELECT value->>'analysis_id' FROM dispatch273 WHERE label='recovered'),(SELECT value->>'analysis_id' FROM dispatch273 WHERE label='request-1'),'stale recovery preserves original identity');
SELECT is((SELECT value->>'event_id' FROM dispatch273 WHERE label='recovered'),(SELECT value->>'event_id' FROM dispatch273 WHERE label='request-1'),'stale recovery preserves dispatch identity');
SELECT is((SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id::text LIKE '%27310%' AND a.status='processing'),5::bigint,'targeted recovery leaves other five processing analyses untouched');
UPDATE public.file_analyses SET status='processing',worker_id='exhausted',lease_expires_at=clock_timestamp()-interval '1 second',attempt_count=3 WHERE id=(SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='recovered');
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'exhausted',public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273201','dispatch-test',3,10,10485760);
RESET ROLE;
SELECT is((SELECT value->>'state' FROM dispatch273 WHERE label='exhausted'),'failed','maximum attempt recovery retires rather than resets');
SELECT is((SELECT value->'lanes' FROM dispatch273 WHERE label='exhausted'),'[]'::jsonb,'failed analysis is not redispatched');
UPDATE public.order_submissions SET status='expired' WHERE id='00000000-0000-0000-0000-000000273102';
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273202','dispatch-test',3,10,10485760)$$,'P0002',NULL,'canceled/expired submission cannot redispatch');
SELECT throws_ok($$SELECT public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000999999','dispatch-test',3,10,10485760)$$,'P0002',NULL,'unknown/unvalidated file cannot dispatch');
RESET ROLE;
SELECT is((SELECT count(*) FROM pg_auth_members WHERE roleid='swiftpress_file_analysis_owner'::regrole AND (inherit_option OR set_option)),0::bigint,'no unsafe owner authority persists');
SELECT ok(NOT has_schema_privilege('swiftpress_file_analysis_owner','public','CREATE'),'no persistent public CREATE authority');
-- Use the same guarded invitation/setup/signout/login sequence as permanent Test 247.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000273004','authenticated','authenticated','dispatch-super-273@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-0000-0000-000000273003','authenticated','authenticated','dispatch-staff-273@example.invalid','',now(),
'{"swiftpress_staff_invitation_generation":"00000000-0000-0000-0000-000000273503"}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active)
VALUES('00000000-0000-0000-0000-000000273004','Dispatch fixture Super','super_admin',true);
CREATE TEMP TABLE dispatch_onboarding273(id uuid);
GRANT SELECT,INSERT ON dispatch_onboarding273 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000273004"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO dispatch_onboarding273 SELECT public.create_branch_with_invited_admin('Dispatch onboarding 273','Local test',
'00000000-0000-0000-0000-000000273003','Dispatch Test Staff','00000000-0000-0000-0000-000000273503');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$UPDATE public.branches SET is_active=true WHERE id=(SELECT id FROM dispatch_onboarding273)$$,'42501',NULL::text,'API role has no direct branch activation authority');
RESET ROLE;
SELECT throws_ok($$UPDATE public.branches SET is_active=true WHERE id=(SELECT id FROM dispatch_onboarding273)$$,'55000',NULL::text,'privileged fixture writer still cannot bypass initial activation guard');
SET LOCAL ROLE service_role;
DO $onboarding$
DECLARE event text;
BEGIN
 FOREACH event IN ARRAY ARRAY['accepted','check_setup','setup','check_finish','signout','login'] LOOP
  PERFORM public.swiftpress_record_staff_onboarding('00000000-0000-0000-0000-000000273003',
   (SELECT id FROM dispatch_onboarding273),'00000000-0000-0000-0000-000000273503',
   CASE WHEN event='login' THEN '00000000-0000-0000-0000-000000273603'::uuid ELSE '00000000-0000-0000-0000-000000273703'::uuid END,event);
 END LOOP;
END $onboarding$;
RESET ROLE;
SELECT ok((SELECT is_active AND staff_onboarding->>'state'='completed' FROM public.branches WHERE id=(SELECT id FROM dispatch_onboarding273)),'guarded onboarding completes with distinct subsequent login session');
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id=(SELECT id FROM dispatch_onboarding273);
-- Synthetic Guest fixtures exercise the existing queue/claim boundary directly;
-- token/session creation has its own immutable permanent tests.
DO $guest$
DECLARE gid uuid:=gen_random_uuid(); sid uuid:=gen_random_uuid(); fid uuid:=gen_random_uuid();
BEGIN
 INSERT INTO public.guest_sessions(id,branch_id,access_token_hash)
 VALUES(gid,(SELECT id FROM dispatch_onboarding273),extensions.crypt('dispatch-fixture',extensions.gen_salt('bf',4)));
 INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,branch_locked_at,expires_at)
 VALUES(sid,(SELECT id FROM dispatch_onboarding273),gid,'book_binding','walk_in','draft',clock_timestamp(),clock_timestamp()+interval '30 minutes');
 INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
 VALUES(fid,sid,1,'walk_in_temporary','guest-dispatch.pdf','application/pdf','pdf',1000,repeat('a',64),repeat('a',64),'order-files','walk-in/'||gid||'/'||sid||'/1',1,'valid');
 INSERT INTO dispatch273 VALUES('guest-request',public.prepare_file_analysis_dispatch(fid,'dispatch-test',3,10,10485760));
END $guest$;
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'guest-claim',public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,'guest-worker','dispatch-test','general',120,3) FROM dispatch273 WHERE label='guest-request';
RESET ROLE;
SELECT is((SELECT value->>'state' FROM dispatch273 WHERE label='guest-claim'),'claimed','existing Guest authorization supports exact claims');
SELECT is((SELECT value->>'audience' FROM dispatch273 WHERE label='guest-claim'),'guest','Guest completion/release route is authoritative');
SELECT is((SELECT value->'claim'->>'file_id' FROM dispatch273 WHERE label='guest-claim'),(SELECT value->>'file_id' FROM dispatch273 WHERE label='guest-request'),'Guest claim keeps the precise file identity');
CREATE TEMP TABLE dispatch_manual273(id uuid);
GRANT SELECT,INSERT ON dispatch_manual273 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000273003"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO dispatch_manual273 SELECT public.create_manual_order_submission('book_binding',gen_random_uuid());
RESET ROLE;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-0000-0000-000000273208',(SELECT id FROM dispatch_manual273),1,'walk_in_temporary','manual-dispatch.pdf','application/pdf','pdf',1000,repeat('a',64),repeat('a',64),'order-files','test/273/manual.pdf',1,'valid');
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-0000-0000-000000273003"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.request_manual_file_analysis((SELECT id FROM dispatch_manual273))->>'queued_files','1','existing assigned-staff Manual request admits exactly one file');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'manual-request',public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273208','dispatch-test',3,10,10485760);
INSERT INTO dispatch273 SELECT 'manual-claim',public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,'manual-worker','dispatch-test','general',120,3) FROM dispatch273 WHERE label='manual-request';
RESET ROLE;
SELECT is((SELECT value->>'state' FROM dispatch273 WHERE label='manual-claim'),'claimed','Manual continues through the existing protected Guest adapter');
SELECT is((SELECT value->>'audience' FROM dispatch273 WHERE label='manual-claim'),'guest','Manual retains the original completion/release route');
SELECT is((SELECT count(*) FROM public.file_analyses WHERE file_id='00000000-0000-0000-0000-000000273208'),1::bigint,'Manual dispatch does not duplicate the admitted analysis');
-- Check original ownership/recovery contracts on both Guest-backed routes.
SET LOCAL ROLE service_role;
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='guest-request'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='guest-request'),'guest-duplicate','dispatch-test','general',120,3)->>'state','parked','Guest duplicate cannot replace the current owner');
SELECT ok(NOT public.renew_registered_customer_file_analysis_lease((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='guest-request'),'guest-duplicate',120),'Guest non-owner cannot renew original lease');
SELECT ok(NOT public.renew_registered_customer_file_analysis_lease((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='manual-request'),'manual-duplicate',120),'Manual non-owner cannot renew original lease');
SELECT throws_ok(format('SELECT public.complete_registered_customer_file_analysis_attempt(%L::uuid,%L,1,%L::jsonb,%L::jsonb)',(SELECT value->>'analysis_id' FROM dispatch273 WHERE label='request-2'),'worker-2','{}','[]'),'P0002',NULL::text,'expired submission cannot complete an exact claimed analysis');
RESET ROLE;
UPDATE public.file_analyses SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE id IN (SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label IN ('guest-request','manual-request'));
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'guest-return',public.prepare_file_analysis_dispatch((value->>'file_id')::uuid,'dispatch-test',3,10,10485760) FROM dispatch273 WHERE label='guest-request';
INSERT INTO dispatch273 SELECT 'manual-return',public.prepare_file_analysis_dispatch((value->>'file_id')::uuid,'dispatch-test',3,10,10485760) FROM dispatch273 WHERE label='manual-request';
RESET ROLE;
SELECT is((SELECT value->>'state' FROM dispatch273 WHERE label='guest-return'),'queued','Guest return recovers the precise expired lease');
SELECT is((SELECT value->>'state' FROM dispatch273 WHERE label='manual-return'),'queued','Manual return recovers the precise expired lease');
SELECT is((SELECT value->>'analysis_id' FROM dispatch273 WHERE label='guest-return'),(SELECT value->>'analysis_id' FROM dispatch273 WHERE label='guest-request'),'Guest recovery preserves original analysis identity');
SELECT is((SELECT value->>'analysis_id' FROM dispatch273 WHERE label='manual-return'),(SELECT value->>'analysis_id' FROM dispatch273 WHERE label='manual-request'),'Manual recovery preserves original analysis identity');
SELECT is((SELECT value->>'event_id' FROM dispatch273 WHERE label='guest-return'),(SELECT value->>'event_id' FROM dispatch273 WHERE label='guest-request'),'Guest recovery preserves event identity');
SELECT is((SELECT value->>'event_id' FROM dispatch273 WHERE label='manual-return'),(SELECT value->>'event_id' FROM dispatch273 WHERE label='manual-request'),'Manual recovery preserves event identity');
-- Submission continuation wakes only admitted, eligible siblings after a
-- verified transition, never from an arbitrary/processing/failed predecessor.
SELECT ok(NOT has_function_privilege('anon','public.continue_file_analysis_dispatch(uuid,uuid,text,integer)','EXECUTE') AND NOT has_function_privilege('authenticated','public.continue_file_analysis_dispatch(uuid,uuid,text,integer)','EXECUTE'),'continuation is service-role only');
SELECT ok(has_function_privilege('service_role','public.continue_file_analysis_dispatch(uuid,uuid,text,integer)','EXECUTE'),'service workers can continue an exact event');
SELECT ok((SELECT prosecdef AND pg_get_userbyid(proowner)='swiftpress_file_analysis_owner' AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.continue_file_analysis_dispatch(uuid,uuid,text,integer)'::regprocedure),'continuation keeps the restrictive owner and fixed search path');
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,branch_locked_at)
SELECT ('00000000-0000-0000-0000-0000002731'||n)::uuid,'00000000-0000-0000-0000-000000273001','00000000-0000-0000-0000-000000273002','book_binding','registered','draft',clock_timestamp() FROM unnest(ARRAY['09','10']) n;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT ('00000000-0000-0000-0000-0000002732'||lpad(n::text,2,'0'))::uuid,
CASE WHEN n<=11 THEN '00000000-0000-0000-0000-000000273109'::uuid ELSE '00000000-0000-0000-0000-000000273110'::uuid END,
CASE WHEN n<=11 THEN n-8 ELSE n-11 END,'registered','continuation.pdf','application/pdf','pdf',1000,repeat('a',64),repeat('a',64),'order-files','test/273/continuation-'||n,1,'valid' FROM generate_series(9,13) n;
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'chain-'||n,public.prepare_file_analysis_dispatch(('00000000-0000-0000-0000-0000002732'||lpad(n::text,2,'0'))::uuid,'dispatch-test',3,10,10485760) FROM generate_series(9,13) n;
SELECT is((SELECT value->'lanes' FROM dispatch273 WHERE label='chain-9'),'["general"]'::jsonb,'first eligible sibling notifies immediately');
SELECT is((SELECT value->'lanes' FROM dispatch273 WHERE label='chain-10'),'[]'::jsonb,'second sibling is durably queued without broker notification');
SELECT is((SELECT value->'lanes' FROM dispatch273 WHERE label='chain-11'),'[]'::jsonb,'third sibling is durably queued without broker notification');
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='chain-10'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='chain-10'),'early-sibling','dispatch-test','general',120,3)->>'state','parked','early sibling notification parks without claiming');
INSERT INTO dispatch273 SELECT 'chain-claim-9',public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,'chain-worker-9','dispatch-test','general',120,3) FROM dispatch273 WHERE label='chain-9';
SELECT is(public.continue_file_analysis_dispatch((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='chain-9'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='chain-9'),'dispatch-test',3),NULL::jsonb,'active predecessor cannot signal continuation');
SELECT is(public.continue_file_analysis_dispatch((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='chain-9'),gen_random_uuid(),'dispatch-test',3),NULL::jsonb,'unknown event cannot continue work');
SELECT is(public.claim_file_analysis_event((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='chain-10'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='chain-10'),'blocked-sibling','dispatch-test','general',120,3)->>'state','parked','processing sibling does not consume broker retries');
DO $chain$
DECLARE n integer; request jsonb; successor jsonb; repeated jsonb; claimed jsonb;
BEGIN
 FOR n IN 9..11 LOOP
  SELECT value INTO request FROM dispatch273 WHERE label='chain-'||n;
  IF n>9 THEN
   claimed:=public.claim_file_analysis_event((request->>'analysis_id')::uuid,(request->>'event_id')::uuid,'chain-worker-'||n,'dispatch-test','general',120,3);
   INSERT INTO dispatch273 VALUES('chain-claim-'||n,claimed);
  END IF;
  PERFORM public.complete_registered_customer_file_analysis_attempt((request->>'analysis_id')::uuid,'chain-worker-'||n,1,'{"processor":"book_binding","result":"canonical_pdf_page_count"}','[]');
  successor:=public.continue_file_analysis_dispatch((request->>'analysis_id')::uuid,(request->>'event_id')::uuid,'dispatch-test',3);
  repeated:=public.continue_file_analysis_dispatch((request->>'analysis_id')::uuid,(request->>'event_id')::uuid,'dispatch-test',3);
  INSERT INTO dispatch273 VALUES('chain-next-'||n,coalesce(successor,'null'::jsonb));
  INSERT INTO dispatch273 VALUES('chain-repeat-'||n,coalesce(repeated,'null'::jsonb));
 END LOOP;
END $chain$;
RESET ROLE;
SELECT is((SELECT value->>'analysis_id' FROM dispatch273 WHERE label='chain-next-9'),(SELECT value->>'analysis_id' FROM dispatch273 WHERE label='chain-10'),'completion wakes the second exact sibling');
SELECT is((SELECT value->>'analysis_id' FROM dispatch273 WHERE label='chain-next-10'),(SELECT value->>'analysis_id' FROM dispatch273 WHERE label='chain-11'),'second completion wakes the third exact sibling');
SELECT is((SELECT value FROM dispatch273 WHERE label='chain-next-9'),(SELECT value FROM dispatch273 WHERE label='chain-repeat-9'),'duplicate completion signals preserve successor/event identity');
SELECT is((SELECT value FROM dispatch273 WHERE label='chain-next-11'),'null'::jsonb,'last completion does not discover unrelated work');
SELECT is((SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id='00000000-0000-0000-0000-000000273109' AND a.status='completed' AND a.attempt_count=1),3::bigint,'all three siblings complete exactly once under original completion RPC');
SET LOCAL ROLE service_role;
INSERT INTO dispatch273 SELECT 'failure-claim',public.claim_file_analysis_event((value->>'analysis_id')::uuid,(value->>'event_id')::uuid,'chain-failure','dispatch-test','general',120,3) FROM dispatch273 WHERE label='chain-12';
SELECT public.fail_registered_customer_file_analysis_attempt((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='chain-12'),'chain-failure','deterministic_failure','safe test failure');
SELECT is(public.continue_file_analysis_dispatch((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='chain-12'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='chain-12'),'dispatch-test',3),NULL::jsonb,'failed predecessor does not wake a sibling');
SELECT is(public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273213','dispatch-test',3,10,10485760)->'lanes','[]'::jsonb,'failed submission sibling remains blocked during return reconciliation');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT is(public.continue_file_analysis_dispatch((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-2'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='request-2'),'dispatch-test',3),NULL::jsonb,'expired predecessor cannot continue work');
SELECT is(public.continue_file_analysis_dispatch((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='request-1'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='request-1'),'dispatch-test',3),NULL::jsonb,'exhausted predecessor cannot continue work');
SELECT is(public.continue_file_analysis_dispatch((SELECT (value->>'analysis_id')::uuid FROM dispatch273 WHERE label='chain-13'),(SELECT (value->>'event_id')::uuid FROM dispatch273 WHERE label='chain-13'),'dispatch-test',3),NULL::jsonb,'never-claimed queued analysis cannot forge a release signal');
RESET ROLE;
SELECT ok(NOT has_function_privilege('service_role','swiftpress_afa_dispatch.ready_analysis(uuid,text,integer)','EXECUTE') AND NOT has_function_privilege('authenticated','swiftpress_afa_dispatch.eligible_guest(uuid,integer)','EXECUTE'),'private submission selectors cannot be called by application roles');
-- Removed files are outside original General eligibility. Keep their active
-- processing lock protection, but a terminal tombstone must not block the
-- customer's remaining current files after an authorized removal/reconciliation.
UPDATE public.order_files SET deleted_at=clock_timestamp(),deletion_reason='customer_removed_before_proceed',retention_delete_at=NULL WHERE id='00000000-0000-0000-0000-000000273212';
SET LOCAL ROLE service_role;
SELECT is(public.prepare_file_analysis_dispatch('00000000-0000-0000-0000-000000273213','dispatch-test',3,10,10485760)->'lanes','["general"]'::jsonb,'removed terminal file does not block eligible current sibling');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
