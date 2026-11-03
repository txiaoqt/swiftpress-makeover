BEGIN;CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;SET LOCAL search_path=extensions,public,pg_catalog;SELECT no_plan();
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


CREATE TEMP TABLE quarantine266(sid uuid,fid uuid);GRANT SELECT,INSERT,UPDATE ON quarantine266 TO authenticated,service_role;
CREATE TEMP TABLE quarantine266_results(label text PRIMARY KEY,result jsonb);GRANT SELECT,INSERT ON quarantine266_results TO service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}',true);SET LOCAL ROLE authenticated;
INSERT INTO quarantine266(sid) SELECT public.create_registered_customer_submission((SELECT branch FROM backend258_branch),'photo_print');RESET ROLE;
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) SELECT 'order-files','registered/00000000-0000-4000-8000-000000258010/'||sid||'/1','00000000-0000-4000-8000-000000258010','{"size":2048,"mimetype":"image/jpeg"}' FROM quarantine266;
SET LOCAL ROLE authenticated;
UPDATE quarantine266 SET fid=public.register_registered_customer_staged_file('registered/00000000-0000-4000-8000-000000258010/'||sid||'/1','synthetic266.jpg');RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
INSERT INTO quarantine266_results SELECT 'prepare',public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000258010',sid,fid) FROM quarantine266;
SELECT is((SELECT result->>'protocol' FROM quarantine266_results WHERE label='prepare'),'2','path-free logical protocol version');
SELECT is((SELECT result->>'status' FROM quarantine266_results WHERE label='prepare'),'logical_removed','logical removal accepted');
SELECT is((SELECT result->>'physical_deleted' FROM quarantine266_results WHERE label='prepare'),'false','no physical-success claim');
SELECT ok(NOT (SELECT result ? 'original_object_path' OR result ? 'preview_object_path' OR result ? 'original_bucket' FROM quarantine266_results WHERE label='prepare'),'legacy clients receive no bucket/path dispatch authority');
INSERT INTO quarantine266_results SELECT 'finalize-present',public.finalize_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000258010',sid,fid) FROM quarantine266;
SELECT is((SELECT result->>'status' FROM quarantine266_results WHERE label='finalize-present'),'retryable','legacy finalizer cannot erase retained row');
SELECT is((SELECT count(*) FROM public.claim_guest_abandoned_file_cleanup(10)),0::bigint,'legacy abandoned Guest claim issues no paths');
SELECT is((SELECT count(*) FROM public.claim_guest_customer_removed_file_cleanup(10)),0::bigint,'legacy removed Guest claim issues no paths');
RESET ROLE;
SELECT ok((SELECT deleted_at IS NOT NULL AND original_object_path IS NOT NULL FROM public.order_files WHERE id=(SELECT fid FROM quarantine266)),'logical tombstone retains its identity pointer');
-- Synthetic catalog-only absence vector. This is a rollback-only SQL metadata
-- operation, not a provider DELETE or physical-erasure observation.
UPDATE storage.objects SET name='synthetic-catalog-absence/'||id WHERE bucket_id='order-files' AND name=(SELECT 'registered/00000000-0000-4000-8000-000000258010/'||sid||'/1' FROM quarantine266);
SET LOCAL ROLE service_role;
INSERT INTO quarantine266_results SELECT 'finalize-absent',public.finalize_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000258010',sid,fid) FROM quarantine266;
SELECT is((SELECT result->>'status' FROM quarantine266_results WHERE label='finalize-absent'),'retryable','catalog-only absence cannot finalize metadata erasure');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files WHERE id=(SELECT fid FROM quarantine266)),1::bigint,'late signed arrivals retain durable ownership metadata');
CREATE TEMP TABLE quarantine266_guest(session_id uuid,access_token text,expires_at timestamptz);GRANT SELECT,INSERT ON quarantine266_guest TO service_role;
CREATE TEMP TABLE quarantine266_guest_submission(sid uuid);GRANT SELECT,INSERT ON quarantine266_guest_submission TO service_role;
SET LOCAL ROLE service_role;
INSERT INTO quarantine266_guest SELECT * FROM public.create_guest_session((SELECT branch FROM backend258_branch));
INSERT INTO quarantine266_guest_submission SELECT public.create_guest_submission(session_id,access_token,'photo_print') FROM quarantine266_guest;
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name,metadata) SELECT 'order-files','walk-in/'||session_id||'/'||sid||'/1','{"size":2048,"mimetype":"image/jpeg"}' FROM quarantine266_guest CROSS JOIN quarantine266_guest_submission;
SET LOCAL ROLE service_role;
INSERT INTO quarantine266_results SELECT 'staged',public.claim_guest_unregistered_staged_upload_cleanup(session_id,access_token,sid,'walk-in/'||session_id||'/'||sid||'/1') FROM quarantine266_guest CROSS JOIN quarantine266_guest_submission;
SELECT is((SELECT result->>'status' FROM quarantine266_results WHERE label='staged'),'retryable','unregistered legacy Guest bytes await qualified provenance');
SELECT ok(NOT (SELECT result ? 'original_object_path' OR result ? 'preview_object_path' FROM quarantine266_results WHERE label='staged'),'unregistered legacy response cannot dispatch path-only removal');
CREATE TEMP TABLE quarantine266_missing(sid uuid);
INSERT INTO quarantine266_missing SELECT public.create_guest_submission(session_id,access_token,'photo_print') FROM quarantine266_guest;
INSERT INTO quarantine266_results SELECT 'missing-staged',public.claim_guest_unregistered_staged_upload_cleanup(session_id,access_token,(SELECT sid FROM quarantine266_missing),'walk-in/'||session_id||'/'||(SELECT sid FROM quarantine266_missing)||'/1') FROM quarantine266_guest;
SELECT is((SELECT result->>'status' FROM quarantine266_results WHERE label='missing-staged'),'retryable','missing catalog object is unknown physical state');
RESET ROLE;
SELECT is((SELECT count(*) FROM storage.objects WHERE bucket_id='order-files'),2::bigint,'all synthetic catalog rows retained; no provider operation');
SELECT ok((SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control),'cleanup controls remain disabled');
SELECT * FROM finish();ROLLBACK;
