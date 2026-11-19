-- Managed writer: run through ../fixtures/295_photo_managed.mjs. It supplies
-- genuine provider uploads and validation between committed fixture phases.
-- No managed receipts or Storage catalog entries are synthesized by this test.
\set ON_ERROR_STOP on
\if :{?photo295_managed}
\ir ../fixtures/295_photo_managed.sql
\else
-- Independently retained legacy-mode coverage. Never disable an accepted writer
-- to select this path; use a separately owned, unactivated legacy environment.
SELECT writer_boundary_enabled AS photo295_writer_active
 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton \gset
\if :photo295_writer_active
\echo SQL295 requires genuine managed fixtures. Run: node supabase/tests/fixtures/295_photo_managed.mjs PRIVATE_QA_CONFIG NEW_EVIDENCE_DIRECTORY
DO $fixture$ BEGIN
 RAISE EXCEPTION 'SQL295 requires genuine managed fixtures; use 295_photo_managed.mjs'
 USING ERRCODE='55000';
END $fixture$;
\endif
BEGIN;CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;SET LOCAL search_path=extensions,public,pg_catalog;SELECT no_plan();
-- Current active branch established using the actual protected onboarding path.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000029501'||n)::uuid,'authenticated','authenticated','backend-295-'||n||'@example.invalid','',now(),
 CASE WHEN n=3 THEN '{"swiftpress_staff_invitation_generation":"00000000-0000-4000-8000-000000295112"}'::jsonb ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(2,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) SELECT '00000000-0000-4000-8000-000000295012','Synthetic super','super_admin',true WHERE NOT EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active);
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',(SELECT id FROM public.profiles WHERE role='super_admin' AND is_active LIMIT 1))::text,true);
CREATE TEMP TABLE backend295_branch(branch uuid);
GRANT SELECT,INSERT ON backend295_branch TO authenticated,service_role;
SET LOCAL ROLE authenticated;
INSERT INTO backend295_branch SELECT public.create_branch_with_invited_admin('Backend 295 synthetic','Synthetic',
 '00000000-0000-4000-8000-000000295013','Synthetic branch admin','00000000-0000-4000-8000-000000295112');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000295013',branch,
 '00000000-0000-4000-8000-000000295112','00000000-0000-4000-8000-000000295211',action)
 FROM backend295_branch CROSS JOIN unnest(ARRAY['accepted','setup','signout']) action;
SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000295013',branch,
 '00000000-0000-4000-8000-000000295112','00000000-0000-4000-8000-000000295212','login') FROM backend295_branch;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000295010','authenticated','authenticated','backend295@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-4000-8000-000000295010','Synthetic customer','customer',true);
UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day)
 WHERE id=(SELECT branch FROM backend295_branch);

-- SQL metadata fixtures only. Actual Auth/Storage/validator/browser evidence is
-- recorded separately; these rows do not claim physical uploads or finality.
CREATE TEMP TABLE photo295(sid uuid,original uuid,current_file uuid,path text,stale_path text);
GRANT SELECT,INSERT,UPDATE ON photo295 TO authenticated,service_role;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000295010"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO photo295(sid) SELECT public.create_registered_customer_submission((SELECT branch FROM backend295_branch),'photo_print');
UPDATE photo295 SET path=public.get_registered_customer_upload_context(sid)->>'next_storage_object_name';
SELECT ok(public.admit_registered_draft_write(sid,path) IS NOT NULL,'Photo A gets a real protected attempt reservation') FROM photo295;
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) SELECT 'order-files',path,'00000000-0000-4000-8000-000000295010','{"size":1024,"mimetype":"image/png"}' FROM photo295;
SET LOCAL ROLE authenticated;
UPDATE photo295 SET original=public.register_registered_customer_staged_file(path,'test295-A.png');RESET ROLE;
UPDATE public.order_files SET validation_status='valid',page_count=1,sha256_hex=repeat('a',64) WHERE id=(SELECT original FROM photo295);
SET LOCAL ROLE authenticated;
SELECT public.set_registered_customer_photo_print_configuration(sid,'package','package_2x2',NULL,2,'[]'::jsonb,NULL) IS NOT NULL FROM photo295;
SELECT is((public.calculate_registered_customer_photo_print_cost(sid)->>'total_amount')::numeric,100::numeric,'A has a real calculated authoritative quote') FROM photo295;
RESET ROLE;

CREATE FUNCTION pg_temp.photo295_fail_retirement() RETURNS trigger LANGUAGE plpgsql AS $f$ BEGIN RAISE EXCEPTION 'Injected retirement failure' USING ERRCODE='PZ295';END $f$;
CREATE TRIGGER photo295_fail_retirement BEFORE UPDATE OF deleted_at ON public.order_files FOR EACH ROW WHEN (NEW.original_file_name='test295-A.png') EXECUTE FUNCTION pg_temp.photo295_fail_retirement();
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
SELECT throws_ok(format('SELECT public.prepare_registered_customer_draft_file_removal(%L,%L,%L)','00000000-0000-4000-8000-000000295010',sid,original),'PZ295','Injected retirement failure','failure after invalidation rolls back the whole protected operation') FROM photo295;
RESET ROLE;
DROP TRIGGER photo295_fail_retirement ON public.order_files;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),100::numeric,'rejected removal retains the full previous quote');
SELECT ok((SELECT deleted_at IS NULL FROM public.order_files WHERE id=(SELECT original FROM photo295)),'rejected removal retains the active file');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id=(SELECT sid FROM photo295)),1::bigint,'rejected removal retains cost items');

