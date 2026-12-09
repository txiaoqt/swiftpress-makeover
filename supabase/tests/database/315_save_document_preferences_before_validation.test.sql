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


CREATE TEMP TABLE saved315(kind text,service text,id uuid,old_revision text,result jsonb);
GRANT SELECT,INSERT,UPDATE ON saved315 TO authenticated,service_role;
-- Actual Manual authority is still active after fixture construction.
SET LOCAL ROLE authenticated;
INSERT INTO saved315 SELECT kind,service,id,public.manual_document_preferences(id)->>'revision',NULL FROM prefs314_ids WHERE kind='manual';
UPDATE saved315 SET result=public.manual_document_preferences(id,
 CASE WHEN service='book_binding' THEN '{"paperSize":"long","copies":"2","titleLines":"1","names":"3"}'::jsonb
 WHEN service='colored_print' THEN '{"paperSize":"a4","paperStock":null,"copies":"2","finishingCode":"none","finishingQuantity":"1"}'::jsonb
 ELSE '{"paperSize":"short","copies":"2","finishingCode":"none","finishingQuantity":"1"}'::jsonb END,old_revision) WHERE kind='manual';
SELECT is(result->'preferences'->>'copies','2','Manual saves with zero files: '||service) FROM saved315 WHERE kind='manual';
SELECT throws_ok(format('SELECT public.manual_document_preferences(%L,%L::jsonb,%L)',id,result->'preferences',old_revision),'PT409',NULL,'Manual stale request cannot overwrite saved preferences: '||service) FROM saved315 WHERE kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO saved315 SELECT kind,service,id,public.registered_document_preferences(id)->>'revision',NULL FROM prefs314_ids WHERE kind='registered';
UPDATE saved315 SET result=public.registered_document_preferences(id,
 CASE WHEN service='book_binding' THEN '{"paperSize":"long","copies":"2","titleLines":"1","names":"3"}'::jsonb
 WHEN service='colored_print' THEN '{"paperSize":"a4","paperStock":null,"copies":"2","finishingCode":"none","finishingQuantity":"1"}'::jsonb
 ELSE '{"paperSize":"short","copies":"2","finishingCode":"none","finishingQuantity":"1"}'::jsonb END,old_revision) WHERE kind='registered';
SELECT is(result->'preferences'->>'copies','2','Registered saves with zero files: '||service) FROM saved315 WHERE kind='registered';
SELECT throws_ok(format('SELECT public.registered_document_preferences(%L,%L::jsonb,%L)',id,result->'preferences',old_revision),'PT409',NULL,'Registered stale request cannot overwrite saved preferences: '||service) FROM saved315 WHERE kind='registered';
SELECT throws_ok(format('SELECT public.registered_document_preferences(%L)',id),'P0002',NULL,'Registered cannot read Manual draft') FROM prefs314_ids WHERE kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO saved315 SELECT kind,service,id,public.guest_document_preferences(session_id,access_token,id)->>'revision',NULL FROM prefs314_ids CROSS JOIN prefs314_guest WHERE kind='guest';
UPDATE saved315 SET result=public.guest_document_preferences((SELECT session_id FROM prefs314_guest),(SELECT access_token FROM prefs314_guest),id,
 CASE WHEN service='book_binding' THEN '{"paperSize":"long","copies":"2","titleLines":"1","names":"3"}'::jsonb
 WHEN service='colored_print' THEN '{"paperSize":"a4","paperStock":null,"copies":"2","finishingCode":"none","finishingQuantity":"1"}'::jsonb
 ELSE '{"paperSize":"short","copies":"2","finishingCode":"none","finishingQuantity":"1"}'::jsonb END,old_revision) WHERE kind='guest';
