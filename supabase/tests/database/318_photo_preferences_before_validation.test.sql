-- Synthetic isolated Guest and Manual compatibility audit; no physical writes/deletes.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Explicit disposable test opt-in required' USING ERRCODE='55000';
 END IF;
END $guard$;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000031801'||n)::uuid,'authenticated','authenticated','backend-318-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000318112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) SELECT '00000000-0000-4000-8000-000000318012','Synthetic super','super_admin',true WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
-- Reuse the active Super Admin fixture without changing its profile or identity.
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',(SELECT id FROM public.profiles WHERE role='super_admin' AND is_active))::text,true);
CREATE TEMP TABLE backend318_branch(branch uuid);
GRANT SELECT,INSERT ON backend318_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend318_branch SELECT public.create_branch_with_invited_admin('Backend 318 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000318013','Synthetic branch admin','00000000-0000-4000-8000-000000318112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000318013',branch,
 '00000000-0000-4000-8000-000000318112','00000000-0000-4000-8000-000000318211',action)
 FROM backend318_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000318013',branch,
 '00000000-0000-4000-8000-000000318112','00000000-0000-4000-8000-000000318212','login') FROM backend318_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000318010','authenticated','authenticated','backend318@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000318010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend318_branch);


CREATE TEMP TABLE prefs318_ids(kind text,service text,id uuid);
CREATE TEMP TABLE prefs318_guest(session_id uuid,access_token text,expires_at timestamptz);
GRANT SELECT,INSERT ON prefs318_ids,prefs318_guest TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO prefs318_guest SELECT * FROM public.create_guest_session((SELECT branch FROM backend318_branch));
INSERT INTO prefs318_ids SELECT 'guest',s,public.create_guest_submission(session_id,access_token,s) FROM prefs318_guest CROSS JOIN unnest(ARRAY['photo_print'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000318010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs318_ids SELECT 'registered',s,public.create_registered_customer_submission((SELECT branch FROM backend318_branch),s) FROM unnest(ARRAY['photo_print'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000318013','session_id','00000000-0000-4000-8000-000000318212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000318013'))::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs318_ids SELECT 'manual',s,public.create_manual_order_submission(s,gen_random_uuid()) FROM unnest(ARRAY['photo_print'])s;
RESET ROLE;



-- Synthetic metadata only; no Storage upload/deletion or payment is claimed.
CREATE TEMP TABLE photo318_payload AS SELECT '{"mode":"package","option_code":"package_2x2","material":null,"quantity":2,"add_ons":[],"name_to_display":null}'::jsonb p;
CREATE TEMP TABLE photo318_revisions(kind text,revision text);
GRANT SELECT ON photo318_payload TO authenticated,service_role;
GRANT SELECT,INSERT ON photo318_revisions TO authenticated,service_role;
SELECT is((SELECT count(*) FROM public.order_files f JOIN prefs318_ids i ON i.id=f.submission_id),0::bigint,'fixture has no uploaded files');
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000318013','session_id','00000000-0000-4000-8000-000000318212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000318013'))::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO photo318_revisions SELECT i.kind,(public.manual_photo_preferences(i.id)->>'preferences_revision') FROM prefs318_ids i WHERE i.kind='manual';
SELECT is((public.manual_photo_preferences(i.id,p.p,r.revision)->>'selected_option_code'),'package_2x2','manual: preferences save before upload') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN photo318_revisions r WHERE i.kind='manual' AND r.kind=i.kind;
SELECT throws_ok(format('SELECT public.manual_photo_preferences(%L,%L::jsonb,%L)',i.id,p.p,r.revision),'PT409','Photo preferences changed concurrently','manual: stale preferences cannot overwrite') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN photo318_revisions r WHERE i.kind='manual' AND r.kind=i.kind;
SELECT throws_ok(format('SELECT public.get_manual_cost_summary(%L,%L)',i.id,'calculate'),NULL,NULL,'manual: no-file quotation remains blocked') FROM prefs318_ids i WHERE i.kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000318010"}',true);SET LOCAL ROLE authenticated;
INSERT INTO photo318_revisions SELECT i.kind,(public.registered_photo_preferences(i.id)->>'preferences_revision') FROM prefs318_ids i WHERE i.kind='registered';
SELECT is((public.registered_photo_preferences(i.id,p.p,r.revision)->>'selected_option_code'),'package_2x2','registered: preferences save before upload') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN photo318_revisions r WHERE i.kind='registered' AND r.kind=i.kind;
SELECT throws_ok(format('SELECT public.registered_photo_preferences(%L,%L::jsonb,%L)',i.id,p.p,r.revision),'PT409','Photo preferences changed concurrently','registered: stale preferences cannot overwrite') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN photo318_revisions r WHERE i.kind='registered' AND r.kind=i.kind;
SELECT throws_ok(format('SELECT public.calculate_registered_customer_photo_print_cost(%L)',i.id),NULL,NULL,'registered: no-file quotation remains blocked') FROM prefs318_ids i WHERE i.kind='registered';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
INSERT INTO photo318_revisions SELECT i.kind,(public.guest_photo_preferences(g.session_id,g.access_token,i.id)->>'preferences_revision') FROM prefs318_ids i CROSS JOIN prefs318_guest g WHERE i.kind='guest';
SELECT is((public.guest_photo_preferences(g.session_id,g.access_token,i.id,p.p,r.revision)->>'selected_option_code'),'package_2x2','guest: preferences save before upload') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN photo318_revisions r CROSS JOIN prefs318_guest g WHERE i.kind='guest' AND r.kind=i.kind;
SELECT throws_ok(format('SELECT public.guest_photo_preferences(%L,%L,%L,%L::jsonb,%L)',g.session_id,g.access_token,i.id,p.p,r.revision),'PT409','Photo preferences changed concurrently','guest: stale preferences cannot overwrite') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN photo318_revisions r CROSS JOIN prefs318_guest g WHERE i.kind='guest' AND r.kind=i.kind;
SELECT throws_ok(format('SELECT public.calculate_guest_photo_print_cost(%L,%L,%L)',g.session_id,g.access_token,i.id),NULL,NULL,'guest: no-file quotation remains blocked') FROM prefs318_ids i CROSS JOIN prefs318_guest g WHERE i.kind='guest';
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_submissions s JOIN prefs318_ids i ON i.id=s.id WHERE s.photo_option_id IS NOT NULL AND s.quantity=2 AND s.total_amount=0 AND s.configuration_locked_at IS NULL),3::bigint,'all saved preferences remain unquoted and unlocked');
SELECT is((SELECT count(*) FROM public.orders o JOIN prefs318_ids i ON i.id=o.submission_id),0::bigint,'preference saving creates no order');
SELECT ok(NOT has_function_privilege('anon','public.registered_photo_preferences(uuid,jsonb,text)','EXECUTE'),'anonymous cannot save Registered preferences');
SELECT ok(NOT has_function_privilege('authenticated','public.guest_photo_preferences(uuid,text,uuid,jsonb,text)','EXECUTE'),'browser cannot bypass Guest credential facade');
SELECT ok(NOT has_function_privilege('service_role','public.photo_pending_preferences_engine(uuid,uuid,uuid,jsonb,text)','EXECUTE'),'service role cannot call private preference engine');
SELECT ok(NOT has_function_privilege('authenticated','public.set_registered_photo_preferences_core(uuid,text,text,public.photo_material,integer,jsonb,text)','EXECUTE'),'browser cannot bypass expected revision');
-- Validation state does not erase saved preferences. These are logical fixture rows only.
CREATE TEMP TABLE photo318_files AS SELECT *,gen_random_uuid() fid FROM prefs318_ids;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status)
SELECT fid,id,1,CASE WHEN kind='registered' THEN 'registered'::public.storage_scope ELSE 'walk_in_temporary'::public.storage_scope END,'synthetic318.png','image/png','png',100,'order-files','synthetic318/'||id::text||'/1','pending' FROM photo318_files;
SELECT is((SELECT count(*) FROM public.order_submissions s JOIN prefs318_ids i ON s.id=i.id WHERE s.photo_option_id IS NOT NULL AND s.quantity=2),3::bigint,'registration retains pre-upload preferences');
UPDATE public.order_submissions SET branch_locked_at=clock_timestamp() WHERE id IN(SELECT id FROM prefs318_ids) AND branch_locked_at IS NULL;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000318013','session_id','00000000-0000-4000-8000-000000318212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000318013'))::text,true);SET LOCAL ROLE authenticated;
SELECT is((public.manual_photo_preferences(i.id,p.p,public.manual_photo_preferences(i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','manual: save with pending file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
SELECT throws_ok(format('SELECT public.manual_photo_preferences(%L,%L::jsonb,%L)',i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.manual_photo_preferences(i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','manual: incompatible add-ons rejected with pending file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
SELECT throws_ok(format('SELECT public.get_manual_cost_summary(%L,%L)',i.id,'calculate'),NULL,NULL,'manual: pending photo cannot produce a payable quote') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000318010"}',true);SET LOCAL ROLE authenticated;
SELECT is((public.registered_photo_preferences(i.id,p.p,public.registered_photo_preferences(i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','registered: save with pending file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
SELECT throws_ok(format('SELECT public.registered_photo_preferences(%L,%L::jsonb,%L)',i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.registered_photo_preferences(i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','registered: incompatible add-ons rejected with pending file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
SELECT throws_ok(format('SELECT public.calculate_registered_customer_photo_print_cost(%L)',i.id),NULL,NULL,'registered: pending photo cannot produce a payable quote') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
SELECT is((public.guest_photo_preferences(g.session_id,g.access_token,i.id,p.p,public.guest_photo_preferences(g.session_id,g.access_token,i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','guest: save with pending file') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
SELECT throws_ok(format('SELECT public.guest_photo_preferences(%L,%L,%L,%L::jsonb,%L)',g.session_id,g.access_token,i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.guest_photo_preferences(g.session_id,g.access_token,i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','guest: incompatible add-ons rejected with pending file') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
SELECT throws_ok(format('SELECT public.calculate_guest_photo_print_cost(%L,%L,%L)',g.session_id,g.access_token,i.id),NULL,NULL,'guest: pending photo cannot produce a payable quote') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
RESET ROLE;
UPDATE public.order_files SET validation_status='invalid',page_count=1,sha256_hex=repeat('a',64) WHERE id IN(SELECT fid FROM photo318_files);
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000318013','session_id','00000000-0000-4000-8000-000000318212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000318013'))::text,true);SET LOCAL ROLE authenticated;
SELECT is((public.manual_photo_preferences(i.id,p.p,public.manual_photo_preferences(i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','manual: save with invalid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
SELECT throws_ok(format('SELECT public.manual_photo_preferences(%L,%L::jsonb,%L)',i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.manual_photo_preferences(i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','manual: incompatible add-ons rejected with invalid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
SELECT throws_ok(format('SELECT public.get_manual_cost_summary(%L,%L)',i.id,'calculate'),NULL,NULL,'manual: invalid photo cannot produce a payable quote') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000318010"}',true);SET LOCAL ROLE authenticated;
SELECT is((public.registered_photo_preferences(i.id,p.p,public.registered_photo_preferences(i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','registered: save with invalid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
SELECT throws_ok(format('SELECT public.registered_photo_preferences(%L,%L::jsonb,%L)',i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.registered_photo_preferences(i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','registered: incompatible add-ons rejected with invalid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
SELECT throws_ok(format('SELECT public.calculate_registered_customer_photo_print_cost(%L)',i.id),NULL,NULL,'registered: invalid photo cannot produce a payable quote') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
SELECT is((public.guest_photo_preferences(g.session_id,g.access_token,i.id,p.p,public.guest_photo_preferences(g.session_id,g.access_token,i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','guest: save with invalid file') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
SELECT throws_ok(format('SELECT public.guest_photo_preferences(%L,%L,%L,%L::jsonb,%L)',g.session_id,g.access_token,i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.guest_photo_preferences(g.session_id,g.access_token,i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','guest: incompatible add-ons rejected with invalid file') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
SELECT throws_ok(format('SELECT public.calculate_guest_photo_print_cost(%L,%L,%L)',g.session_id,g.access_token,i.id),NULL,NULL,'guest: invalid photo cannot produce a payable quote') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
RESET ROLE;
UPDATE public.order_files SET validation_status='valid',page_count=1,sha256_hex=repeat('a',64) WHERE id IN(SELECT fid FROM photo318_files);
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000318013','session_id','00000000-0000-4000-8000-000000318212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000318013'))::text,true);SET LOCAL ROLE authenticated;
SELECT is((public.manual_photo_preferences(i.id,p.p,public.manual_photo_preferences(i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','manual: save with valid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
SELECT throws_ok(format('SELECT public.manual_photo_preferences(%L,%L::jsonb,%L)',i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.manual_photo_preferences(i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','manual: incompatible add-ons rejected with valid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000318010"}',true);SET LOCAL ROLE authenticated;
SELECT is((public.registered_photo_preferences(i.id,p.p,public.registered_photo_preferences(i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','registered: save with valid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
SELECT throws_ok(format('SELECT public.registered_photo_preferences(%L,%L::jsonb,%L)',i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.registered_photo_preferences(i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','registered: incompatible add-ons rejected with valid file') FROM prefs318_ids i CROSS JOIN photo318_payload p WHERE i.kind='registered';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
SELECT is((public.guest_photo_preferences(g.session_id,g.access_token,i.id,p.p,public.guest_photo_preferences(g.session_id,g.access_token,i.id)->>'preferences_revision')->>'selected_option_code'),'package_2x2','guest: save with valid file') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
SELECT throws_ok(format('SELECT public.guest_photo_preferences(%L,%L,%L,%L::jsonb,%L)',g.session_id,g.access_token,i.id,jsonb_set(p.p,'{add_ons}','["formal_attire","toga"]'),public.guest_photo_preferences(g.session_id,g.access_token,i.id)->>'preferences_revision'),'22023','Formal Attire and Toga cannot be selected together','guest: incompatible add-ons rejected with valid file') FROM prefs318_ids i CROSS JOIN photo318_payload p CROSS JOIN prefs318_guest g WHERE i.kind='guest';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000318010"}',true);SET LOCAL ROLE authenticated;
SELECT is((public.calculate_registered_customer_photo_print_cost(i.id)->>'total_amount')::numeric,100::numeric,'registered: existing trusted price uses saved preferences after validation') FROM prefs318_ids i WHERE kind='registered';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
SELECT is((public.calculate_guest_photo_print_cost(g.session_id,g.access_token,i.id)->>'total_amount')::numeric,100::numeric,'guest: existing trusted price uses saved preferences after validation') FROM prefs318_ids i CROSS JOIN prefs318_guest g WHERE kind='guest';
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000318013','session_id','00000000-0000-4000-8000-000000318212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000318013'))::text,true);SET LOCAL ROLE authenticated;
SELECT is((public.get_manual_cost_summary(i.id,'calculate')->>'total_amount')::numeric,100::numeric,'manual: existing trusted price uses saved preferences after validation') FROM prefs318_ids i WHERE kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.guest_photo_preferences(%L,%L,%L)',session_id,'invalid-token',i.id),'28000',NULL,'invalid Guest credential remains rejected') FROM prefs318_guest CROSS JOIN prefs318_ids i WHERE kind='guest';RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000318010"}',true);SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.registered_photo_preferences(%L)',id),'P0002',NULL,'Registered cannot read another actor preferences') FROM prefs318_ids WHERE kind<>'registered';RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
