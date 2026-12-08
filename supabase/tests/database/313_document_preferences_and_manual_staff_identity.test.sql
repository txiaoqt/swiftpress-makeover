-- Synthetic isolated Guest and Manual compatibility audit; no physical writes/deletes.
BEGIN; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000031301'||n)::uuid,'authenticated','authenticated','backend-313-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000313112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000313012','Synthetic super','super_admin',true);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000313012"}',true);
CREATE TEMP TABLE backend313_branch(branch uuid);
GRANT SELECT,INSERT ON backend313_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend313_branch SELECT public.create_branch_with_invited_admin('Backend 313 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000313013','Synthetic branch admin','00000000-0000-4000-8000-000000313112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000313013',branch,
 '00000000-0000-4000-8000-000000313112','00000000-0000-4000-8000-000000313211',action)
 FROM backend313_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000313013',branch,
 '00000000-0000-4000-8000-000000313112','00000000-0000-4000-8000-000000313212','login') FROM backend313_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000313010','authenticated','authenticated','backend313@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000313010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend313_branch);


CREATE TEMP TABLE prefs313_ids(kind text,service text,id uuid);
CREATE TEMP TABLE prefs313_guest(session_id uuid,access_token text,expires_at timestamptz);
GRANT SELECT,INSERT ON prefs313_ids,prefs313_guest TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO prefs313_guest SELECT * FROM public.create_guest_session((SELECT branch FROM backend313_branch));
INSERT INTO prefs313_ids SELECT 'guest',s,public.create_guest_submission(session_id,access_token,s) FROM prefs313_guest CROSS JOIN unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000313010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs313_ids SELECT 'registered',s,public.create_registered_customer_submission((SELECT branch FROM backend313_branch),s) FROM unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000313013','session_id','00000000-0000-4000-8000-000000313212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000313013'))::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs313_ids SELECT 'manual',s,public.create_manual_order_submission(s,gen_random_uuid()) FROM unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;
INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status,sha256_hex,canonical_sha256_hex)
SELECT id,1,CASE WHEN kind='registered' THEN 'registered'::public.storage_scope ELSE 'walk_in_temporary'::public.storage_scope END,'synthetic313.pdf','application/pdf','pdf',2048,'order-files','synthetic/prefs313/'||id,3,'valid',repeat('c',64),repeat('c',64) FROM prefs313_ids;
UPDATE public.order_submissions SET branch_locked_at=clock_timestamp() WHERE branch_locked_at IS NULL AND id IN (SELECT id FROM prefs313_ids);
SELECT is((SELECT count(*) FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id JOIN prefs313_ids i ON i.id=f.submission_id),0::bigint,'fixtures have no analysis; preferences must work independently');
SET LOCAL ROLE authenticated;
SELECT is(public.get_manual_order_submission(id)->>'initiating_staff_name','Synthetic branch admin','Manual detail displays the actual initiating staff name') FROM prefs313_ids WHERE kind='manual';
SELECT lives_ok(format('SELECT public.set_manual_service_configuration(%L,%L::jsonb)',id,'{"paper_size":"short","quantity":2,"finishing_code":"none","folder_quantity":null,"lamination_targets":[],"book_title_line_count":0,"book_name_count":0}'),'Manual preferences save before analysis: '||service) FROM prefs313_ids WHERE kind='manual';
SELECT throws_ok(format('SELECT public.get_manual_cost_summary(%L,%L)',id,'lock'),'55000',NULL,'Manual payment lock still requires complete analysis: '||service) FROM prefs313_ids WHERE kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000313010"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.get_registered_customer_%s_preferences(%L)',service,id),'Registered preferences read before analysis: '||service) FROM prefs313_ids WHERE kind='registered';
SELECT lives_ok(format('SELECT public.set_registered_customer_%s_configuration(%L,%L,'||CASE WHEN service='colored_print' THEN 'NULL::public.colored_paper_stock,' ELSE '' END||'2,%L,NULL,%L::jsonb)',service,id,'short','none','[]'),'Registered print preferences save before analysis: '||service) FROM prefs313_ids WHERE kind='registered' AND service IN ('bw_print','colored_print');
SELECT lives_ok(format('SELECT public.set_registered_customer_book_binding_configuration(%L,%L,2,0::smallint,0::smallint)',id,'short'),'Registered Book Binding saves before analysis') FROM prefs313_ids WHERE kind='registered' AND service='book_binding';
SELECT throws_ok(format('SELECT public.calculate_registered_customer_%s_cost(%L)',service,id),'55000',NULL,'Registered quote still requires analysis: '||service) FROM prefs313_ids WHERE kind='registered';
SELECT throws_ok(format('SELECT public.set_registered_customer_%s_configuration(%L,%L,'||CASE WHEN service='colored_print' THEN 'NULL::public.colored_paper_stock,' ELSE '' END||'2,%L,NULL,%L::jsonb)',service,id,'short','lamination','[]'),'22023',NULL,'Registered tampered Lamination rejected: '||service) FROM prefs313_ids WHERE kind='registered' AND service IN ('bw_print','colored_print');
SELECT throws_ok(format('SELECT public.get_registered_customer_%s_preferences(%L)',service,id),'P0002',NULL,'Registered cannot read another owner: '||service) FROM prefs313_ids WHERE kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.get_guest_%s_preferences(%L,%L,%L)',i.service,g.session_id,g.access_token,i.id),'Guest preferences read before analysis: '||i.service) FROM prefs313_ids i CROSS JOIN prefs313_guest g WHERE kind='guest';
SELECT lives_ok(format('SELECT public.set_guest_%s_configuration(%L,%L,%L,%L,'||CASE WHEN i.service='colored_print' THEN 'NULL::public.colored_paper_stock,' ELSE '' END||'2,%L,NULL,%L::jsonb)',i.service,g.session_id,g.access_token,i.id,'short','none','[]'),'Guest print preferences save before analysis: '||i.service) FROM prefs313_ids i CROSS JOIN prefs313_guest g WHERE kind='guest' AND i.service IN ('bw_print','colored_print');
SELECT lives_ok(format('SELECT public.set_guest_book_binding_configuration(%L,%L,%L,%L,2,0::smallint,0::smallint)',g.session_id,g.access_token,i.id,'short'),'Guest Book Binding saves before analysis') FROM prefs313_ids i CROSS JOIN prefs313_guest g WHERE kind='guest' AND i.service='book_binding';
SELECT throws_ok(format('SELECT public.calculate_guest_%s_cost(%L,%L,%L)',i.service,g.session_id,g.access_token,i.id),'55000',NULL,'Guest quote still requires analysis: '||i.service) FROM prefs313_ids i CROSS JOIN prefs313_guest g WHERE kind='guest';
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon','public.get_registered_customer_bw_print_preferences(uuid)','EXECUTE'),'anonymous cannot read Registered preferences');
SELECT ok(NOT has_function_privilege('authenticated','public.get_bw_print_preferences_engine(uuid,uuid,uuid)','EXECUTE'),'browser cannot call internal preferences engine');
-- Completed analysis joins the latest saved choices, without changing provider/payment rules.
INSERT INTO public.file_analyses(file_id,service_code,status,engine_version,total_pages,started_at,completed_at)
SELECT f.id,'book_binding','completed','synthetic313',3,now(),now() FROM public.order_files f JOIN prefs313_ids i ON i.id=f.submission_id WHERE i.service='book_binding';
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000313010"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.set_registered_customer_book_binding_configuration(%L,%L,4,0::smallint,0::smallint)',id,'short'),'Registered changes saved quantity after analysis') FROM prefs313_ids WHERE kind='registered' AND service='book_binding';
SELECT is((public.calculate_registered_customer_book_binding_cost(id)->>'quantity')::integer,4,'Registered quote uses latest saved choices and completed analysis') FROM prefs313_ids WHERE kind='registered' AND service='book_binding';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT lives_ok(format('SELECT public.set_guest_book_binding_configuration(%L,%L,%L,%L,4,0::smallint,0::smallint)',g.session_id,g.access_token,i.id,'short'),'Guest changes saved quantity after analysis') FROM prefs313_ids i CROSS JOIN prefs313_guest g WHERE kind='guest' AND service='book_binding';
SELECT is((public.calculate_guest_book_binding_cost(g.session_id,g.access_token,i.id)->>'quantity')::integer,4,'Guest quote uses latest saved choices and completed analysis') FROM prefs313_ids i CROSS JOIN prefs313_guest g WHERE kind='guest' AND service='book_binding';
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000313013','session_id','00000000-0000-4000-8000-000000313212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000313013'))::text,true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.set_manual_service_configuration(%L,%L::jsonb)',id,'{"paper_size":"short","quantity":4,"book_title_line_count":0,"book_name_count":0}'),'Manual changes saved quantity after analysis') FROM prefs313_ids WHERE kind='manual' AND service='book_binding';
SELECT is((public.get_manual_cost_summary(id,'calculate')->>'quantity')::integer,4,'Manual quote uses latest saved choices and completed analysis') FROM prefs313_ids WHERE kind='manual' AND service='book_binding';
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
