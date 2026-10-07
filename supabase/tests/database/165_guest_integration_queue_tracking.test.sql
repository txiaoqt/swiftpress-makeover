BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(52);

-- Structure and security.
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'DB-1C creates no Table 41');
SELECT is((SELECT count(*) FROM public.services),5::bigint,'exactly five services remain');
SELECT is((SELECT array_agg(code ORDER BY code) FROM public.services WHERE is_active AND allows_walk_in_orders),ARRAY['book_binding','bw_print','colored_print','photo_print']::text[],'Guest tracking remains limited to the four approved services');
SELECT ok((SELECT allows_registered_orders AND NOT allows_walk_in_orders AND NOT requires_afa FROM public.services WHERE code='tarpaulin_printing'),'Tarpaulin remains Registered-only and non-AFA');
SELECT ok(to_regprocedure('public.get_guest_order_tracking_engine(uuid,uuid,uuid)') IS NOT NULL AND to_regprocedure('public.get_guest_order_tracking(uuid,text,uuid)') IS NOT NULL,'Guest tracking engine and wrapper exist');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.get_guest_order_tracking_engine(uuid,uuid,uuid)'::regprocedure),'tracking engine has the protected owner and safe attributes');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.get_guest_order_tracking(uuid,text,uuid)'::regprocedure) AND has_function_privilege('swiftpress_function_owner','public.swiftpress_is_service_role_request()','EXECUTE') AND has_function_privilege('swiftpress_function_owner','public.validate_guest_access_token(uuid,text)','EXECUTE') AND has_function_privilege('swiftpress_function_owner','public.get_guest_order_tracking_engine(uuid,uuid,uuid)','EXECUTE'),'tracking wrapper has the protected owner, safe attributes, and complete helper dependencies');
SELECT ok(has_function_privilege('service_role','public.get_guest_order_tracking(uuid,text,uuid)','EXECUTE') AND NOT has_function_privilege('anon','public.get_guest_order_tracking(uuid,text,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_guest_order_tracking(uuid,text,uuid)','EXECUTE'),'tracking wrapper is service-role only');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_guest_order_tracking(uuid,text,uuid)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'tracking wrapper has no PUBLIC execution fallback');
SELECT ok(NOT has_function_privilege('service_role','public.get_guest_order_tracking_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('anon','public.get_guest_order_tracking_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_guest_order_tracking_engine(uuid,uuid,uuid)','EXECUTE'),'tracking engine is not a browser or service-role boundary');
SELECT ok(NOT EXISTS(SELECT 1 FROM unnest(ARRAY['anon','authenticated']) role_name,unnest(ARRAY['orders','order_estimates','order_status_history']) table_name WHERE has_table_privilege(role_name,'public.'||table_name,'SELECT')) AND NOT has_table_privilege('service_role','public.orders','SELECT') AND NOT has_table_privilege('service_role','public.order_status_history','SELECT'),'browser roles have no direct tracking-table reads and service_role retains the DB-1B orders/history closure');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='order_estimates' AND policyname='order_estimates_guest_tracking_owner_select' AND cmd='SELECT' AND roles=ARRAY['swiftpress_registered_order_owner']::name[]),'estimate tracking policy is protected-owner SELECT-only');
SELECT ok((SELECT count(*) FROM pg_proc WHERE oid IN('public.start_next_book_binding_order(uuid)'::regprocedure,'public.mark_book_binding_order_ready(uuid)'::regprocedure) AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[])=2 AND has_function_privilege('authenticated','public.start_next_book_binding_order(uuid)','EXECUTE') AND has_function_privilege('authenticated','public.mark_book_binding_order_ready(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.start_next_book_binding_order(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.mark_book_binding_order_ready(uuid)','EXECUTE'),'existing Branch Admin Book Binding operations remain authenticated-only protected boundaries');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE') AND NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.roleid IN('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole) AND (m.member IN('anon'::regrole,'authenticated'::regrole,'service_role'::regrole) OR m.inherit_option OR m.set_option OR (m.admin_option AND m.grantor<>'supabase_admin'::regrole))),'protected-owner schema and membership cleanup remains complete');

