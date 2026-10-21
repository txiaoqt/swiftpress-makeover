-- MR-02 protected Registered release regression; rollback-only synthetic fixtures.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000213001','Release synthetic branch','Test 213',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7) day) WHERE id='00000000-0000-4000-8000-000000213001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES('00000000-0000-4000-8000-000000213011','authenticated','authenticated','release212@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000213011','Release owner','customer',true);
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,branch_locked_at) VALUES('00000000-0000-4000-8000-000000213021','00000000-0000-4000-8000-000000213001','00000000-0000-4000-8000-000000213011','colored_print','registered','draft','a4',1,now());
CREATE TEMP TABLE release_guest213(session_id uuid,access_token text,submission_id uuid);
GRANT SELECT,INSERT,UPDATE ON release_guest213 TO service_role;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO release_guest213(session_id,access_token) SELECT session_id,access_token FROM public.create_guest_session('00000000-0000-4000-8000-000000213001');
UPDATE release_guest213 SET submission_id=public.create_guest_submission(session_id,access_token,'colored_print');
RESET ROLE;
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT file_id,submission_id,1,scope::public.storage_scope,'release-fixture.pdf','application/pdf','pdf',1024,repeat('a',64),repeat('a',64),'order-files','test/213/release-'||file_id||'.pdf',1,'valid' FROM (VALUES
('00000000-0000-4000-8000-000000213031'::uuid,'00000000-0000-4000-8000-000000213021'::uuid,'registered'),
('00000000-0000-4000-8000-000000213032'::uuid,(SELECT submission_id FROM release_guest213),'walk_in_temporary')) f(file_id,submission_id,scope);
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at,worker_id,attempt_count,lease_expires_at) VALUES
('00000000-0000-4000-8000-000000213041','00000000-0000-4000-8000-000000213031','colored_print','processing','afa-release-check','{}',now(),'owned-worker',2,now()+interval '2 minutes'),
('00000000-0000-4000-8000-000000213042','00000000-0000-4000-8000-000000213032','colored_print','processing','afa-release-check','{}',now(),'owned-worker',2,now()+interval '2 minutes');

INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,branch_locked_at) VALUES
('00000000-0000-4000-8000-000000213022','00000000-0000-4000-8000-000000213001','00000000-0000-4000-8000-000000213011','colored_print','registered','draft','a4',1,now()),
('00000000-0000-4000-8000-000000213023','00000000-0000-4000-8000-000000213001','00000000-0000-4000-8000-000000213011','colored_print','registered','expired','a4',1,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status)
SELECT f.id,f.submission_id,1,'registered','release.pdf','application/pdf','pdf',1024,repeat('b',64),repeat('b',64),'order-files','test/213/'||f.id||'.pdf',1,'valid' FROM (VALUES
('00000000-0000-4000-8000-000000213033'::uuid,'00000000-0000-4000-8000-000000213022'::uuid),
('00000000-0000-4000-8000-000000213034'::uuid,'00000000-0000-4000-8000-000000213023'::uuid)) f(id,submission_id);
INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at,worker_id,attempt_count,lease_expires_at) VALUES
('00000000-0000-4000-8000-000000213043','00000000-0000-4000-8000-000000213033','colored_print','processing','afa-release-check','{}',now(),'owned-worker',1,now()+interval '2 minutes'),
('00000000-0000-4000-8000-000000213044','00000000-0000-4000-8000-000000213034','colored_print','processing','afa-release-check','{}',now(),'owned-worker',2,now()+interval '2 minutes');
CREATE TEMP TABLE release_before213 AS SELECT id,to_jsonb(a) AS state FROM public.file_analyses a WHERE id IN ('00000000-0000-4000-8000-000000213041','00000000-0000-4000-8000-000000213042','00000000-0000-4000-8000-000000213044');
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213041','wrong-worker'),'{"released":false,"canceled_submission_id":null}'::jsonb,'wrong Registered owner returns unchanged failure contract');
RESET ROLE;
SELECT is((SELECT to_jsonb(a) FROM public.file_analyses a WHERE id='00000000-0000-4000-8000-000000213041'),(SELECT state FROM release_before213 WHERE id='00000000-0000-4000-8000-000000213041'),'wrong owner cannot mutate analysis');
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213041','owned-worker'),'{"released":true,"canceled_submission_id":null}'::jsonb,'owned Registered claim releases');
RESET ROLE;
SELECT is((SELECT status::text FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213041'),'queued','Registered release requeues');
SELECT ok((SELECT worker_id IS NULL AND lease_expires_at IS NULL FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213041'),'ownership-clearing trigger removes worker and lease');
SELECT is((SELECT attempt_count FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213041'),1,'Registered attempt count decreases from 2 to 1');
SELECT ok((SELECT engine_version IS NULL AND started_at IS NULL AND completed_at IS NULL AND error_code IS NULL AND error_message IS NULL FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213041'),'requeue resets existing processing metadata');
CREATE TEMP TABLE release_after213 AS SELECT to_jsonb(a) state FROM public.file_analyses a WHERE id='00000000-0000-4000-8000-000000213041';
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213041','owned-worker')->>'released','false','duplicate release returns false');
RESET ROLE;
SELECT is((SELECT to_jsonb(a) FROM public.file_analyses a WHERE id='00000000-0000-4000-8000-000000213041'),(SELECT state FROM release_after213),'duplicate release does not corrupt queued state or consume attempt');
-- Real protected re-claim/release cycle, with oldest synthetic queue timestamp.
UPDATE public.file_analyses SET created_at='2000-01-01T00:00:00Z' WHERE id='00000000-0000-4000-8000-000000213041';
CREATE TEMP TABLE reclaimed213(context jsonb);
GRANT INSERT,SELECT ON reclaimed213 TO service_role;
SET LOCAL ROLE service_role;
INSERT INTO reclaimed213 SELECT public.claim_next_registered_customer_file_analysis('new-owner','afa-release-check','document',120,3);
RESET ROLE;
SELECT is((SELECT context->>'analysis_id' FROM reclaimed213),'00000000-0000-4000-8000-000000213041','protected claim reacquires released Registered analysis');
SELECT is((SELECT context->>'attempt_count' FROM reclaimed213),'2','claim counts one new owned attempt');
CREATE TEMP TABLE reclaimed_state213 AS SELECT to_jsonb(a) state FROM public.file_analyses a WHERE id='00000000-0000-4000-8000-000000213041';
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213041','owned-worker')->>'released','false','stale previous owner cannot release a new live claim');
RESET ROLE;
SELECT is((SELECT to_jsonb(a) FROM public.file_analyses a WHERE id='00000000-0000-4000-8000-000000213041'),(SELECT state FROM reclaimed_state213),'stale owner leaves new live claim untouched');
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213041','new-owner')->>'released','true','new owner releases protected re-claim');
RESET ROLE;
SELECT ok((SELECT status='queued' AND attempt_count=1 AND worker_id IS NULL AND lease_expires_at IS NULL FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213041'),'re-claim and controlled release preserve bounded attempt budget');

SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213043','owned-worker')->>'released','true','one remaining attempt safely releases');
RESET ROLE;
SELECT is((SELECT attempt_count FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213043'),0,'one-to-zero attempt restoration remains nonnegative');
-- Explicit floor regression: a synthetic zero-attempt processing row must not go negative.
UPDATE public.file_analyses SET status='processing',worker_id='owned-worker',lease_expires_at=now()+interval '2 minutes',started_at=now(),engine_version='afa-release-check' WHERE id='00000000-0000-4000-8000-000000213043';
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213043','owned-worker')->>'released','true','zero-attempt floor releases safely');
RESET ROLE;
SELECT is((SELECT attempt_count FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213043'),0,'GREATEST floor cannot make attempts negative');
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213044','owned-worker'),'{"released":true,"canceled_submission_id":"00000000-0000-4000-8000-000000213023"}'::jsonb,'expired submission preserves cancellation result');
RESET ROLE;
SELECT ok((SELECT status='failed' AND error_code='canceled' AND completed_at IS NOT NULL AND worker_id IS NULL AND lease_expires_at IS NULL AND attempt_count=2 FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213044'),'cancellation preserves terminal state and budget while clearing ownership');
SET LOCAL ROLE service_role;
SELECT is(public.release_registered_customer_file_analysis_attempt('00000000-0000-4000-8000-000000213044','owned-worker')->>'released','false','stale canceled release returns false');
SELECT is(public.release_guest_file_analysis_attempt('00000000-0000-4000-8000-000000213042','wrong-worker')->>'released','false','Guest wrong-owner contract unchanged');
RESET ROLE;
SELECT is((SELECT to_jsonb(a) FROM public.file_analyses a WHERE id='00000000-0000-4000-8000-000000213042'),(SELECT state FROM release_before213 WHERE id='00000000-0000-4000-8000-000000213042'),'wrong Guest owner cannot mutate analysis');
SET LOCAL ROLE service_role;
SELECT is(public.release_guest_file_analysis_attempt('00000000-0000-4000-8000-000000213042','owned-worker')->>'released','true','Guest owned release contract unchanged');
RESET ROLE;
SELECT ok((SELECT status='queued' AND attempt_count=1 AND worker_id IS NULL AND lease_expires_at IS NULL FROM public.file_analyses WHERE id='00000000-0000-4000-8000-000000213042'),'Guest release restores budget and clears ownership');
SELECT ok(has_function_privilege('service_role','public.release_registered_customer_file_analysis_attempt(uuid,text)','EXECUTE') AND NOT has_function_privilege('authenticated','public.release_registered_customer_file_analysis_attempt(uuid,text)','EXECUTE') AND NOT has_function_privilege('anon','public.release_registered_customer_file_analysis_attempt(uuid,text)','EXECUTE'),'release privileges remain worker-only');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),41::bigint,'public base-table contract stays 41');
SELECT * FROM finish();
ROLLBACK;
