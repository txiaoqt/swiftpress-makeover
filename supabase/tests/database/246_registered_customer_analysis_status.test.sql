BEGIN; SET LOCAL statement_timeout='3s'; SET LOCAL search_path=extensions,public,pg_catalog; SELECT plan(9);
INSERT INTO public.branches (id, name, address, is_active)
VALUES ('00000000-0000-0000-0000-000000700001', 'B&W Finalizer Branch 070', 'Finalizer Address 070', true);

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000700011', 'authenticated', 'authenticated',
  'bw-finalizer-070@example.invalid', '', now(), '{}', '{}', now(), now()
);

INSERT INTO public.profiles (id, full_name, role, branch_id, is_active)
VALUES ('00000000-0000-0000-0000-000000700011', 'B&W Finalizer Customer 070', 'customer', NULL, true);

INSERT INTO public.order_submissions (
  id, branch_id, customer_id, service_code, order_type, status, paper_size, quantity,
  subtotal_amount, finishing_amount, addon_amount, total_amount, branch_locked_at
) VALUES (
  '00000000-0000-0000-0000-000000700101',
  '00000000-0000-0000-0000-000000700001',
  '00000000-0000-0000-0000-000000700011',
  'book_binding', 'registered', 'draft', 'a4', 1, 0, 0, 0, 0, now()
);

INSERT INTO public.order_files (
  id, submission_id, file_sequence, storage_scope, original_file_name, mime_type,
  extension, size_bytes, sha256_hex, canonical_sha256_hex, original_bucket,
  original_object_path, page_count, validation_status
) VALUES (
  '00000000-0000-0000-0000-000000700201',
  '00000000-0000-0000-0000-000000700101', 1, 'registered', 'bw-finalizer-070.pdf',
  'application/pdf', 'pdf', 4096, repeat('7', 64), repeat('7', 64),
  'order-files', 'test/070/private.pdf', 1, 'valid'
);

INSERT INTO public.file_analyses (
  id, file_id, service_code, status, engine_version, total_pages, summary,
  started_at, completed_at
) VALUES (
  '00000000-0000-0000-0000-000000700301',
  '00000000-0000-0000-0000-000000700201', 'book_binding', 'queued', NULL, NULL,
  '{}'::jsonb, NULL, NULL
);


INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-0000-0000-000000700012','authenticated','authenticated','status-other@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES('00000000-0000-0000-0000-000000700012','Other status customer','customer',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000700011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_registered_customer_file_analysis_status('00000000-0000-0000-0000-000000700101')#>>'{files,0,analysis,status}','queued','own queued analysis status');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000700012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_file_analysis_status('00000000-0000-0000-0000-000000700101')$$,'P0002','SwiftPress Registered-Customer analysis status is unavailable','another active customer cannot observe submission');
RESET ROLE;
UPDATE public.profiles SET is_active=false WHERE id='00000000-0000-0000-0000-000000700011';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000700011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.get_registered_customer_file_analysis_status('00000000-0000-0000-0000-000000700101')$$,'42501','SwiftPress analysis status requires an active Registered Customer profile','inactive customer denied');
RESET ROLE;
UPDATE public.profiles SET is_active=true WHERE id='00000000-0000-0000-0000-000000700011';
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.claim_next_registered_customer_file_analysis('incident-status-worker','incident-status-engine','book_binding',120,3);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000700011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_registered_customer_file_analysis_status('00000000-0000-0000-0000-000000700101')#>>'{files,0,analysis,status}','processing','protected claim visible as processing');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT public.complete_registered_customer_file_analysis_attempt('00000000-0000-0000-0000-000000700301','incident-status-worker',1,'{"kind":"status-test"}'::jsonb,'[]'::jsonb);
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000700011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_registered_customer_file_analysis_status('00000000-0000-0000-0000-000000700101')#>>'{files,0,analysis,status}','completed','protected completion visible as completed');
SELECT is(public.get_registered_customer_file_analysis_status('00000000-0000-0000-0000-000000700101'),'{"submission_id":"00000000-0000-0000-0000-000000700101","files":[{"file_id":"00000000-0000-0000-0000-000000700201","analysis":{"status":"completed"}}]}'::jsonb,'only essential state fields returned');
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon','public.get_registered_customer_file_analysis_status(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.get_registered_customer_file_analysis_status(uuid)','EXECUTE'),'new RPC unavailable to anon and service_role');
SELECT ok(NOT has_function_privilege('authenticated','public.get_registered_customer_file_analysis_state(uuid)','EXECUTE'),'internal service-role state RPC stays private');
SELECT ok((SELECT prosecdef AND proowner='swiftpress_function_owner'::regrole AND proconfig=ARRAY['search_path=pg_catalog'] FROM pg_proc WHERE oid='public.get_registered_customer_file_analysis_status(uuid)'::regprocedure),'protected owner and fixed search path without planner settings');
SELECT * FROM finish(); ROLLBACK;