-- Transaction-local integrated fixtures.
INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000165001','DB-1C Tracking Branch','165 Tracking Avenue',true),
('00000000-0000-4000-8000-000000165002','DB-1C Other Branch','165 Other Avenue',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000165001' OR id='00000000-0000-4000-8000-000000165002';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000165010','authenticated','authenticated','db1c-admin@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000165020','authenticated','authenticated','db1c-customer@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000165010','DB-1C Branch Admin','branch_admin','00000000-0000-4000-8000-000000165001',true),
('00000000-0000-4000-8000-000000165020','DB-1C Registered Customer','customer',NULL,true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,created_at) VALUES
('00000000-0000-4000-8000-000000165011','00000000-0000-4000-8000-000000165001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now()),
('00000000-0000-4000-8000-000000165012','00000000-0000-4000-8000-000000165001',extensions.crypt(repeat('b',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now()),
('00000000-0000-4000-8000-000000165013','00000000-0000-4000-8000-000000165002',extensions.crypt(repeat('c',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now());

INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,branch_locked_at,configuration_locked_at,expires_at) VALUES
('00000000-0000-4000-8000-000000165101','00000000-0000-4000-8000-000000165001','00000000-0000-4000-8000-000000165011','book_binding','walk_in','payment_pending','a4',1,6,60,0,0,60,'{"version":1,"service_code":"book_binding","locked_total_amount":"60.00","locked_at":"2026-09-19T00:00:00Z"}',now(),now(),now()+interval '30 minutes');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status) VALUES
('00000000-0000-4000-8000-000000165201','00000000-0000-4000-8000-000000165101',1,'walk_in_temporary','tracking-165.pdf','application/pdf','pdf',2048,repeat('1',64),repeat('1',64),'order-files','walk-in/165/tracking.pdf',6,'valid');
INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,description,quantity,unit_amount,metadata) VALUES
('00000000-0000-4000-8000-000000165101','book_binding_base','book_binding','DB-1C Book Binding',1,60,'{}');

-- Negative isolation orders also provide one remaining Standard entry and one
-- cross-lane sentinel for the real Branch Admin transition.
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,configuration_locked_at) VALUES
('00000000-0000-4000-8000-000000165102','00000000-0000-4000-8000-000000165001','00000000-0000-4000-8000-000000165020','book_binding','registered','converted',1,1,10,0,0,10,now()),
('00000000-0000-4000-8000-000000165103','00000000-0000-4000-8000-000000165001','00000000-0000-4000-8000-000000165020','tarpaulin_printing','registered','converted',1,1,100,0,0,100,now());
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,confirmed_at) VALUES
('00000000-0000-4000-8000-000000165302','DB1C-REGISTERED-165','00000000-0000-4000-8000-000000165102','00000000-0000-4000-8000-000000165001','00000000-0000-4000-8000-000000165020','book_binding','registered','confirmed','standard',1,1,10,'DB-1C Registered Customer','Book Binding','{}',now()),
('00000000-0000-4000-8000-000000165303','DB1C-TARPAULIN-165','00000000-0000-4000-8000-000000165103','00000000-0000-4000-8000-000000165001','00000000-0000-4000-8000-000000165020','tarpaulin_printing','registered','confirmed','tarpaulin',1,1,100,'DB-1C Registered Customer','Tarpaulin Printing','{}',now());
INSERT INTO public.queue_entries(order_id,branch_id,queue_lane,position,enqueued_at) VALUES
('00000000-0000-4000-8000-000000165302','00000000-0000-4000-8000-000000165001','standard',7,now()),
('00000000-0000-4000-8000-000000165303','00000000-0000-4000-8000-000000165001','tarpaulin',1,now());

