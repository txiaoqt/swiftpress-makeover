BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'BA-HQA creates no Table 41');
SELECT has_column('public','order_files','tarpaulin_layout_revision_changes_requested_at','changes-request timestamp exists');
SELECT has_column('public','order_files','tarpaulin_layout_revision_changes_requested_by','changes-request actor exists');
SELECT has_column('public','order_files','tarpaulin_layout_revision_change_request','changes-request text exists');
SELECT has_function('public','request_tarpaulin_layout_revision_changes',ARRAY['uuid','integer','text','text'],'Request Changes function exists');
SELECT has_function('public','match_branch_admin_claim_credential',ARRAY['text','uuid'],'claim matcher exists');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.match_branch_admin_claim_credential(text,uuid)'::regprocedure),'swiftpress_registered_order_owner','matcher uses protected owner');
SELECT is((SELECT prosecdef FROM pg_proc WHERE oid='public.match_branch_admin_claim_credential(text,uuid)'::regprocedure),true,'matcher is SECURITY DEFINER');
SELECT is((SELECT provolatile::text FROM pg_proc WHERE oid='public.match_branch_admin_claim_credential(text,uuid)'::regprocedure),'v','matcher is VOLATILE for throttle');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.match_branch_admin_claim_credential(text,uuid)'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'matcher has exact safe search path');
SELECT ok(has_function_privilege('authenticated','public.match_branch_admin_claim_credential(text,uuid)','EXECUTE'),'authenticated may enter matcher role gate');
SELECT ok(NOT has_function_privilege('anon','public.match_branch_admin_claim_credential(text,uuid)','EXECUTE'),'anon is denied matcher execution');
SELECT ok(NOT has_function_privilege('service_role','public.match_branch_admin_claim_credential(text,uuid)','EXECUTE'),'service role is denied matcher execution');
SELECT ok(NOT has_table_privilege('authenticated','public.order_files','UPDATE'),'authenticated still has no broad order_files UPDATE');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) LIKE '%throttle_branch_admin_claim_verification%','every matcher call uses existing throttle');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) LIKE '%extensions.crypt%','matcher verifies the stored one-way hash');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) NOT LIKE '%pgp_sym_decrypt%','matcher never decrypts tokens');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) NOT LIKE '%token_hash''%','safe JSON does not project token_hash');
SELECT is((SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),'swiftpress_registered_order_owner','report owner remains unchanged');
SELECT is((SELECT proconfig FROM pg_proc WHERE oid='public.get_branch_admin_reports(date,date)'::regprocedure),ARRAY['search_path=pg_catalog']::text[],'report search path remains unchanged');
SELECT ok(pg_get_functiondef('public.get_branch_admin_reports(date,date)'::regprocedure) LIKE '%calendar_day.day::date%','Daily Sales producer emits a date');

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
ALTER TABLE public.guest_sessions DISABLE TRIGGER USER;
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.payments DISABLE TRIGGER USER;
ALTER TABLE public.order_files DISABLE TRIGGER USER;
ALTER TABLE public.claim_tokens DISABLE TRIGGER USER;

INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-0000-0000-000000158001','HQA Branch','Test',true),
 ('00000000-0000-0000-0000-000000158002','HQA Other Branch','Test',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-0000-0000-000000158011','authenticated','authenticated','admin158@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000158012','authenticated','authenticated','customer158@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000158013','authenticated','authenticated','other158@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000158015','authenticated','authenticated','inactive158@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-0000-0000-000000158011','HQA Admin','branch_admin','00000000-0000-0000-0000-000000158001',true),
 ('00000000-0000-0000-0000-000000158012','HQA Customer','customer',NULL,true),
 ('00000000-0000-0000-0000-000000158013','Other Customer','customer',NULL,true),
 ('00000000-0000-0000-0000-000000158015','Inactive Admin','branch_admin','00000000-0000-0000-0000-000000158001',false);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at)
 VALUES('00000000-0000-0000-0000-000000158020','00000000-0000-0000-0000-000000158001','HQA-GUEST','open',now()+interval '1 hour');

