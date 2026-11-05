-- Special query_canceled is excluded from WHEN OTHERS: prove scope rollback.
BEGIN;
CREATE TEMP TABLE fix04_cancel_marker(id integer);
DO $temp$ DECLARE ns name; BEGIN SELECT nspname INTO STRICT ns FROM pg_namespace WHERE oid=pg_my_temp_schema(); EXECUTE format('GRANT USAGE ON SCHEMA %I TO swiftpress_file_analysis_owner',ns); END $temp$;
SET LOCAL SESSION AUTHORIZATION postgres;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(3);
INSERT INTO public.branches(id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000000730001', 'Print Closure Branch 073', 'Closure Address 073', true);

INSERT INTO auth.users(id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
VALUES
  ('00000000-0000-0000-0000-000000730011', 'authenticated', 'authenticated', 'closure-073@example.invalid', '', now(), '{}', '{}', now(), now()),
  ('00000000-0000-0000-0000-000000730012', 'authenticated', 'authenticated', 'other-073@example.invalid', '', now(), '{}', '{}', now(), now());
INSERT INTO public.profiles(id, full_name, role, branch_id, is_active)
VALUES
  ('00000000-0000-0000-0000-000000730011', 'Closure Customer 073', 'customer', NULL, true),
  ('00000000-0000-0000-0000-000000730012', 'Other Customer 073', 'customer', NULL, true);

INSERT INTO public.order_submissions(id, branch_id, customer_id, service_code, order_type, status, paper_size, colored_paper_stock, quantity, subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at)
VALUES
  ('00000000-0000-0000-0000-000000730101', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'bw_print', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now()),
  ('00000000-0000-0000-0000-000000730102', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'colored_print', 'registered', 'draft', 'a4', 'c2s_glossy_150', 1, 0, 0, 0, 0, now()),
  ('00000000-0000-0000-0000-000000730103', '00000000-0000-0000-0000-000000730001', '00000000-0000-0000-0000-000000730011', 'book_binding', 'registered', 'draft', 'a4', NULL, 1, 0, 0, 0, 0, now());

INSERT INTO public.order_files(id, submission_id, file_sequence, storage_scope, original_file_name, mime_type, extension, size_bytes, sha256_hex, canonical_sha256_hex, original_bucket, original_object_path, page_count, validation_status)
VALUES
  ('00000000-0000-0000-0000-000000730201', '00000000-0000-0000-0000-000000730101', 1, 'registered', 'bw-073.pdf', 'application/pdf', 'pdf', 1024, repeat('b', 64), repeat('b', 64), 'order-files', 'test/073/bw.pdf', 3, 'valid'),
  ('00000000-0000-0000-0000-000000730202', '00000000-0000-0000-0000-000000730102', 1, 'registered', 'colored-073.pdf', 'application/pdf', 'pdf', 1024, repeat('c', 64), repeat('c', 64), 'order-files', 'test/073/colored.pdf', 3, 'valid'),
  ('00000000-0000-0000-0000-000000730203', '00000000-0000-0000-0000-000000730103', 1, 'registered', 'book-073.pdf', 'application/pdf', 'pdf', 1024, repeat('d', 64), repeat('d', 64), 'order-files', 'test/073/book.pdf', 3, 'valid');

INSERT INTO public.file_analyses(id,file_id,service_code,status,engine_version,summary,started_at,worker_id,attempt_count,lease_expires_at) VALUES ('00000000-0000-0000-0000-000000730301','00000000-0000-0000-0000-000000730201','bw_print','processing','sp-stab-profile','{}',now(),'sp-stab-worker',1,clock_timestamp()+interval '10 minutes'),('00000000-0000-0000-0000-000000730302','00000000-0000-0000-0000-000000730202','colored_print','processing','sp-stab-profile','{}',now(),'sp-stab-worker',1,clock_timestamp()+interval '10 minutes'),('00000000-0000-0000-0000-000000730303','00000000-0000-0000-0000-000000730203','book_binding','processing','sp-stab-profile','{}',now(),'sp-stab-worker',1,clock_timestamp()+interval '10 minutes');

CREATE FUNCTION pg_temp.fix04_query_cancel(p_page integer) RETURNS boolean LANGUAGE plpgsql AS $fault$
BEGIN
 IF p_page=2 THEN
  IF current_setting('plan_cache_mode')<>'force_generic_plan' THEN RAISE EXCEPTION 'Fault not reached in scoped mode'; END IF;
  RAISE EXCEPTION 'Synthetic query cancellation inside page persistence' USING ERRCODE='57014';
 END IF;
 RETURN true;
END $fault$;
REVOKE ALL ON FUNCTION pg_temp.fix04_query_cancel(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION pg_temp.fix04_query_cancel(integer) TO swiftpress_file_analysis_owner;
ALTER TABLE public.file_page_analyses ADD CONSTRAINT fix04_query_cancel CHECK(pg_temp.fix04_query_cancel(page_number));
SET LOCAL plan_cache_mode=force_custom_plan;
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION authenticator; SET LOCAL ROLE service_role; SET LOCAL request.jwt.claims='{"role":"service_role"}';

DO $catch$ DECLARE actual text:='00000'; BEGIN
 BEGIN PERFORM public.complete_registered_customer_file_analysis_attempt('00000000-0000-0000-0000-000000730301','sp-stab-worker',3,'{"algorithm_version":"bw-printable-visual-v8"}'::jsonb,'[{"page_number":1,"coverage_tier_id":"029fe89a-4c9c-4ddb-80aa-639a4b0717c4","has_graphic":true,"black_coverage_pct":7,"colored_coverage_pct":0,"analysis_payload":{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}},{"page_number":2,"coverage_tier_id":"029fe89a-4c9c-4ddb-80aa-639a4b0717c4","has_graphic":true,"black_coverage_pct":7,"colored_coverage_pct":0,"analysis_payload":{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}},{"page_number":3,"coverage_tier_id":"029fe89a-4c9c-4ddb-80aa-639a4b0717c4","has_graphic":true,"black_coverage_pct":7,"colored_coverage_pct":0,"analysis_payload":{"algorithm_version":"bw-printable-visual-v8","is_blank":false,"commercial_coverage_pct":35,"visual_content_union_pct":10,"logo_coverage_pct":1,"visual_only":false,"visual_content_state":"DETECTED","visual_surcharge_tier":"QUARTER_VISUAL","logo_state":"DETECTED"}}]'::jsonb); EXCEPTION WHEN query_canceled THEN GET STACKED DIAGNOSTICS actual=RETURNED_SQLSTATE; END;
 IF actual<>'57014' THEN RAISE EXCEPTION 'Query-cancel SQLSTATE lost'; END IF;
END $catch$;
SELECT pass('query cancellation preserves57014 through scoped persistence');
SELECT is(current_setting('plan_cache_mode'),'force_custom_plan','query cancellation restores caller planner mode');
RESET ROLE; SET LOCAL SESSION AUTHORIZATION DEFAULT; SET LOCAL SESSION AUTHORIZATION postgres;

SELECT ok((SELECT count(*) FROM public.file_page_analyses WHERE file_analysis_id='00000000-0000-0000-0000-000000730301')=0 AND (SELECT status='processing' AND worker_id='sp-stab-worker' AND total_pages IS NULL FROM public.file_analyses WHERE id='00000000-0000-0000-0000-000000730301'),'query cancellation rolls back all pages and false finality');
SELECT * FROM finish();
ROLLBACK;