SET LOCAL ROLE service_role;
SELECT is(public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000295012',sid,original)->>'status','protected','foreign customer removal is rejected') FROM photo295;
SELECT is(public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000295010',sid,original)->>'status','logical_removed','priced Photo A can be logically removed') FROM photo295;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id=(SELECT sid FROM photo295)),0::bigint,'all dependent cost items are invalidated');
SELECT ok((SELECT total_amount=0 AND subtotal_amount=0 AND addon_amount=0 AND finishing_amount=0 AND photo_option_id IS NULL AND photo_material IS NULL AND quantity=1 AND total_pages IS NULL AND calculation_snapshot='{}'::jsonb FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),'dependent configuration, totals and snapshots are reset atomically');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed' AND original_object_path IS NOT NULL FROM public.order_files WHERE id=(SELECT original FROM photo295)),'quarantined identity survives logical removal');
SET LOCAL ROLE service_role;
SELECT is(has_schema_privilege('service_role','swiftpress_file_retention','USAGE'),false,'service callers cannot reach private cleanup authority');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000295010"}',true);SET LOCAL ROLE authenticated;
SELECT ok((public.get_registered_customer_upload_context(sid)->>'can_upload_more')::boolean,'quarantined file does not consume active Photo capacity') FROM photo295;
SELECT is((public.get_registered_customer_upload_context(sid)->>'next_file_sequence')::integer,2,'replacement generation advances beyond the retained original') FROM photo295;
UPDATE photo295 SET stale_path=public.get_registered_customer_upload_context(sid)->>'next_storage_object_name';
SELECT ok(public.admit_registered_draft_write(sid,stale_path) IS NOT NULL,'first replacement attempt is admitted') FROM photo295;
UPDATE photo295 SET path=public.get_registered_customer_upload_context(sid)->>'next_storage_object_name';
SELECT ok(public.admit_registered_draft_write(sid,path) IS NOT NULL,'newer replacement gets a different immutable identity') FROM photo295;
SELECT ok(NOT public.can_stage_registered_customer_storage_object(stale_path),'older interrupted attempt is fenced when a newer attempt is admitted') FROM photo295;
SELECT ok(public.can_stage_registered_customer_storage_object(path),'only the latest reserved generation is admissible') FROM photo295;
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) SELECT 'order-files',stale_path,'00000000-0000-4000-8000-000000295010','{"size":1024,"mimetype":"image/png"}' FROM photo295;
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.register_registered_customer_staged_file(%L,%L)',stale_path,'test295-stale.png'),'42501',NULL,'late bytes for an old attempt cannot become active') FROM photo295;
RESET ROLE;
INSERT INTO storage.objects(bucket_id,name,owner_id,metadata) SELECT 'order-files',path,'00000000-0000-4000-8000-000000295010','{"size":1024,"mimetype":"image/png"}' FROM photo295;
SET LOCAL ROLE authenticated;
UPDATE photo295 SET current_file=public.register_registered_customer_staged_file(path,'test295-B.png');RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files WHERE submission_id=(SELECT sid FROM photo295) AND deleted_at IS NULL),1::bigint,'exactly one Photo is active');
SELECT ok((SELECT original<>current_file AND path<>stale_path FROM photo295),'file IDs and storage generations are never reused');
UPDATE public.order_files SET validation_status='valid',page_count=1,sha256_hex=repeat('b',64) WHERE id=(SELECT current_file FROM photo295);
SELECT set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000295010"}',true);SET LOCAL ROLE authenticated;
SELECT public.set_registered_customer_photo_print_configuration(sid,'package','package_2x2',NULL,3,'[]'::jsonb,NULL) IS NOT NULL FROM photo295;
SELECT is((public.calculate_registered_customer_photo_print_cost(sid)->>'total_amount')::numeric,150::numeric,'replacement B is repriced by the protected calculator') FROM photo295;
RESET ROLE;
SELECT is((SELECT calculation_snapshot->'file'->>'id' FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),(SELECT current_file::text FROM photo295),'new pricing binds the replacement file identity');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);SET LOCAL ROLE service_role;
SELECT is(public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000295010',sid,original)->>'status','logical_removed','replayed removal remains idempotent for the old exact file') FROM photo295;
RESET ROLE;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),150::numeric,'old removal cannot invalidate a newer quote');
SELECT is(has_function_privilege('anon','public.prepare_registered_customer_draft_file_removal(uuid,uuid,uuid)','EXECUTE'),false,'anonymous roles gain no mutation access');
SELECT is(has_function_privilege('authenticated','public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)','EXECUTE'),false,'customers cannot execute the private removal core');
SELECT is(has_function_privilege('service_role','public.guard_private_photo_removal_update()','EXECUTE'),false,'new authority guard exposes no callable public mutation path');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolbypassrls AND NOT rolsuper FROM pg_roles WHERE rolname='swiftpress_file_removal_owner'),'removal owner remains a non-login non-bypass private role');
SELECT * FROM finish();ROLLBACK;
\endif

