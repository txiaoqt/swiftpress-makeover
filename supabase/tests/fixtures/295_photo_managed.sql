-- Executed by 295_photo_managed.mjs against an explicitly owned QA stack.
-- Real provider operations cannot share the SQL rollback transaction. The
-- harness commits only synthetic fixture lifecycle boundaries and retains their
-- genuine objects for review; failure injection itself is transaction-safe.
BEGIN;
SET search_path=extensions,public,pg_catalog;
SELECT plan(29);
CREATE TEMP TABLE photo295 AS SELECT :'sid'::uuid sid, :'original'::uuid original,
 NULL::uuid current_file, NULL::text path, :'stale_path'::text stale_path,
 :'stale_attempt'::uuid stale_attempt, :'owner'::uuid owner;
GRANT SELECT,UPDATE ON photo295 TO authenticated,service_role;
SELECT ok(EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=:'original_attempt'::uuid
 AND submission_id=:'sid'::uuid AND managed),'Photo A gets a real protected managed attempt reservation');
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',:'owner')::text,false);
SET ROLE authenticated;
SELECT public.set_registered_customer_photo_print_configuration(sid,'package','package_2x2',NULL,2,'[]'::jsonb,NULL) IS NOT NULL FROM photo295;
SELECT is((public.calculate_registered_customer_photo_print_cost(sid)->>'total_amount')::numeric,100::numeric,'A has a real calculated authoritative quote') FROM photo295;
RESET ROLE;
CREATE FUNCTION pg_temp.photo295_fail_retirement() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN RAISE EXCEPTION 'Injected retirement failure' USING ERRCODE='PZ295';END $f$;
CREATE TRIGGER photo295_fail_retirement BEFORE UPDATE OF deleted_at ON public.order_files
 FOR EACH ROW WHEN (NEW.id=:'original'::uuid) EXECUTE FUNCTION pg_temp.photo295_fail_retirement();