INSERT INTO public.order_submissions(id,branch_id,customer_id,guest_session_id,service_code,order_type,status,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
SELECT ('00000000-0000-0000-0000-0000001581'||lpad(n::text,2,'0'))::uuid,
 '00000000-0000-0000-0000-000000158001',
 CASE WHEN n=2 THEN NULL ELSE '00000000-0000-0000-0000-000000158012'::uuid END,
 CASE WHEN n=2 THEN '00000000-0000-0000-0000-000000158020'::uuid ELSE NULL END,
 CASE WHEN n=1 THEN 'tarpaulin_printing' ELSE 'bw_print' END,
 (CASE WHEN n=2 THEN 'walk_in' ELSE 'registered' END)::public.order_type,'converted',1,1,10,10,'{}',now()
FROM generate_series(1,10) n;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,total_pages,subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at)
VALUES('00000000-0000-0000-0000-000000158199','00000000-0000-0000-0000-000000158002','00000000-0000-0000-0000-000000158012','bw_print','registered','converted',1,1,10,10,'{}',now());

INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at,completed_at)
SELECT ('00000000-0000-0000-0000-0000001582'||lpad(n::text,2,'0'))::uuid,'HQA-'||n,
 ('00000000-0000-0000-0000-0000001581'||lpad(n::text,2,'0'))::uuid,
 '00000000-0000-0000-0000-000000158001',
 CASE WHEN n=2 THEN NULL ELSE '00000000-0000-0000-0000-000000158012'::uuid END,
 CASE WHEN n=2 THEN '00000000-0000-0000-0000-000000158020'::uuid ELSE NULL END,
 CASE WHEN n=1 THEN 'tarpaulin_printing' ELSE 'bw_print' END,
 (CASE WHEN n=2 THEN 'walk_in' ELSE 'registered' END)::public.order_type,
 CASE n WHEN 1 THEN 'confirmed'::public.order_status WHEN 4 THEN 'confirmed' WHEN 5 THEN 'confirmed' WHEN 6 THEN 'processing' WHEN 7 THEN 'completed' ELSE 'ready_for_claiming' END,
 (CASE WHEN n=1 THEN 'tarpaulin' ELSE 'standard' END)::public.queue_lane,1,1,10,
 CASE WHEN n=2 THEN 'Walk-in Customer' ELSE 'HQA Customer' END,
 CASE WHEN n=1 THEN 'Tarpaulin Printing' ELSE 'B&W Print' END,
 CASE WHEN n=1 THEN '{"tarpaulin_configuration":{"layout_design":true},"production_window":{"minimum_seconds":86400,"maximum_seconds":172800}}'::jsonb ELSE '{}'::jsonb END,
 now(),now(),CASE WHEN n NOT IN(1,4,5) THEN now() END,CASE WHEN n NOT IN(1,4,5,6) THEN now() END,CASE WHEN n=7 THEN now() END
FROM generate_series(1,10) n;
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,created_at,confirmed_at,processing_started_at,ready_at)
VALUES('00000000-0000-0000-0000-000000158299','HQA-CROSS','00000000-0000-0000-0000-000000158199','00000000-0000-0000-0000-000000158002','00000000-0000-0000-0000-000000158012','bw_print','registered','ready_for_claiming','standard',1,1,10,'Hidden','B&W Print','{}',now(),now(),now(),now());

INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
SELECT ('00000000-0000-0000-0000-0000001581'||lpad(n::text,2,'0'))::uuid,
 ('00000000-0000-0000-0000-0000001582'||lpad(n::text,2,'0'))::uuid,
 '00000000-0000-0000-0000-000000158001','cash','successful',10,'hqa-pay-'||n,now()
FROM generate_series(1,10) n WHERE n<>8;
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
VALUES('00000000-0000-0000-0000-000000158199','00000000-0000-0000-0000-000000158299','00000000-0000-0000-0000-000000158002','cash','successful',10,'hqa-pay-cross',now());

INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
SELECT ('00000000-0000-0000-0000-0000001582'||lpad(n::text,2,'0'))::uuid,1,'active',
 extensions.crypt(CASE WHEN n IN(9,10) THEN '999999' WHEN n=2 THEN '222222' ELSE '111111' END,extensions.gen_salt('bf',4)),
 'fixture','fingerprint-'||n,'00000000-0000-0000-0000-000000158011'
FROM generate_series(2,10) n;
INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint,generated_by)
VALUES('00000000-0000-0000-0000-000000158299',1,'active',extensions.crypt('333333',extensions.gen_salt('bf',4)),'fixture','cross','00000000-0000-0000-0000-000000158011');

INSERT INTO public.order_files(
 id,submission_id,order_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,
 sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,validation_status,page_count,
 tarpaulin_layout_revision_version,tarpaulin_layout_revision_file_name,tarpaulin_layout_revision_bucket,
 tarpaulin_layout_revision_object_path,tarpaulin_layout_revision_mime_type,tarpaulin_layout_revision_size_bytes,
 tarpaulin_layout_revision_sha256_hex,tarpaulin_layout_revision_uploaded_at,tarpaulin_layout_revision_uploaded_by)
VALUES(
 '00000000-0000-0000-0000-000000158301','00000000-0000-0000-0000-000000158101',
 '00000000-0000-0000-0000-000000158201',1,'registered','source.pdf','application/pdf','pdf',4096,
 repeat('a',64),repeat('a',64),'order-files','registered/hqa-158/source.pdf','valid',1,
 1,'revision-v1.pdf','order-files','tarpaulin-revisions/00000000-0000-0000-0000-000000158201/revision-v1.pdf',
 'application/pdf',4096,repeat('b',64),now(),'00000000-0000-0000-0000-000000158011');
INSERT INTO storage.objects(bucket_id,name) VALUES
 ('order-files','registered/hqa-158/source.pdf'),
 ('order-files','tarpaulin-revisions/00000000-0000-0000-0000-000000158201/revision-v1.pdf'),
 ('order-files','tarpaulin-revisions/00000000-0000-0000-0000-000000158201/revision-v2.pdf');
UPDATE public.orders
SET pricing_snapshot=pg_catalog.jsonb_set(
  pricing_snapshot,'{files}',
  pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
    'file_id','00000000-0000-0000-0000-000000158301',
    'original_file_name','source.pdf','extension','pdf',
    'canonical_artifact_contract',1,'canonical_sha256_hex',repeat('a',64),
    'canonical_page_count',1,'canonical_mime_type','application/pdf',
    'canonical_object_identity_sha256',pg_catalog.encode(extensions.digest(
      pg_catalog.convert_to('order-files','UTF8')||pg_catalog.decode('00','hex')||
      pg_catalog.convert_to('registered/hqa-158/source.pdf','UTF8'),'sha256'),'hex')
  )))