SELECT is(result->'preferences'->>'copies','2','Guest saves with zero files: '||service) FROM saved315 WHERE kind='guest';
SELECT throws_ok(format('SELECT public.guest_document_preferences(%L,%L,%L,%L::jsonb,%L)',session_id,access_token,id,result->'preferences',old_revision),'PT409',NULL,'Guest stale request cannot overwrite saved preferences: '||service) FROM saved315 CROSS JOIN prefs314_guest WHERE kind='guest';
SELECT throws_ok(format('SELECT public.guest_document_preferences(%L,%L,%L)',session_id,'invalid',id),'28000',NULL,'Guest invalid token denied') FROM saved315 CROSS JOIN prefs314_guest WHERE kind='guest';
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files f JOIN prefs314_ids i ON i.id=f.submission_id),0::bigint,'Preference save creates no files');
SELECT is((SELECT count(*) FROM public.order_submissions s JOIN prefs314_ids i ON i.id=s.id WHERE s.branch_locked_at IS NOT NULL),3::bigint,'Only existing Manual initial branch locks exist');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.order_submissions s JOIN prefs314_ids i ON i.id=s.id WHERE s.configuration_locked_at IS NOT NULL OR s.status<>'draft'),'Preference save does not lock payment or submit');
SELECT ok(NOT has_function_privilege('authenticated','public.document_pending_preferences_engine(uuid,uuid,uuid,jsonb,text)','EXECUTE'),'Browser cannot call private engine');
SELECT ok(NOT has_function_privilege('service_role','public.document_pending_preferences_engine(uuid,uuid,uuid,jsonb,text)','EXECUTE'),'Service cannot call private engine');
SELECT ok(NOT has_function_privilege('anon','public.registered_document_preferences(uuid,jsonb,text)','EXECUTE'),'Anonymous cannot save Registered preferences');
SELECT ok(NOT has_function_privilege('authenticated','public.guest_document_preferences(uuid,text,uuid,jsonb,text)','EXECUTE'),'Guest wrapper is server-only');
-- Existing physical availability checks remain authoritative before any upload.
UPDATE public.branch_inventory b SET quantity_on_hand=10 FROM public.inventory_items i WHERE b.inventory_item_id=i.id AND b.branch_id=(SELECT branch FROM backend314_branch) AND i.code='folder_short';
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
UPDATE saved315 SET result=public.registered_document_preferences(id,(result->'preferences')||'{"finishingCode":"folder_short","finishingQuantity":"2"}'::jsonb,result->>'revision') WHERE kind='registered' AND service IN ('bw_print','colored_print');
SELECT is(result->'preferences'->>'finishingQuantity','2','Physical finishing saves before any upload: '||service) FROM saved315 WHERE kind='registered' AND service IN ('bw_print','colored_print');
SELECT throws_ok(format('SELECT public.registered_document_preferences(%L,%L::jsonb,%L)',id,(result->'preferences')||'{"finishingQuantity":"11"}'::jsonb,result->>'revision'),'23514',NULL,'Insufficient physical stock rejected before upload') FROM saved315 WHERE kind='registered' AND service='bw_print';
RESET ROLE;
-- An actual admitted file remains pending. The same protected save still works.
INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status,sha256_hex)
SELECT id,1,CASE WHEN kind='registered' THEN 'registered'::public.storage_scope ELSE 'walk_in_temporary'::public.storage_scope END,'synthetic315.pdf','application/pdf','pdf',2048,'order-files','synthetic/pending315/'||id,NULL,'pending',repeat('e',64) FROM prefs314_ids;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.registered_document_preferences(id,(result->'preferences')||'{"copies":"3"}'::jsonb,result->>'revision')->'preferences'->>'copies','3','Registered saves during pending validation: '||service) FROM saved315 WHERE kind='registered';
SELECT throws_ok(format('SELECT public.calculate_registered_customer_%s_cost(%L)',service,id),'55000',NULL,'Quotation still rejects pending files: '||service) FROM saved315 WHERE kind='registered';
SELECT throws_ok(format('SELECT public.registered_document_preferences(%L,%L::jsonb,%L)',s.id,(public.registered_document_preferences(s.id)->'preferences')||'{"copies":"0"}'::jsonb,public.registered_document_preferences(s.id)->>'revision'),'22023',NULL,'Invalid copies rejected: '||service) FROM saved315 s WHERE kind='registered';
SELECT throws_ok(format('SELECT public.registered_document_preferences(%L,%L::jsonb,%L)',s.id,(public.registered_document_preferences(s.id)->'preferences')||'{"finishingCode":"lamination"}'::jsonb,public.registered_document_preferences(s.id)->>'revision'),'22023',NULL,'Lamination stays unavailable') FROM saved315 s WHERE kind='registered' AND service='bw_print';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.guest_document_preferences(session_id,access_token,id,(result->'preferences')||'{"copies":"3"}'::jsonb,result->>'revision')->'preferences'->>'copies','3','Guest saves during pending validation: '||service) FROM saved315 CROSS JOIN prefs314_guest WHERE kind='guest';
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000314013','session_id','00000000-0000-4000-8000-000000314212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000314013'))::text,true);
SET LOCAL ROLE authenticated;
SELECT is(public.manual_document_preferences(id,(result->'preferences')||'{"copies":"3"}'::jsonb,result->>'revision')->'preferences'->>'copies','3','Manual saves during pending validation: '||service) FROM saved315 WHERE kind='manual';
RESET ROLE;
-- Complete validation only: saved preferences flow into the unchanged normal forms.
UPDATE public.order_files SET validation_status='valid',page_count=1 WHERE submission_id IN (SELECT id FROM prefs314_ids);
UPDATE public.order_submissions SET branch_locked_at=coalesce(branch_locked_at,clock_timestamp()) WHERE id IN (SELECT id FROM prefs314_ids);
SET LOCAL ROLE authenticated;
SELECT is(public.get_manual_service_configuration(id)->>'quantity','3','Manual existing configuration adopts saved pending preferences: '||service) FROM saved315 WHERE kind='manual';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_registered_customer_bw_print_preferences(id)->>'quantity','3','B&W existing form adopts saved pending preferences') FROM saved315 WHERE kind='registered' AND service='bw_print';
SELECT is(public.get_registered_customer_colored_print_preferences(id)->>'quantity','3','Colored existing form adopts saved pending preferences') FROM saved315 WHERE kind='registered' AND service='colored_print';
SELECT is(public.get_registered_customer_book_binding_preferences(id)->>'quantity','3','Book Binding existing form adopts saved pending preferences') FROM saved315 WHERE kind='registered' AND service='book_binding';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.get_guest_bw_print_preferences(session_id,access_token,id)->>'quantity','3','Guest B&W existing form adopts saved pending preferences') FROM saved315 CROSS JOIN prefs314_guest WHERE kind='guest' AND service='bw_print';
SELECT is(public.get_guest_colored_print_preferences(session_id,access_token,id)->>'quantity','3','Guest Colored existing form adopts saved pending preferences') FROM saved315 CROSS JOIN prefs314_guest WHERE kind='guest' AND service='colored_print';
SELECT is(public.get_guest_book_binding_preferences(session_id,access_token,id)->>'quantity','3','Guest Book Binding existing form adopts saved pending preferences') FROM saved315 CROSS JOIN prefs314_guest WHERE kind='guest' AND service='book_binding';
RESET ROLE;
-- Terminal drafts cannot be reopened by this path.
UPDATE public.order_submissions SET status='expired' WHERE id IN (SELECT id FROM prefs314_ids);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000314010"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.registered_document_preferences(%L,%L::jsonb,%L)',id,result->'preferences',result->>'revision'),'P0002',NULL,'Terminal Registered draft cannot save: '||service) FROM saved315 WHERE kind='registered';
RESET ROLE;
SELECT * FROM finish(); ROLLBACK;