SELECT set_config('request.jwt.claims','{"role":"service_role"}',false);SET ROLE service_role;
SELECT throws_ok(format('SELECT public.prepare_registered_customer_draft_file_removal(%L,%L,%L)',owner,sid,original),'PZ295','Injected retirement failure','failure after invalidation rolls back the whole protected operation') FROM photo295;
RESET ROLE;DROP TRIGGER photo295_fail_retirement ON public.order_files;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),100::numeric,'rejected removal retains the full previous quote');
SELECT ok((SELECT deleted_at IS NULL FROM public.order_files WHERE id=(SELECT original FROM photo295)),'rejected removal retains the active file');
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id=(SELECT sid FROM photo295)),1::bigint,'rejected removal retains cost items');
SET ROLE service_role;
SELECT is(public.prepare_registered_customer_draft_file_removal('00000000-0000-4000-8000-000000295012',sid,original)->>'status','protected','foreign customer removal is rejected') FROM photo295;
SELECT is(public.prepare_registered_customer_draft_file_removal(owner,sid,original)->>'status','logical_removed','priced Photo A can be logically removed') FROM photo295;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.submission_cost_items WHERE submission_id=(SELECT sid FROM photo295)),0::bigint,'all dependent cost items are invalidated');
SELECT ok((SELECT total_amount=0 AND subtotal_amount=0 AND addon_amount=0 AND finishing_amount=0 AND photo_option_id IS NULL AND photo_material IS NULL AND quantity=1 AND total_pages IS NULL AND calculation_snapshot='{}'::jsonb FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),'dependent configuration, totals and snapshots are reset atomically');
SELECT ok((SELECT deleted_at IS NOT NULL AND deletion_reason='customer_removed_before_proceed' AND original_object_path IS NOT NULL FROM public.order_files WHERE id=(SELECT original FROM photo295)),'quarantined identity survives logical removal');
SET ROLE service_role;
SELECT is(has_schema_privilege('service_role','swiftpress_file_retention','USAGE'),false,'service callers cannot reach private cleanup authority');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',:'owner')::text,false);SET ROLE authenticated;
SELECT ok((public.get_registered_customer_upload_context(sid)->>'can_upload_more')::boolean,'quarantined file does not consume active Photo capacity') FROM photo295;
-- The genuine stale managed ticket has already reserved sequence 2. Allocation
-- must advance past BOTH the retained original and that reservation.
SELECT is((public.get_registered_customer_upload_context(sid)->>'next_file_sequence')::integer,3,'replacement generation advances beyond retained original and pending attempts') FROM photo295;
RESET ROLE;
SELECT ok(EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=(SELECT stale_attempt FROM photo295) AND managed),'earlier replacement candidate has a genuine managed reservation');
-- Deferred managed-identity guards run at commit. Restore the real harness's
-- service context after the explicitly authenticated authorization assertions.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',false);
COMMIT;
-- PHOTO295_PROVIDER_REPLACEMENT
-- Harness now admits/uploads B, after committed removal, and supplies its path
-- and attempt. No fabricated receipt, direct object insert or writer bypass.
BEGIN;
UPDATE photo295 SET path=:'replacement_path';
SELECT ok(:'replacement_attempt'::uuid<>(SELECT stale_attempt FROM photo295) AND :'replacement_path'<>(SELECT stale_path FROM photo295),'newer replacement gets a different immutable identity');
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',:'owner')::text,false);SET ROLE authenticated;
SELECT throws_ok(format('SELECT public.register_managed_registered_draft_file(%L)',stale_attempt),'PT409','Photo admission predates explicit file removal','older interrupted attempt is fenced after removal') FROM photo295;
-- A direct Storage write remains forbidden even for the fresh managed ticket;
-- only the accepted writer can supply its exact provider receipt.
SELECT ok(NOT public.can_stage_registered_customer_storage_object(path),'fresh managed generation cannot bypass the exclusive writer') FROM photo295;
SELECT throws_ok(format('SELECT public.register_registered_customer_staged_file(%L,%L)',stale_path,'test295-stale.png'),'42501',NULL,'late legacy registration cannot make an old managed attempt active') FROM photo295;
UPDATE photo295 SET current_file=public.register_managed_registered_draft_file(:'replacement_attempt'::uuid);
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_files WHERE submission_id=(SELECT sid FROM photo295) AND deleted_at IS NULL),1::bigint,'exactly one Photo is active');
SELECT ok((SELECT original<>current_file AND path<>stale_path FROM photo295),'file IDs and storage generations are never reused');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',false);
COMMIT;
-- PHOTO295_PROVIDER_VALIDATION
-- Validator reads the genuinely registered B and its actual provider bytes.
BEGIN;
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub',:'owner')::text,false);SET ROLE authenticated;
SELECT public.set_registered_customer_photo_print_configuration(sid,'package','package_2x2',NULL,3,'[]'::jsonb,NULL) IS NOT NULL FROM photo295;
SELECT is((public.calculate_registered_customer_photo_print_cost(sid)->>'total_amount')::numeric,150::numeric,'replacement B is repriced by the protected calculator') FROM photo295;
RESET ROLE;
SELECT is((SELECT calculation_snapshot->'file'->>'id' FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),(SELECT current_file::text FROM photo295),'new pricing binds the replacement file identity');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',false);SET ROLE service_role;
SELECT is(public.prepare_registered_customer_draft_file_removal(owner,sid,original)->>'status','logical_removed','replayed removal remains idempotent for the old exact file') FROM photo295;
RESET ROLE;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT sid FROM photo295)),150::numeric,'old removal cannot invalidate a newer quote');
SELECT is(has_function_privilege('anon','public.prepare_registered_customer_draft_file_removal(uuid,uuid,uuid)','EXECUTE'),false,'anonymous roles gain no mutation access');
SELECT is(has_function_privilege('authenticated','public.customer_draft_file_removal_core(text,text,uuid,uuid,text,uuid,uuid)','EXECUTE'),false,'customers cannot execute the private removal core');
SELECT is(has_function_privilege('service_role','public.guard_private_photo_removal_update()','EXECUTE'),false,'new authority guard exposes no callable public mutation path');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolbypassrls AND NOT rolsuper FROM pg_roles WHERE rolname='swiftpress_file_removal_owner'),'removal owner remains a non-login non-bypass private role');
SELECT * FROM finish();
COMMIT;