-- Real DB-1B canonical Pending Walk-In handoff.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE payment_165 AS
SELECT public.select_guest_payment(
  '00000000-0000-4000-8000-000000165011',repeat('a',64),
  '00000000-0000-4000-8000-000000165101','cash'
) value;
GRANT SELECT ON payment_165 TO authenticated;
RESET ROLE;

SELECT ok((SELECT value->>'payment_status'='pending' AND value->>'method'='cash' AND value->>'order_status'='pending' FROM payment_165),'DB-1B creates the canonical Pending Cash handoff');
SELECT ok((SELECT count(*)=1 AND bool_and(order_type='walk_in' AND customer_id IS NULL AND guest_session_id='00000000-0000-4000-8000-000000165011' AND branch_id='00000000-0000-4000-8000-000000165001' AND queue_lane='standard' AND status='pending') FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000165101'),'canonical order preserves exact Guest branch and Standard identity');
SELECT ok((SELECT status='anchored' AND anchored_at IS NOT NULL AND fallback_expires_at>clock_timestamp() FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000165011'),'DB-1B anchors the Guest session for continued tracking');
SELECT is((SELECT order_id FROM public.order_files WHERE id='00000000-0000-4000-8000-000000165201'),(SELECT (value->>'order_id')::uuid FROM payment_165),'canonical production file links to the same order');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000165010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.confirm_branch_admin_walk_in_payment((SELECT (value->>'order_id')::uuid FROM payment_165))$$,'existing Branch Admin boundary confirms the Guest Cash order');
RESET ROLE;
SELECT ok((SELECT status='confirmed' AND confirmed_at IS NOT NULL FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_165)) AND (SELECT count(*)=1 FROM public.queue_entries WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165) AND queue_lane='standard' AND removed_at IS NULL),'confirmation produces Confirmed plus one active Standard queue entry');
SELECT ok(EXISTS(SELECT 1 FROM public.order_estimates WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165) AND status='available' AND earliest_ready_at IS NOT NULL AND latest_ready_at IS NOT NULL),'confirmation produces a customer-safe available estimate');

-- Isolation through the public trusted-server wrapper. The primary session is
-- anchored here; the credential validator must continue accepting it.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.get_guest_order_tracking('00000000-0000-4000-8000-000000165011','bad',(SELECT (value->>'order_id')::uuid FROM payment_165))$$,'28000','SwiftPress Guest credentials are invalid','invalid Guest token fails closed');
SELECT throws_ok($$SELECT public.get_guest_order_tracking('00000000-0000-4000-8000-000000165012',repeat('b',64),(SELECT (value->>'order_id')::uuid FROM payment_165))$$,'P0002','SwiftPress Guest order tracking is unavailable','same-branch cross-session access fails closed');
SELECT throws_ok($$SELECT public.get_guest_order_tracking('00000000-0000-4000-8000-000000165013',repeat('c',64),(SELECT (value->>'order_id')::uuid FROM payment_165))$$,'P0002','SwiftPress Guest order tracking is unavailable','cross-branch Guest access fails closed');
SELECT throws_ok($$SELECT public.get_guest_order_tracking('00000000-0000-4000-8000-000000165011',repeat('a',64),'00000000-0000-4000-8000-000000165999')$$,'P0002','SwiftPress Guest order tracking is unavailable','guessed order ID fails closed');
SELECT throws_ok($$SELECT public.get_guest_order_tracking('00000000-0000-4000-8000-000000165011',repeat('a',64),'00000000-0000-4000-8000-000000165302')$$,'P0002','SwiftPress Guest order tracking is unavailable','Registered order tracking fails closed');
SELECT throws_ok($$SELECT public.get_guest_order_tracking('00000000-0000-4000-8000-000000165011',repeat('a',64),'00000000-0000-4000-8000-000000165303')$$,'P0002','SwiftPress Guest order tracking is unavailable','Tarpaulin tracking fails closed');
CREATE TEMP TABLE confirmed_tracking_165 AS
SELECT public.get_guest_order_tracking(
  '00000000-0000-4000-8000-000000165011',repeat('a',64),
  (SELECT (value->>'order_id')::uuid FROM payment_165)
) value;
RESET ROLE;

