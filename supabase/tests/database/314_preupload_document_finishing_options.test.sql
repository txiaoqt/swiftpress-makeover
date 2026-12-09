-- Synthetic isolated Guest and Manual compatibility audit; no physical writes/deletes.
BEGIN; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000031401'||n)::uuid,'authenticated','authenticated','backend-314-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000314112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000314012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314012"}',true);
CREATE TEMP TABLE backend314_branch(branch uuid);
GRANT SELECT,INSERT ON backend314_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend314_branch SELECT public.create_branch_with_invited_admin('Backend 314 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000314013','Synthetic branch admin','00000000-0000-4000-8000-000000314112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000314013',branch,
 '00000000-0000-4000-8000-000000314112','00000000-0000-4000-8000-000000314211',action)
 FROM backend314_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000314013',branch,
 '00000000-0000-4000-8000-000000314112','00000000-0000-4000-8000-000000314212','login') FROM backend314_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000314010','authenticated','authenticated','backend314@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000314010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend314_branch);


CREATE TEMP TABLE prefs314_ids(kind text,service text,id uuid);
CREATE TEMP TABLE prefs314_guest(session_id uuid,access_token text,expires_at timestamptz);
GRANT SELECT,INSERT ON prefs314_ids,prefs314_guest TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO prefs314_guest SELECT * FROM public.create_guest_session((SELECT branch FROM backend314_branch));
INSERT INTO prefs314_ids SELECT 'guest',s,public.create_guest_submission(session_id,access_token,s) FROM prefs314_guest CROSS JOIN unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs314_ids SELECT 'registered',s,public.create_registered_customer_submission((SELECT branch FROM backend314_branch),s) FROM unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000314013','session_id','00000000-0000-4000-8000-000000314212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000314013'))::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs314_ids SELECT 'manual',s,public.create_manual_order_submission(s,gen_random_uuid()) FROM unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;

-- These freshly-created drafts deliberately have no files and no completed AFA.
SELECT is((SELECT count(*) FROM public.order_files f JOIN prefs314_ids i ON i.id=f.submission_id),0::bigint,'No files exist in the fixture');
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_manual_document_finishing_options(id)->'finishing_availability'),6,'Manual finishing loads with no upload: '||service) FROM prefs314_ids WHERE kind='manual' AND service<>'book_binding';
SELECT throws_ok(format('SELECT public.get_manual_document_finishing_options(%L)',id),'P0002',NULL,'Manual Book Binding does not invent finishing') FROM prefs314_ids WHERE kind='manual' AND service='book_binding';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_registered_customer_document_finishing_options(id)->'finishing_availability'),6,'Registered finishing loads before branch lock/upload: '||service) FROM prefs314_ids WHERE kind='registered' AND service<>'book_binding';
SELECT is((public.get_registered_customer_document_finishing_options(id)->>'branch_id')::uuid,(SELECT branch FROM backend314_branch),'Registered response identifies current branch') FROM prefs314_ids WHERE kind='registered' AND service<>'book_binding';
SELECT throws_ok(format('SELECT public.get_registered_customer_document_finishing_options(%L)',id),'P0002',NULL,'Registered cannot inspect another actor draft') FROM prefs314_ids WHERE kind='manual' AND service<>'book_binding';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.get_guest_document_finishing_options(g.session_id,g.access_token,i.id)->'finishing_availability'),6,'Guest finishing loads with no upload: '||i.service) FROM prefs314_ids i CROSS JOIN prefs314_guest g WHERE kind='guest' AND service<>'book_binding';
SELECT throws_ok(format('SELECT public.get_guest_document_finishing_options(%L,%L,%L)',g.session_id,'invalid-token',i.id),'28000',NULL,'Guest invalid token cannot read finishing') FROM prefs314_ids i CROSS JOIN prefs314_guest g WHERE kind='guest' AND service<>'book_binding';
SELECT throws_ok(format('SELECT public.get_guest_document_finishing_options(%L,%L,%L)',g.session_id,g.access_token,i.id),'P0002',NULL,'Guest cannot inspect Registered draft') FROM prefs314_ids i CROSS JOIN prefs314_guest g WHERE kind='registered' AND service<>'book_binding';
RESET ROLE;
SELECT ok(NOT has_function_privilege('authenticated','public.document_finishing_options_engine(uuid,uuid,uuid)','EXECUTE'),'Browser cannot invoke internal engine');
SELECT ok(NOT has_function_privilege('service_role','public.document_finishing_options_engine(uuid,uuid,uuid)','EXECUTE'),'Service role cannot invoke internal engine');
SELECT ok(NOT has_function_privilege('anon','public.get_registered_customer_document_finishing_options(uuid)','EXECUTE'),'Anonymous callers cannot invoke Registered finishing');
SELECT ok(NOT has_function_privilege('authenticated','public.get_guest_document_finishing_options(uuid,text,uuid)','EXECUTE'),'Browser cannot invoke Guest token wrapper');
SELECT is((SELECT count(*) FROM public.order_files f JOIN prefs314_ids i ON i.id=f.submission_id),0::bigint,'Reads created no files');
SELECT is((SELECT count(*) FROM public.submission_finishing_items f JOIN prefs314_ids i ON i.id=f.submission_id),0::bigint,'Reads did not persist selections');

-- Upload admission/validation states do not govern this read-only catalog.
INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status,sha256_hex)
SELECT id,1,CASE WHEN kind='registered' THEN 'registered'::public.storage_scope ELSE 'walk_in_temporary'::public.storage_scope END,'synthetic314.pdf','application/pdf','pdf',2048,'order-files','synthetic/preupload314/'||id,NULL,'pending',repeat('d',64) FROM prefs314_ids WHERE service<>'book_binding';
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000314013','session_id','00000000-0000-4000-8000-000000314212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000314013'))::text,true);
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_manual_document_finishing_options(id)->'finishing_availability'),6,'Manual finishing stays available during validation: '||service) FROM prefs314_ids WHERE kind='manual' AND service<>'book_binding';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.get_registered_customer_document_finishing_options(id)->'finishing_availability'),6,'Registered finishing stays available during validation: '||service) FROM prefs314_ids WHERE kind='registered' AND service<>'book_binding';
SELECT throws_ok(format('SELECT public.get_registered_customer_%s_preferences(%L)',service,id),'55000',NULL,'Registered preferences still require successful validation: '||service) FROM prefs314_ids WHERE kind='registered' AND service<>'book_binding';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(jsonb_array_length(public.get_guest_document_finishing_options(g.session_id,g.access_token,i.id)->'finishing_availability'),6,'Guest finishing stays available during validation: '||i.service) FROM prefs314_ids i CROSS JOIN prefs314_guest g WHERE kind='guest' AND service<>'book_binding';
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
