BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
SELECT ok(NOT has_function_privilege('anon','public.get_file_lifecycle_availability(uuid[])','EXECUTE'),'anonymous cannot inspect files');
SELECT ok(NOT has_function_privilege('authenticated','public.get_file_lifecycle_availability(uuid[])','EXECUTE'),'customer and staff cannot bypass original authorization');
SELECT ok(NOT has_function_privilege('authenticated','public.claim_next_file_analysis_lane(text,text,text,integer,integer,integer,integer)','EXECUTE'),'staff and customers cannot claim work');
SELECT ok(has_function_privilege('service_role','public.claim_next_file_analysis_lane(text,text,text,integer,integer,integer,integer)','EXECUTE'),'service can use combined claim');
SELECT ok(NOT (SELECT prosecdef FROM pg_proc WHERE oid='public.claim_next_file_analysis_lane(text,text,text,integer,integer,integer,integer)'::regprocedure),'combined wrapper adds no definer authority');
SELECT ok(EXISTS(SELECT 1 FROM pg_indexes WHERE indexname='backend_p2_processing_lease' AND indexdef LIKE '%lease_expires_at, id%WHERE%processing%worker_id IS NOT NULL%'),'bounded recovery index matches source predicate');
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_file_retention.control WHERE maintenance_enabled OR deletion_enabled),'maintenance and deletion remain disabled');
SELECT set_config('request.jwt.claims','{"role":"authenticated"}',true);
SELECT throws_ok($$SELECT public.get_file_lifecycle_availability(ARRAY[]::uuid[])$$,'42501','Cleanup service required','service request context required even for installer');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT is(public.get_file_lifecycle_availability(ARRAY[]::uuid[]),'[]'::jsonb,'empty bounded availability');
SELECT is(public.get_file_lifecycle_availability(ARRAY['00000000-0000-4000-8000-000000258999'::uuid])->0->>'state','unavailable','unknown file fails closed');
SELECT throws_ok($$SELECT public.get_file_lifecycle_availability(ARRAY[NULL::uuid])$$,'22023','Invalid availability bound','null identity rejected');
SELECT throws_ok($$SELECT public.get_file_lifecycle_availability(array_fill(gen_random_uuid(),ARRAY[26]))$$,'22023','Invalid availability bound','batch over 25 rejected');

-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025801'||n)::uuid,'authenticated','authenticated','backend-258-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000258112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258012"}',true);
CREATE TEMP TABLE backend258_branch(branch uuid);
GRANT SELECT,INSERT ON backend258_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend258_branch SELECT public.create_branch_with_invited_admin('Backend 258 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000258013','Synthetic branch admin','00000000-0000-4000-8000-000000258112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258211',action)
 FROM backend258_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000258013',branch,
 '00000000-0000-4000-8000-000000258112','00000000-0000-4000-8000-000000258212','login') FROM backend258_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000258010','authenticated','authenticated','backend258@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000258010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend258_branch);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,submission_expires_at)
 SELECT '00000000-0000-4000-8000-000000258011',branch,'synthetic-258',now()+interval '1 hour' FROM backend258_branch;
INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,branch_locked_at)
SELECT '00000000-0000-4000-8000-000000258101',branch,'00000000-0000-4000-8000-000000258010',NULL,'book_binding','registered','draft',now() FROM backend258_branch;
INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,branch_locked_at)
SELECT '00000000-0000-4000-8000-000000258102',branch,NULL,'00000000-0000-4000-8000-000000258011','book_binding','walk_in','draft',now() FROM backend258_branch;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status)
VALUES('00000000-0000-4000-8000-000000258201','00000000-0000-4000-8000-000000258101',1,'registered','synthetic.pdf','application/pdf','pdf',100,'order-files','test/258/registered',1,'valid'),
('00000000-0000-4000-8000-000000258202','00000000-0000-4000-8000-000000258102',1,'walk_in_temporary','synthetic.pdf','application/pdf','pdf',100,'order-files','test/258/guest',1,'valid');
INSERT INTO public.file_analyses(file_id,service_code,status,created_at) VALUES
('00000000-0000-4000-8000-000000258201','book_binding','queued',now()),
('00000000-0000-4000-8000-000000258202','book_binding','queued',now()-interval '1 minute');
CREATE TEMP TABLE backend258_claims(label text,payload jsonb);
GRANT SELECT,INSERT ON backend258_claims TO service_role;
SET LOCAL ROLE service_role;
INSERT INTO backend258_claims VALUES('registered',public.claim_next_file_analysis_lane('backend258-a','synthetic','interactive',120,3,10,10485760));
INSERT INTO backend258_claims VALUES('guest',public.claim_next_file_analysis_lane('backend258-b','synthetic','general',120,3,10,10485760));
RESET ROLE;
SELECT is((SELECT payload->>'audience' FROM backend258_claims WHERE label='registered'),'registered','Registered retains priority even over older Guest work');
SELECT is((SELECT payload->>'audience' FROM backend258_claims WHERE label='guest'),'guest','Guest work claimed when Registered empty');
SELECT isnt((SELECT payload->'claim'->>'analysis_id' FROM backend258_claims WHERE label='registered'),(SELECT payload->'claim'->>'analysis_id' FROM backend258_claims WHERE label='guest'),'distinct exclusive ownership');
SELECT is(public.claim_next_file_analysis_lane('backend258-c','synthetic','general',120,3,10,10485760),NULL::jsonb,'live claims cannot be claimed again');
SELECT ok(NOT public.renew_registered_customer_file_analysis_lease((SELECT (payload->'claim'->>'analysis_id')::uuid FROM backend258_claims WHERE label='registered'),'wrong-owner',120),'wrong worker cannot renew');
SELECT is(public.recover_stale_registered_customer_file_analyses(3,25)->>'requeued','0','live leases remain owned');
UPDATE public.file_analyses SET lease_expires_at=clock_timestamp()-interval '1 second' WHERE worker_id IN ('backend258-a','backend258-b');
SELECT is(public.recover_stale_registered_customer_file_analyses(3,25)->>'requeued','2','Registered and Guest crash recovery remains global and eventual');
SELECT is(public.claim_next_file_analysis_lane('backend258-restart','synthetic','general',120,3,10,10485760)->'claim'->>'attempt_count','2','worker restart uses new owned attempt');
SELECT is(public.get_file_lifecycle_availability(ARRAY['00000000-0000-4000-8000-000000258201'::uuid])->0->>'state','available','active lifecycle uses Package 1 authority');
SELECT * FROM finish();
ROLLBACK;