SELECT ok((SELECT value->>'status'='confirmed' AND value->>'order_id'=(SELECT value->>'order_id' FROM payment_165) AND value->>'order_reference' IS NOT NULL FROM confirmed_tracking_165),'anchored Guest tracks the exact Confirmed canonical order');
SELECT ok((SELECT value->>'service_code'='book_binding' AND value->>'service_display_name'='Book Binding' AND value#>>'{branch,name}'='DB-1C Tracking Branch' AND value#>>'{branch,address}'='165 Tracking Avenue' FROM confirmed_tracking_165),'tracking returns trusted service and branch display');
SELECT ok((SELECT value#>>'{estimate,status}'='available' AND value#>>'{estimate,earliest_ready_at}' IS NOT NULL AND value#>>'{estimate,latest_ready_at}' IS NOT NULL FROM confirmed_tracking_165),'Confirmed tracking returns only the customer-safe estimate projection');
SELECT ok((SELECT jsonb_path_exists(value,'$.history[*] ? (@.to_status == "confirmed")') AND position('"actor_type"' in value::text)=0 AND position('"changed_by"' in value::text)=0 FROM confirmed_tracking_165),'Confirmed tracking returns customer-safe history without staff identity');
SELECT ok((SELECT NOT value ? 'customer_id' AND NOT value ? 'guest_session_id' AND NOT value ? 'pricing_snapshot' AND NOT value ? 'calculation_snapshot' AND position('"provider_payment_id"' in value::text)=0 AND position('"provider_event_id"' in value::text)=0 FROM confirmed_tracking_165),'tracking excludes identity, pricing, calculation, and payment internals');

-- Actual existing Branch Admin Standard operations.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000165010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.start_next_book_binding_order((SELECT (value->>'order_id')::uuid FROM payment_165))$$,'existing Branch Admin Start Processing accepts the canonical Guest order');
RESET ROLE;
SELECT ok((SELECT status='processing' AND processing_started_at IS NOT NULL FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'canonical Guest order becomes Processing');
SELECT ok((SELECT count(*)=1 AND bool_and(removed_at IS NOT NULL AND removal_reason='processing_started') FROM public.queue_entries WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'Start Processing removes the active queue entry');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165) AND from_status='confirmed' AND to_status='processing'),1::bigint,'Start Processing writes one Processing history transition');
SELECT ok((SELECT position=1 AND removed_at IS NULL FROM public.queue_entries WHERE order_id='00000000-0000-4000-8000-000000165302') AND EXISTS(SELECT 1 FROM public.order_estimates WHERE order_id='00000000-0000-4000-8000-000000165302'),'remaining Standard queue is normalized and recalculated');
SELECT ok((SELECT position=1 AND removed_at IS NULL FROM public.queue_entries WHERE order_id='00000000-0000-4000-8000-000000165303'),'Start Processing does not mutate the Tarpaulin lane');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE processing_tracking_165 AS
SELECT public.get_guest_order_tracking(
  '00000000-0000-4000-8000-000000165011',repeat('a',64),
  (SELECT (value->>'order_id')::uuid FROM payment_165)
) value;
RESET ROLE;
SELECT ok((SELECT value->>'status'='processing' AND value->>'processing_started_at' IS NOT NULL FROM processing_tracking_165),'Guest tracking reflects Processing and its start timestamp');
SELECT ok((SELECT value->'estimate' IS NOT NULL AND value->'estimate'<>'null'::jsonb AND value#>>'{estimate,calculated_at}' IS NOT NULL FROM processing_tracking_165),'Processing tracking retains the current customer-safe estimate');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000165010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.mark_book_binding_order_ready((SELECT (value->>'order_id')::uuid FROM payment_165))$$,'existing Branch Admin Ready operation accepts the Processing Guest order');
RESET ROLE;
SELECT ok((SELECT status='ready_for_claiming' AND ready_at IS NOT NULL AND completed_at IS NULL FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'canonical Guest order becomes Ready for Claiming without entering Completed');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165) AND from_status='processing' AND to_status='ready_for_claiming'),1::bigint,'Ready writes one Ready history transition');
SELECT is((SELECT count(*) FROM public.order_estimates WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),0::bigint,'Ready removes the current estimate');
SELECT is((SELECT count(*) FROM public.claim_tokens WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165) AND generation_number=1 AND status='active'),1::bigint,'existing Ready operation generates one internal active claim token');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),0::bigint,'Guest Ready fabricates no Registered notification');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE ready_tracking_165 AS
SELECT public.get_guest_order_tracking(
  '00000000-0000-4000-8000-000000165011',repeat('a',64),
  (SELECT (value->>'order_id')::uuid FROM payment_165)
) value;
RESET ROLE;
SELECT ok((SELECT value->>'status'='ready_for_claiming' AND value->>'ready_at' IS NOT NULL AND value->'estimate'='null'::jsonb FROM ready_tracking_165),'Ready tracking returns Ready timestamp and a null estimate');
SELECT ok((SELECT jsonb_path_exists(value,'$.history[*] ? (@.to_status == "ready_for_claiming")') FROM ready_tracking_165),'Ready tracking includes the customer-safe Ready transition');
SELECT ok((SELECT position('"claim_token"' in value::text)=0 AND position('"claim_pin"' in value::text)=0 AND position('"token_hash"' in value::text)=0 AND position('"encrypted_token"' in value::text)=0 AND position('"token_fingerprint"' in value::text)=0 FROM ready_tracking_165),'Ready tracking exposes no claim credential material');

