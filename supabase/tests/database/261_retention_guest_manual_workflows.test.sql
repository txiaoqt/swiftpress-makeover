-- Synthetic isolated Guest and Manual compatibility audit; no physical writes/deletes.
BEGIN; CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog; SELECT no_plan();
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

CREATE TEMP TABLE compat261_guest(session_id uuid,access_token text,expires_at timestamptz);
CREATE TEMP TABLE compat261_ids(label text PRIMARY KEY,id uuid);
CREATE TEMP TABLE compat261_result(label text PRIMARY KEY,payload jsonb);
GRANT SELECT,INSERT ON compat261_guest,compat261_ids,compat261_result TO service_role,authenticated;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
INSERT INTO compat261_guest SELECT * FROM public.create_guest_session((SELECT branch FROM backend258_branch));
INSERT INTO compat261_ids SELECT 'guest',public.create_guest_submission(session_id,access_token,'book_binding') FROM compat261_guest;
INSERT INTO compat261_ids SELECT code,public.create_guest_submission(session_id,access_token,code) FROM compat261_guest CROSS JOIN unnest(ARRAY['bw_print','colored_print','photo_print'])code;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_submissions s JOIN compat261_ids i ON i.id=s.id WHERE s.order_type='walk_in' AND s.expires_at=s.created_at+interval '24 hours'),4::bigint,'all four current Guest services create with absolute deadlines');
SET LOCAL ROLE service_role;
RESET ROLE;
SELECT ok((SELECT expires_at=created_at+interval '24 hours' FROM public.order_submissions WHERE id=(SELECT id FROM compat261_ids WHERE label='guest')),'actual Guest creation gets absolute 24h deadline');
INSERT INTO storage.buckets(id,name,public) VALUES('order-files','order-files',false) ON CONFLICT(id) DO NOTHING;
INSERT INTO storage.objects(bucket_id,name,metadata) SELECT 'order-files','walk-in/'||session_id||'/'||(SELECT id FROM compat261_ids WHERE label='guest')||'/1','{"size":2048,"mimetype":"application/pdf"}' FROM compat261_guest;
SET LOCAL ROLE service_role;
INSERT INTO compat261_ids SELECT 'guest-file',public.register_guest_staged_file(session_id,access_token,'walk-in/'||session_id||'/'||(SELECT id FROM compat261_ids WHERE label='guest')||'/1','synthetic261.pdf') FROM compat261_guest;
RESET ROLE;
UPDATE public.order_files SET validation_status='valid',page_count=225,sha256_hex=repeat('b',64),canonical_sha256_hex=repeat('b',64) WHERE id=(SELECT id FROM compat261_ids WHERE label='guest-file');
INSERT INTO public.file_analyses(file_id,service_code,status,engine_version,total_pages,started_at,completed_at) SELECT id,'book_binding','completed','synthetic261',225,now(),now() FROM compat261_ids WHERE label='guest-file';
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.set_guest_book_binding_configuration(session_id,access_token,(SELECT id FROM compat261_ids WHERE label='guest'),'short',2,2::smallint,1::smallint) FROM compat261_guest$$,'actual Guest configuration succeeds');
SELECT lives_ok($$SELECT public.calculate_guest_book_binding_cost(session_id,access_token,(SELECT id FROM compat261_ids WHERE label='guest')) FROM compat261_guest$$,'Guest cost calculation succeeds');
SELECT lives_ok($$SELECT public.proceed_guest_book_binding_submission(session_id,access_token,(SELECT id FROM compat261_ids WHERE label='guest')) FROM compat261_guest$$,'Guest quotation lock succeeds');
INSERT INTO compat261_result SELECT 'guest-payment',public.select_guest_payment(session_id,access_token,(SELECT id FROM compat261_ids WHERE label='guest'),'gcash_online') FROM compat261_guest;
SELECT lives_ok($$SELECT public.attach_guest_paymongo_checkout(session_id,access_token,(SELECT (payload->>'payment_id')::uuid FROM compat261_result WHERE label='guest-payment'),'cs_compat261','https://checkout.paymongo.com/cs_compat261') FROM compat261_guest$$,'Guest checkout attachment succeeds');
INSERT INTO compat261_result SELECT 'guest-confirm',public.confirm_paymongo_payment((SELECT (payload->>'payment_id')::uuid FROM compat261_result WHERE label='guest-payment'),'cs_compat261','pay_compat261',84000,now(),'evt_compat261',false);
RESET ROLE;
SELECT is((SELECT total_amount FROM public.orders WHERE submission_id=(SELECT id FROM compat261_ids WHERE label='guest')),840::numeric,'Guest actual finalization retains exact total');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id=(SELECT id FROM compat261_ids WHERE label='guest')),1::bigint,'Guest has exactly one actual order');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT (payload->>'order_id')::uuid FROM compat261_result WHERE label='guest-confirm')),0::bigint,'Guest creates no persistent customer notification');
-- Manual is isolated from Guest credentials and Registered owners.
SELECT set_config('request.jwt.claims',jsonb_build_object('role','authenticated','sub','00000000-0000-4000-8000-000000258013','session_id','00000000-0000-4000-8000-000000258212','app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id='00000000-0000-4000-8000-000000258013'))::text,true);
SET LOCAL ROLE authenticated;
INSERT INTO compat261_ids SELECT 'manual',public.create_manual_order_submission('book_binding',gen_random_uuid());
INSERT INTO compat261_ids SELECT 'abandon',public.create_manual_order_submission('photo_print',gen_random_uuid());
INSERT INTO compat261_ids SELECT 'manual-'||code,public.create_manual_order_submission(code,gen_random_uuid()) FROM unnest(ARRAY['bw_print','colored_print'])code;
RESET ROLE;
SELECT is((SELECT count(*) FROM public.order_submissions s JOIN compat261_ids i ON i.id=s.id WHERE s.origin='staff_initiated' AND s.expires_at=s.created_at+interval '24 hours'),4::bigint,'all four current Manual services create with absolute deadlines');
SET LOCAL ROLE authenticated;
RESET ROLE;
SELECT ok((SELECT expires_at=created_at+interval '24 hours' AND origin='staff_initiated' AND customer_id IS NULL AND guest_session_id IS NULL FROM public.order_submissions WHERE id=(SELECT id FROM compat261_ids WHERE label='manual')),'Manual actual creation retains its distinct identity and exact deadline');

-- Real upload ticket admission/cancellation exercises writes and Manual intake triggers.
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.issue_manual_draft_upload((SELECT id FROM compat261_ids WHERE label='manual'),'synthetic261.pdf','application/pdf',2048)$$,'55000','Exclusive upload boundary is disabled','existing disabled upload gate fails closed');
RESET ROLE;
-- Accepted-writer activation is intentionally not manufactured by this test.
-- Trusted synthetic accepted file/analyzer output: provider upload receipt remains
-- separately covered by permanent 239/256; no fabricated provider acceptance.
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path,page_count,validation_status,sha256_hex,canonical_sha256_hex)
SELECT '00000000-0000-4000-8000-000000261201',id,1,'walk_in_temporary','synthetic261.pdf','application/pdf','pdf',2048,'order-files','synthetic/manual261',225,'valid',repeat('c',64),repeat('c',64) FROM compat261_ids WHERE label='manual';
INSERT INTO public.file_analyses(file_id,service_code,status,engine_version,total_pages,started_at,completed_at) VALUES('00000000-0000-4000-8000-000000261201','book_binding','completed','synthetic261',225,now(),now());
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_manual_service_configuration((SELECT id FROM compat261_ids WHERE label='manual'),'{"paper_size":"short","quantity":2,"book_title_line_count":2,"book_name_count":1}')$$,'Manual protected configuration succeeds');
SELECT lives_ok($$SELECT public.get_manual_cost_summary((SELECT id FROM compat261_ids WHERE label='manual'),'calculate')$$,'Manual cost calculation succeeds');
SELECT lives_ok($$SELECT public.get_manual_cost_summary((SELECT id FROM compat261_ids WHERE label='manual'),'lock')$$,'Manual quotation lock succeeds');
INSERT INTO compat261_result SELECT 'review',public.get_manual_payment_review((SELECT id FROM compat261_ids WHERE label='manual'));
RESET ROLE;
SELECT is((SELECT total_amount FROM public.order_submissions WHERE id=(SELECT id FROM compat261_ids WHERE label='manual')),840::numeric,'Manual exact authoritative quote unchanged');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.confirm_manual_counter_order((SELECT id FROM compat261_ids WHERE label='manual'), '00000000-0000-4000-8000-000000261301','cash',true,(SELECT payload->>'quote_fingerprint' FROM compat261_result WHERE label='review'))$$,'Manual full counter confirmation and order submission succeeds');
SELECT lives_ok($$SELECT public.close_unpaid_manual_submission((SELECT id FROM compat261_ids WHERE label='abandon'),gen_random_uuid())$$,'Human Manual abandonment remains authorized');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id=(SELECT id FROM compat261_ids WHERE label='manual')),1::bigint,'Manual has one canonical order');
SELECT ok((SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control),'no cleanup activation');
SELECT * FROM finish(); ROLLBACK;