WHERE id='00000000-0000-0000-0000-000000158201';

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
ALTER TABLE public.guest_sessions ENABLE TRIGGER USER;
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.payments ENABLE TRIGGER USER;
ALTER TABLE public.order_files ENABLE TRIGGER USER;
ALTER TABLE public.claim_tokens ENABLE TRIGGER USER;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_tarpaulin_layout_revision_changes('00000000-0000-0000-0000-000000158201',1,repeat('b',64),'change')$$,'42501',NULL,'wrong customer cannot request changes');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_tarpaulin_layout_revision_changes('00000000-0000-0000-0000-000000158201',1,repeat('b',64),'change')$$,'42501',NULL,'Branch Admin cannot request customer changes');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_tarpaulin_layout_revision_changes('00000000-0000-0000-0000-000000158201',1,repeat('b',64),'   ')$$,'22023',NULL,'whitespace-only request is rejected');
SELECT throws_ok($$SELECT public.request_tarpaulin_layout_revision_changes('00000000-0000-0000-0000-000000158201',1,repeat('b',64),repeat('x',1001))$$,'22023',NULL,'over-limit request is rejected');
SELECT throws_ok($$SELECT public.request_tarpaulin_layout_revision_changes('00000000-0000-0000-0000-000000158201',2,repeat('b',64),'change')$$,'40001',NULL,'wrong revision version is rejected');
SELECT throws_ok($$SELECT public.request_tarpaulin_layout_revision_changes('00000000-0000-0000-0000-000000158201',1,repeat('c',64),'change')$$,'40001',NULL,'wrong revision SHA is rejected');
SELECT lives_ok($$SELECT public.request_tarpaulin_layout_revision_changes('00000000-0000-0000-0000-000000158201',1,repeat('b',64),'  Move the title higher.  ')$$,'owning customer requests changes on exact revision');
RESET ROLE;
SELECT is((SELECT tarpaulin_layout_revision_change_request FROM public.order_files WHERE id='00000000-0000-0000-0000-000000158301'),'Move the title higher.','request text is normalized and trimmed');
SELECT ok((SELECT tarpaulin_layout_revision_changes_requested_by='00000000-0000-0000-0000-000000158012' FROM public.order_files WHERE id='00000000-0000-0000-0000-000000158301'),'request actor is the owning customer');
SET LOCAL ROLE authenticated;
SELECT ok(NOT (public.get_tarpaulin_order_artwork('00000000-0000-0000-0000-000000158201')->>'production_ready')::boolean,'production remains blocked after Request Changes');
SELECT is(public.get_tarpaulin_order_artwork('00000000-0000-0000-0000-000000158201')->>'change_request','Move the title higher.','customer reader exposes current requested changes');
SELECT throws_ok($$SELECT public.approve_tarpaulin_layout_revision('00000000-0000-0000-0000-000000158201',1,repeat('b',64))$$,'40001',NULL,'changes-requested revision cannot be approved');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.get_tarpaulin_order_artwork('00000000-0000-0000-0000-000000158201')->>'change_request','Move the title higher.','assigned staff reader exposes requested changes');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT is((public.record_tarpaulin_layout_revision(
 '00000000-0000-0000-0000-000000158201','00000000-0000-0000-0000-000000158011',1,
 'revision-v2.pdf','tarpaulin-revisions/00000000-0000-0000-0000-000000158201/revision-v2.pdf',
 'application/pdf',4096,repeat('c',64))->>'version')::integer,2,'staff replacement increments the version exactly once');
RESET ROLE;
SELECT is((SELECT tarpaulin_layout_revision_change_request FROM public.order_files WHERE id='00000000-0000-0000-0000-000000158301'),NULL,'replacement clears request text');
SELECT is((SELECT tarpaulin_layout_revision_changes_requested_at FROM public.order_files WHERE id='00000000-0000-0000-0000-000000158301'),NULL,'replacement clears changes-request state');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT ok(NOT (public.get_tarpaulin_order_artwork('00000000-0000-0000-0000-000000158201')->>'production_ready')::boolean,'replacement remains blocked pending approval');
SELECT lives_ok($$SELECT public.approve_tarpaulin_layout_revision('00000000-0000-0000-0000-000000158201',2,repeat('c',64))$$,'customer approves replacement');
SELECT ok((public.get_tarpaulin_order_artwork('00000000-0000-0000-0000-000000158201')->>'production_ready')::boolean,'replacement approval restores production readiness');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.record_tarpaulin_layout_revision(
 '00000000-0000-0000-0000-000000158201','00000000-0000-0000-0000-000000158011',2,
 'later.pdf','tarpaulin-revisions/00000000-0000-0000-0000-000000158201/revision-v1.pdf',
 'application/pdf',4096,repeat('d',64))$$,'40001',NULL,'approved revision remains immutable');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.match_branch_admin_claim_credential('111111',NULL)$$,'42501',NULL,'ordinary customer is denied matcher');
