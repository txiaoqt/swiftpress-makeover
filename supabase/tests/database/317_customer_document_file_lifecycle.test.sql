-- Synthetic isolated Guest and Manual compatibility audit; no physical writes/deletes.
BEGIN;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR current_setting('swiftpress.cp03a_isolated_tests',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Explicit disposable test opt-in required' USING ERRCODE='55000';
 END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000031701'||n)::uuid,'authenticated','authenticated','backend-317-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000317112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) SELECT '00000000-0000-4000-8000-000000317012','Synthetic super','super_admin',true WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
-- Reuse the active Super Admin fixture without changing its profile or identity.
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',(SELECT id FROM public.profiles WHERE role='super_admin' AND is_active))::text,true);
CREATE TEMP TABLE backend317_branch(branch uuid);
GRANT SELECT,INSERT ON backend317_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend317_branch SELECT public.create_branch_with_invited_admin('Backend 317 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000317013','Synthetic branch admin','00000000-0000-4000-8000-000000317112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000317013',branch,
 '00000000-0000-4000-8000-000000317112','00000000-0000-4000-8000-000000317211',action)
 FROM backend317_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000317013',branch,
 '00000000-0000-4000-8000-000000317112','00000000-0000-4000-8000-000000317212','login') FROM backend317_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000317010','authenticated','authenticated','backend317@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000317010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend317_branch);


CREATE TEMP TABLE prefs317_ids(kind text,service text,id uuid);
CREATE TEMP TABLE prefs317_guest(session_id uuid,access_token text,expires_at timestamptz);
GRANT SELECT,INSERT ON prefs317_ids,prefs317_guest TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO prefs317_guest SELECT * FROM public.create_guest_session((SELECT branch FROM backend317_branch));
INSERT INTO prefs317_ids SELECT 'guest',s,public.create_guest_submission(session_id,access_token,s) FROM prefs317_guest CROSS JOIN unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000317010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs317_ids SELECT 'registered',s,public.create_registered_customer_submission((SELECT branch FROM backend317_branch),s) FROM unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000317013','session_id','00000000-0000-4000-8000-000000317212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000317013'))::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO prefs317_ids SELECT 'manual',s,public.create_manual_order_submission(s,gen_random_uuid()) FROM unnest(ARRAY['bw_print','colored_print','book_binding'])s;
RESET ROLE;



-- Synthetic logical receipts only: this test does not establish physical erasure.
CREATE TEMP TABLE lifecycle317 AS SELECT *,gen_random_uuid() file_id FROM prefs317_ids WHERE kind<>'manual';
GRANT SELECT ON lifecycle317 TO authenticated,service_role,swiftpress_function_owner;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,validation_message)
SELECT file_id,id,11,CASE WHEN kind='guest' THEN 'walk_in_temporary'::public.storage_scope ELSE 'registered'::public.storage_scope END,
 'invalid.pdf','application/pdf','pdf',100,'order-files',
 CASE WHEN kind='guest' THEN 'walk-in/'||(SELECT session_id FROM prefs317_guest)::text ELSE 'registered/00000000-0000-4000-8000-000000317010' END||'/'||id::text||'/11','invalid','Password-protected files are not supported.' FROM lifecycle317;
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_drafts.coordinator SET writer_model_accepted=true,identity_mapping_ready=true,
 writer_model_image_digest='sha256:'||repeat('a',64),writer_model_reference='SYNTHETIC 317 ONLY; NO PHYSICAL PROOF' WHERE singleton;
INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer,state,managed,slot_generation,ticket_digest,writer_phase,writer_closed_at,registration_observed_at,admission_closed_at,finality_verified_at,finality_reference,capability_resolved_at,writer_generation,storage_model_digest,storage_object_id)
SELECT l.id,file_id,11,'order-files',f.original_object_path,'validator','resolved',true,gen_random_uuid(),decode(repeat('ab',32),'hex'),'storage_accepted',now(),now(),now(),now(),'exclusive-writer:sha256:'||repeat('a',64)||':SYNTHETIC 317 ONLY; NO PHYSICAL PROOF',now(),gen_random_uuid(),'sha256:'||repeat('a',64),gen_random_uuid()
FROM lifecycle317 l JOIN public.order_files f ON f.id=l.file_id;
RESET ROLE;
INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,description,quantity,unit_amount)
SELECT id,'document_page',service,'Stale quote',1,10 FROM lifecycle317;
INSERT INTO public.submission_finishing_items(submission_id,finishing_code,quantity) SELECT id,'staple',1 FROM lifecycle317;
UPDATE public.order_submissions SET total_amount=10,subtotal_amount=10,calculation_snapshot='{"stale":true}' WHERE id IN (SELECT id FROM lifecycle317);
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is(public.prepare_registered_customer_analyzed_file_removal('00000000-0000-4000-8000-000000317012',id,file_id)->>'status','protected','Foreign account cannot remove '||service) FROM lifecycle317 WHERE kind='registered';
SELECT is(public.prepare_registered_customer_analyzed_file_removal('00000000-0000-4000-8000-000000317010',id,file_id)->>'status','logical_removed','Invalid unanalysed file with saved quote can retire: '||service) FROM lifecycle317 WHERE kind='registered';
SELECT is(public.prepare_guest_analyzed_file_removal(session_id,access_token,id,file_id)->>'status','logical_removed','Guest invalid unanalysed file with quote can retire: '||service) FROM lifecycle317 CROSS JOIN prefs317_guest WHERE kind='guest';
RESET ROLE;
SELECT ok(f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed','Invalid file retained as tombstone: '||l.kind||' '||l.service) FROM lifecycle317 l JOIN public.order_files f ON f.id=l.file_id;
SELECT is((SELECT count(*) FROM public.submission_cost_items c WHERE c.submission_id=l.id),0::bigint,'Stale cost invalidated: '||kind||' '||service) FROM lifecycle317 l;
SELECT is((SELECT count(*) FROM public.submission_finishing_items c WHERE c.submission_id=l.id),1::bigint,'Independent finishing preserved: '||kind||' '||service) FROM lifecycle317 l;
SELECT ok(s.total_amount=0 AND s.calculation_snapshot='{}'::jsonb,'Stale totals invalidated: '||kind||' '||service) FROM lifecycle317 l JOIN public.order_submissions s ON s.id=l.id;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000317010"}',true);
SET LOCAL ROLE authenticated;
SELECT ok((c->>'can_upload_more')::boolean AND (c->>'next_file_sequence')::int=12 AND c->'pending_removals'='[]'::jsonb AND c->>'document_lifecycle_version'='1','Registered replacement beyond lifetime limit: '||service) FROM lifecycle317 CROSS JOIN LATERAL public.get_registered_customer_upload_context(id)c WHERE kind='registered';
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT ok((c->>'can_upload_more')::boolean AND (c->>'next_file_sequence')::int=12 AND c->'pending_removals'='[]'::jsonb AND c->>'document_lifecycle_version'='1','Guest replacement beyond lifetime limit: '||service) FROM lifecycle317 CROSS JOIN prefs317_guest CROSS JOIN LATERAL public.get_guest_upload_context(session_id,access_token,id)c WHERE kind='guest';
RESET ROLE;
-- Replacements use fresh identities, while the concurrent active count remains capped.
INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,page_count)
SELECT l.id,n,'registered','replacement.pdf','application/pdf','pdf',100,'order-files',
 'registered/00000000-0000-4000-8000-000000317010/'||l.id::text||'/'||n,'valid',1
 FROM lifecycle317 l CROSS JOIN generate_series(12,21)n WHERE kind='registered';
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000317010"}',true);
SET LOCAL ROLE authenticated;
SELECT ok(NOT (c->>'can_upload_more')::boolean AND (c->>'file_count')::int=10,'Active document limit reached correctly: '||service) FROM lifecycle317 CROSS JOIN LATERAL public.get_registered_customer_upload_context(id)c WHERE kind='registered';
RESET ROLE;
SELECT throws_ok(format($sql$INSERT INTO public.order_files(submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,validation_status,page_count)
 VALUES(%L,22,'registered','excess.pdf','application/pdf','pdf',100,'order-files',%L,'valid',1)$sql$,id,
 'registered/00000000-0000-4000-8000-000000317010/'||id::text||'/22'),'23514',NULL,'Database rejects active file eleven: '||service) FROM lifecycle317 WHERE kind='registered';
-- Unknown/legacy writers are not reclassified as safe by a logical tombstone.
SET LOCAL ROLE swiftpress_function_owner;
UPDATE swiftpress_abandoned_drafts.writes SET capability_resolved_at=NULL WHERE submission_id IN (SELECT id FROM lifecycle317);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000317010"}',true);
SET LOCAL ROLE authenticated;
SELECT ok(NOT (c->>'can_upload_more')::boolean AND c->>'next_file_sequence' IS NULL AND jsonb_array_length(c->'pending_removals')=1,'Uncertain receipt still blocks: '||service) FROM lifecycle317 CROSS JOIN LATERAL public.get_registered_customer_upload_context(id)c WHERE kind='registered';
RESET ROLE;
SELECT ok(NOT has_function_privilege('authenticated','public.customer_draft_removal_blocks(uuid,uuid)','execute') AND NOT has_function_privilege('service_role','public.customer_draft_removal_blocks(uuid,uuid)','execute'),'Private helper grants no new caller authority');
SELECT * FROM finish(); ROLLBACK;