-- Repeated tracking is byte-for-byte read-only across every protected lifecycle table.
CREATE TEMP TABLE tracking_state_before_165 AS
SELECT pg_catalog.jsonb_build_object(
  'orders',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.orders x WHERE x.id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'queue',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.queue_entries x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'estimates',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.order_id) FROM public.order_estimates x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'history',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.order_status_history x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'payments',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.payments x WHERE x.submission_id='00000000-0000-4000-8000-000000165101'),'[]'::jsonb),
  'claims',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.claim_tokens x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'notifications',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.notifications x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'inventory',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.inventory_transactions x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb)
) value;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE repeated_tracking_165 AS
SELECT public.get_guest_order_tracking(
  '00000000-0000-4000-8000-000000165011',repeat('a',64),
  (SELECT (value->>'order_id')::uuid FROM payment_165)
) value FROM pg_catalog.generate_series(1,2);
RESET ROLE;
CREATE TEMP TABLE tracking_state_after_165 AS
SELECT pg_catalog.jsonb_build_object(
  'orders',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.orders x WHERE x.id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'queue',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.queue_entries x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'estimates',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.order_id) FROM public.order_estimates x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'history',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.order_status_history x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'payments',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.payments x WHERE x.submission_id='00000000-0000-4000-8000-000000165101'),'[]'::jsonb),
  'claims',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.claim_tokens x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'notifications',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.notifications x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb),
  'inventory',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.inventory_transactions x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'[]'::jsonb)
) value;
SELECT ok((SELECT count(*)=2 AND count(DISTINCT value)=1 AND bool_and(value->>'status'='ready_for_claiming') FROM repeated_tracking_165),'repeated tracking returns the same Ready projection');
SELECT is((SELECT value FROM tracking_state_after_165),(SELECT value FROM tracking_state_before_165),'repeated tracking performs zero lifecycle-table mutation');
SELECT ok((SELECT status='ready_for_claiming' AND completed_at IS NULL FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_165)) AND NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_165)),'DB-1C stops before Completed and inventory consumption');

SELECT * FROM finish();
ROLLBACK;