RESET ROLE;
SELECT set_config('request.jwt.claims',jsonb_build_object('sub',(SELECT id FROM public.profiles WHERE role='super_admin' LIMIT 1),'role','authenticated')::text,true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.match_branch_admin_claim_credential('111111',NULL)$$,'42501',NULL,'Super Admin is denied matcher');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158015","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.match_branch_admin_claim_credential('111111',NULL)$$,'42501',NULL,'inactive Branch Admin is denied matcher');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000158011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.match_branch_admin_claim_credential('12ab',NULL)$$,'22023',NULL,'malformed PIN is rejected');
SELECT is(public.match_branch_admin_claim_credential('000000',NULL)->>'matched','false','wrong PIN returns no order');
SELECT is(public.match_branch_admin_claim_credential('111111','00000000-0000-0000-0000-000000158204')->>'matched','false','non-Ready order is excluded');
SELECT is(public.match_branch_admin_claim_credential('111111','00000000-0000-0000-0000-000000158205')->>'matched','false','Confirmed order is excluded');
SELECT is(public.match_branch_admin_claim_credential('111111','00000000-0000-0000-0000-000000158206')->>'matched','false','Processing order is excluded');
SELECT is(public.match_branch_admin_claim_credential('111111','00000000-0000-0000-0000-000000158207')->>'matched','false','Completed order is excluded');
SELECT is(public.match_branch_admin_claim_credential('111111','00000000-0000-0000-0000-000000158208')->>'matched','false','unpaid Ready order is excluded');
SELECT is(public.match_branch_admin_claim_credential('333333','00000000-0000-0000-0000-000000158299')->>'matched','false','other-branch Ready order is excluded');
SELECT is(public.match_branch_admin_claim_credential('222222',NULL)->>'order_type','walk_in','Walk-In Ready token is structurally supported');
SELECT is(public.match_branch_admin_claim_credential('999999',NULL)->>'reason','ambiguous','same-PIN Ready candidates fail closed');
CREATE TEMP TABLE matched_158 AS SELECT public.match_branch_admin_claim_credential('222222',NULL) AS result;
SELECT is((SELECT result->>'order_reference' FROM matched_158),'HQA-2','correct PIN matches exactly one assigned-branch Ready order');
SELECT ok((SELECT result::text NOT LIKE '%token_hash%' AND result::text NOT LIKE '%encrypted_token%' AND result::text NOT LIKE '%222222%' FROM matched_158),'safe match leaks no credential material');
RESET ROLE;
SELECT is((SELECT status::text FROM public.orders WHERE id='00000000-0000-0000-0000-000000158202'),'ready_for_claiming','match does not release or change status');
SELECT is((SELECT count(*) FROM public.release_records WHERE order_id='00000000-0000-0000-0000-000000158202'),0::bigint,'match inserts no release record');
SET LOCAL ROLE authenticated;
CREATE TEMP TABLE report_158 AS SELECT public.get_branch_admin_reports('2026-09-11','2026-09-11') AS result;
SELECT is((SELECT result->'daily_sales'->0->>'date' FROM report_158),'2026-09-11','Daily Sales returns the selected calendar date without timestamp');
SELECT ok((SELECT bool_and(value->>'date' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$') FROM report_158 CROSS JOIN LATERAL jsonb_array_elements(result->'daily_sales')),'every Daily Sales date is exact YYYY-MM-DD');
SELECT is((SELECT jsonb_array_length(result->'service_performance') FROM report_158),5,'report retains exactly five service rows');
RESET ROLE;

SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) NOT LIKE '%release_bw_print_order%','matcher does not replace B&W release authority');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) NOT LIKE '%release_colored_print_order%','matcher does not replace Colored release authority');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) NOT LIKE '%release_book_binding_order%','matcher does not replace Book release authority');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) NOT LIKE '%release_photo_print_order%','matcher does not replace Photo release authority');
SELECT ok(pg_get_functiondef('public.match_branch_admin_claim_credential(text,uuid)'::regprocedure) NOT LIKE '%release_tarpaulin_order%','matcher does not replace Tarpaulin release authority');
SELECT * FROM finish();
ROLLBACK;
