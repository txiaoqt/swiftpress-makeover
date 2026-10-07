BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(60);

-- Structure, ownership, dependencies, and least privilege.
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'DB-1D-A creates no Table 41');
SELECT is((SELECT count(*) FROM public.services),5::bigint,'exactly five services remain');
SELECT is((SELECT array_agg(code ORDER BY code) FROM public.services WHERE is_active AND allows_walk_in_orders),ARRAY['book_binding','bw_print','colored_print','photo_print']::text[],'Guest claim remains limited to the four approved services');
SELECT ok((SELECT allows_registered_orders AND NOT allows_walk_in_orders AND NOT requires_afa FROM public.services WHERE code='tarpaulin_printing'),'Tarpaulin remains Registered-only and non-AFA');
SELECT ok(to_regprocedure('public.get_guest_claim_credential_engine(uuid,uuid,uuid)') IS NOT NULL AND to_regprocedure('public.get_guest_claim_credential(uuid,text,uuid)') IS NOT NULL,'Guest claim engine and wrapper exist');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.get_guest_claim_credential_engine(uuid,uuid,uuid)'::regprocedure),'claim engine has the protected owner and safe attributes');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.get_guest_claim_credential(uuid,text,uuid)'::regprocedure) AND has_function_privilege('swiftpress_function_owner','public.swiftpress_is_service_role_request()','EXECUTE') AND has_function_privilege('swiftpress_function_owner','public.validate_guest_access_token(uuid,text)','EXECUTE') AND has_function_privilege('swiftpress_function_owner','public.get_guest_claim_credential_engine(uuid,uuid,uuid)','EXECUTE'),'claim wrapper has complete protected dependencies');
SELECT ok(has_function_privilege('swiftpress_registered_order_owner','public.swiftpress_is_service_role_request()','EXECUTE') AND has_function_privilege('swiftpress_registered_order_owner','extensions.pgp_sym_decrypt(bytea,text)','EXECUTE'),'claim engine has complete helper and cryptographic dependencies');
SELECT ok(has_function_privilege('service_role','public.get_guest_claim_credential(uuid,text,uuid)','EXECUTE') AND NOT has_function_privilege('anon','public.get_guest_claim_credential(uuid,text,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_guest_claim_credential(uuid,text,uuid)','EXECUTE'),'claim wrapper is service-role only');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='public.get_guest_claim_credential(uuid,text,uuid)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE'),'claim wrapper has no PUBLIC execution fallback');
SELECT ok(NOT has_function_privilege('service_role','public.get_guest_claim_credential_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('anon','public.get_guest_claim_credential_engine(uuid,uuid,uuid)','EXECUTE') AND NOT has_function_privilege('authenticated','public.get_guest_claim_credential_engine(uuid,uuid,uuid)','EXECUTE'),'internal claim engine is not an application-role boundary');
SELECT ok(NOT has_table_privilege('anon','public.claim_tokens','SELECT') AND NOT has_table_privilege('authenticated','public.claim_tokens','SELECT') AND NOT has_table_privilege('anon','public.guest_sessions','UPDATE') AND NOT has_table_privilege('authenticated','public.guest_sessions','UPDATE'),'browser roles receive no direct claim read or Guest-session mutation authority');
SELECT ok(EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='claim_tokens' AND policyname='claim_tokens_guest_claim_owner_select' AND cmd='SELECT' AND roles=ARRAY['swiftpress_registered_order_owner']::name[] AND qual LIKE '%swiftpress_is_service_role_request%' AND qual LIKE '%ready_for_claiming%' AND qual LIKE '%book_binding%' AND qual LIKE '%bw_print%' AND qual LIKE '%colored_print%' AND qual LIKE '%photo_print%'),'claim policy is protected-owner SELECT-only, trusted, Ready-only, and four-service scoped');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.orders'::regclass AND tgname='sanitize_guest_session_after_order_completed' AND NOT tgisinternal AND tgtype=17),'completion bridge is an AFTER ROW UPDATE trigger on orders');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.sanitize_guest_session_after_order_completed()'::regprocedure) AND has_function_privilege('swiftpress_function_owner','public.sanitize_guest_session(uuid,guest_session_termination_reason)','EXECUTE') AND NOT has_function_privilege('service_role','public.sanitize_guest_session_after_order_completed()','EXECUTE') AND NOT has_function_privilege('anon','public.sanitize_guest_session_after_order_completed()','EXECUTE') AND NOT has_function_privilege('authenticated','public.sanitize_guest_session_after_order_completed()','EXECUTE'),'completion trigger has the protected owner, sanitizer dependency, and closed ACL');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.release_book_binding_order(uuid,text,verification_method)'::regprocedure) AND has_function_privilege('authenticated','public.release_book_binding_order(uuid,text,verification_method)','EXECUTE') AND NOT has_function_privilege('service_role','public.release_book_binding_order(uuid,text,verification_method)','EXECUTE'),'existing Book Binding release boundary remains unchanged');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.get_registered_customer_claim_token(uuid)'::regprocedure) AND has_function_privilege('authenticated','public.get_registered_customer_claim_token(uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.get_registered_customer_claim_token(uuid)','EXECUTE'),'Registered claim boundary remains unchanged');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE') AND NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE') AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.roleid IN('swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole) AND (m.member IN('anon'::regrole,'authenticated'::regrole,'service_role'::regrole) OR m.inherit_option OR m.set_option OR (m.admin_option AND m.grantor<>'supabase_admin'::regrole))),'protected-owner schema and membership cleanup remains complete');

-- Transaction-local identities and the real integrated Guest order fixture.
INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000166001','DB-1D-A Release Branch','166 Release Avenue',true),
('00000000-0000-4000-8000-000000166002','DB-1D-A Other Branch','166 Other Avenue',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000166001' OR id='00000000-0000-4000-8000-000000166002';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('00000000-0000-4000-8000-000000166010','authenticated','authenticated','db1da-admin@example.invalid','',now(),'{}','{}',now(),now()),
('00000000-0000-4000-8000-000000166020','authenticated','authenticated','db1da-customer@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
('00000000-0000-4000-8000-000000166010','DB-1D-A Branch Admin','branch_admin','00000000-0000-4000-8000-000000166001',true),
('00000000-0000-4000-8000-000000166020','DB-1D-A Registered Customer','customer',NULL,true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,created_at) VALUES
('00000000-0000-4000-8000-000000166011','00000000-0000-4000-8000-000000166001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now()),
('00000000-0000-4000-8000-000000166012','00000000-0000-4000-8000-000000166001',extensions.crypt(repeat('b',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now()),
('00000000-0000-4000-8000-000000166013','00000000-0000-4000-8000-000000166002',extensions.crypt(repeat('c',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now());
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,anchored_at,fallback_expires_at,created_at) VALUES
('00000000-0000-4000-8000-000000166014','00000000-0000-4000-8000-000000166001',extensions.crypt(repeat('d',64),extensions.gen_salt('bf',4)),'anchored',now()+interval '30 minutes',now()-interval '30 minutes',now()+interval '71 hours',now()-interval '1 hour');

INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,branch_locked_at,configuration_locked_at,expires_at) VALUES
('00000000-0000-4000-8000-000000166101','00000000-0000-4000-8000-000000166001','00000000-0000-4000-8000-000000166011','book_binding','walk_in','payment_pending','a4',1,6,60,0,0,60,'{"version":1,"service_code":"book_binding","locked_total_amount":"60.00","locked_at":"2026-09-19T00:00:00Z"}',now(),now(),now()+interval '30 minutes'),
('00000000-0000-4000-8000-000000166104','00000000-0000-4000-8000-000000166001','00000000-0000-4000-8000-000000166014','book_binding','walk_in','converted','a4',1,1,10,0,0,10,'{"version":1}',now(),now(),now()+interval '30 minutes');
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,configuration_locked_at) VALUES
('00000000-0000-4000-8000-000000166102','00000000-0000-4000-8000-000000166001','00000000-0000-4000-8000-000000166020','book_binding','registered','converted',1,1,10,0,0,10,now()),
('00000000-0000-4000-8000-000000166103','00000000-0000-4000-8000-000000166001','00000000-0000-4000-8000-000000166020','tarpaulin_printing','registered','converted',1,1,100,0,0,100,now());
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status) VALUES
('00000000-0000-4000-8000-000000166201','00000000-0000-4000-8000-000000166101',1,'walk_in_temporary','release-166.pdf','application/pdf','pdf',2048,repeat('1',64),repeat('1',64),'order-files','walk-in/166/release.pdf',6,'valid');
INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,description,quantity,unit_amount,metadata) VALUES
('00000000-0000-4000-8000-000000166101','book_binding_base','book_binding','DB-1D-A Book Binding',1,60,'{}');
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,guest_session_id,service_code,order_type,status,queue_lane,quantity,total_pages,total_amount,customer_display_name_snapshot,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at,completed_at) VALUES
('00000000-0000-4000-8000-000000166302','DB1DA-REGISTERED-166','00000000-0000-4000-8000-000000166102','00000000-0000-4000-8000-000000166001','00000000-0000-4000-8000-000000166020',NULL,'book_binding','registered','ready_for_claiming','standard',1,1,10,'DB-1D-A Registered Customer','Book Binding','{}',now(),now(),now(),NULL),
('00000000-0000-4000-8000-000000166303','DB1DA-TARPAULIN-166','00000000-0000-4000-8000-000000166103','00000000-0000-4000-8000-000000166001','00000000-0000-4000-8000-000000166020',NULL,'tarpaulin_printing','registered','ready_for_claiming','tarpaulin',1,1,100,'DB-1D-A Registered Customer','Tarpaulin Printing','{}',now(),now(),now(),NULL),
('00000000-0000-4000-8000-000000166304','DB1DA-COMPLETED-166','00000000-0000-4000-8000-000000166104','00000000-0000-4000-8000-000000166001',NULL,'00000000-0000-4000-8000-000000166014','book_binding','walk_in','completed','standard',1,1,10,'Walk-In Customer','Book Binding','{}',now(),now(),now(),now());

-- DB-1B creates the canonical Pending order and anchors the Guest session.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE payment_166 AS
SELECT public.select_guest_payment(
  '00000000-0000-4000-8000-000000166011',repeat('a',64),
  '00000000-0000-4000-8000-000000166101','cash'
) value;
GRANT SELECT ON payment_166 TO authenticated;
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011',repeat('a',64),(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'P0002','SwiftPress claim credential is unavailable','Pending order has no Guest claim credential');
RESET ROLE;
SELECT ok((SELECT value->>'payment_status'='pending' AND value->>'method'='cash' AND value->>'order_status'='pending' FROM payment_166),'DB-1B creates the canonical Pending Cash handoff');
SELECT ok((SELECT count(*)=1 AND bool_and(order_type='walk_in' AND customer_id IS NULL AND guest_session_id='00000000-0000-4000-8000-000000166011' AND branch_id='00000000-0000-4000-8000-000000166001' AND queue_lane='standard' AND status='pending') FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000166101') AND (SELECT status='anchored' FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000166011'),'canonical order and anchored Guest identity are preserved');

-- Existing Branch Admin boundaries advance the actual order to Ready.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000166010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.confirm_branch_admin_walk_in_payment((SELECT (value->>'order_id')::uuid FROM payment_166))$$,'Branch Admin confirms the Guest Cash order');
RESET ROLE;
SELECT ok((SELECT status='confirmed' FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_166)) AND (SELECT count(*)=1 FROM public.queue_entries WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166) AND queue_lane='standard' AND removed_at IS NULL),'confirmation creates Confirmed plus one active Standard queue entry');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011',repeat('a',64),(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'P0002','SwiftPress claim credential is unavailable','Confirmed order has no Guest claim credential');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000166010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.start_next_book_binding_order((SELECT (value->>'order_id')::uuid FROM payment_166))$$,'existing Start Processing accepts the canonical Guest order');
RESET ROLE;
SELECT ok((SELECT status='processing' AND processing_started_at IS NOT NULL FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_166)) AND NOT EXISTS(SELECT 1 FROM public.queue_entries WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166) AND removed_at IS NULL),'Start Processing moves the Guest order to Processing and removes its active queue entry');
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011',repeat('a',64),(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'P0002','SwiftPress claim credential is unavailable','Processing order has no Guest claim credential');
RESET ROLE;

UPDATE public.branch_inventory
SET quantity_on_hand=1000
WHERE branch_id='00000000-0000-4000-8000-000000166001'
  AND inventory_item_id IN (
    SELECT rule.inventory_item_id
    FROM public.inventory_usage_rules AS rule
    JOIN public.inventory_items AS item ON item.id=rule.inventory_item_id
    WHERE rule.service_code='book_binding' AND rule.is_active AND item.is_active
      AND (rule.paper_size IS NULL OR rule.paper_size='a4')
      AND rule.coverage_tier_id IS NULL AND rule.photo_option_id IS NULL
      AND rule.photo_material IS NULL AND rule.finishing_code IS NULL
      AND rule.tarpaulin_material_id IS NULL AND rule.tarpaulin_addon_code IS NULL
  );
CREATE TEMP TABLE inventory_before_166 AS
SELECT stock.inventory_item_id,stock.quantity_on_hand
FROM public.branch_inventory AS stock
WHERE stock.branch_id='00000000-0000-4000-8000-000000166001'
  AND stock.inventory_item_id IN (
    SELECT rule.inventory_item_id FROM public.inventory_usage_rules AS rule
    JOIN public.inventory_items AS item ON item.id=rule.inventory_item_id
    WHERE rule.service_code='book_binding' AND rule.is_active AND item.is_active
      AND (rule.paper_size IS NULL OR rule.paper_size='a4')
      AND rule.coverage_tier_id IS NULL AND rule.photo_option_id IS NULL
      AND rule.photo_material IS NULL AND rule.finishing_code IS NULL
      AND rule.tarpaulin_material_id IS NULL AND rule.tarpaulin_addon_code IS NULL
  );
SELECT ok((SELECT count(*)>0 AND bool_and(quantity_on_hand=1000) FROM inventory_before_166),'sufficient real Book Binding inventory is preloaded without bypassing validation');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000166010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.mark_book_binding_order_ready((SELECT (value->>'order_id')::uuid FROM payment_166))$$,'existing Mark Ready accepts the Processing Guest order');
RESET ROLE;
SELECT ok((SELECT status='ready_for_claiming' AND ready_at IS NOT NULL AND completed_at IS NULL FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'real Guest order reaches Ready for Claiming');
SELECT is((SELECT count(*) FROM public.claim_tokens WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166) AND status='active' AND encrypted_token IS NOT NULL),1::bigint,'existing Ready operation creates one active encrypted claim token');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),0::bigint,'Ready creates no fabricated Registered notification for Guest');

-- Guest claim isolation and exact presentation credential.
CREATE TEMP TABLE claim_read_before_166 AS
SELECT pg_catalog.jsonb_build_object(
  'order',(SELECT pg_catalog.to_jsonb(x) FROM public.orders x WHERE x.id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'claim',(SELECT pg_catalog.to_jsonb(x) FROM public.claim_tokens x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'releases',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.release_records x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'[]'::jsonb),
  'inventory',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.inventory_transactions x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'[]'::jsonb),
  'history',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.order_status_history x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'[]'::jsonb)
) value;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011','bad',(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'28000','SwiftPress Guest credentials are invalid','invalid Guest token fails closed');
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166012',repeat('b',64),(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'P0002','SwiftPress claim credential is unavailable','same-branch cross-session claim fails closed');
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166013',repeat('c',64),(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'P0002','SwiftPress claim credential is unavailable','cross-branch claim fails closed');
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011',repeat('a',64),'00000000-0000-4000-8000-000000166999')$$,'P0002','SwiftPress claim credential is unavailable','guessed order claim fails closed');
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011',repeat('a',64),'00000000-0000-4000-8000-000000166302')$$,'P0002','SwiftPress claim credential is unavailable','Registered order claim fails closed');
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011',repeat('a',64),'00000000-0000-4000-8000-000000166303')$$,'P0002','SwiftPress claim credential is unavailable','Tarpaulin order claim fails closed');
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166014',repeat('d',64),'00000000-0000-4000-8000-000000166304')$$,'P0002','SwiftPress claim credential is unavailable','Completed order claim fails closed');
CREATE TEMP TABLE credential_166 AS
SELECT public.get_guest_claim_credential(
  '00000000-0000-4000-8000-000000166011',repeat('a',64),
  (SELECT (value->>'order_id')::uuid FROM payment_166)
) value;
GRANT SELECT ON credential_166 TO authenticated;
CREATE TEMP TABLE repeated_credential_166 AS
SELECT public.get_guest_claim_credential(
  '00000000-0000-4000-8000-000000166011',repeat('a',64),
  (SELECT (value->>'order_id')::uuid FROM payment_166)
) value;
RESET ROLE;
SELECT ok((SELECT value->>'order_id'=(SELECT value->>'order_id' FROM payment_166) AND value->>'order_reference' IS NOT NULL AND value->>'token' ~ '^[0-9]{6,8}$' FROM credential_166),'Guest receives the exact canonical order reference and presentation token');
SELECT ok((SELECT (SELECT array_agg(key ORDER BY key) FROM jsonb_object_keys(value) key)=ARRAY['order_id','order_reference','token']::text[] AND position('token_hash' in value::text)=0 AND position('encrypted_token' in value::text)=0 AND position('token_fingerprint' in value::text)=0 AND position('generation_number' in value::text)=0 FROM credential_166),'claim response exposes only approved presentation fields');
SELECT is((SELECT value FROM repeated_credential_166),(SELECT value FROM credential_166),'repeated Guest claim read returns the same credential');
CREATE TEMP TABLE claim_read_after_166 AS
SELECT pg_catalog.jsonb_build_object(
  'order',(SELECT pg_catalog.to_jsonb(x) FROM public.orders x WHERE x.id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'claim',(SELECT pg_catalog.to_jsonb(x) FROM public.claim_tokens x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'releases',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.release_records x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'[]'::jsonb),
  'inventory',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.inventory_transactions x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'[]'::jsonb),
  'history',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.order_status_history x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'[]'::jsonb)
) value;
SELECT is((SELECT value FROM claim_read_after_166),(SELECT value FROM claim_read_before_166),'claim retrieval performs zero order, claim, release, inventory, or history mutation');

-- The exact Guest-read token enters the unchanged Branch Admin release RPC.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000166010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order((SELECT (value->>'order_id')::uuid FROM payment_166),(SELECT value->>'token' FROM credential_166),'pin_entry')$$,'the exact Guest-read token completes through the existing release RPC');
RESET ROLE;
SELECT ok((SELECT status='completed' AND completed_at IS NOT NULL FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'release completes the canonical Guest order');
SELECT ok((SELECT status='invalidated' AND encrypted_token IS NULL AND invalidated_at IS NOT NULL AND invalidation_reason='order_completed' FROM public.claim_tokens WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'release invalidates and clears the claim token');
SELECT is((SELECT invalidated_by FROM public.claim_tokens WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'00000000-0000-4000-8000-000000166010'::uuid,'claim invalidation records the Branch Admin');
SELECT ok((SELECT count(*)=1 AND bool_and(branch_id='00000000-0000-4000-8000-000000166001' AND verification_method='pin_entry' AND action_type='order_released' AND performed_by='00000000-0000-4000-8000-000000166010') FROM public.release_records WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'release writes exactly one assigned-branch PIN release record');
SELECT ok((SELECT count(*)=(SELECT count(*) FROM inventory_before_166) AND count(*)>0 AND bool_and(transaction_type='automatic_deduction' AND quantity_delta<0 AND quantity_after=quantity_before+quantity_delta AND performed_by='00000000-0000-4000-8000-000000166010') FROM public.inventory_transactions WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),'release produces the complete negative automatic inventory ledger');
SELECT ok(NOT EXISTS(SELECT 1 FROM inventory_before_166 before_record JOIN public.inventory_transactions transaction_record ON transaction_record.inventory_item_id=before_record.inventory_item_id AND transaction_record.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166) JOIN public.branch_inventory stock ON stock.branch_id='00000000-0000-4000-8000-000000166001' AND stock.inventory_item_id=before_record.inventory_item_id WHERE transaction_record.quantity_before<>before_record.quantity_on_hand OR stock.quantity_on_hand<>transaction_record.quantity_after),'branch stock reconciles exactly with ledger before/after quantities');
SELECT is((SELECT count(*) FROM public.order_status_history WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166) AND from_status='ready_for_claiming' AND to_status='completed'),1::bigint,'release writes exactly one Ready-to-Completed history transition');
SELECT is((SELECT count(*) FROM public.notifications WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),0::bigint,'completion creates no fabricated Registered notification for Guest');
SELECT ok((SELECT status='terminated' AND terminated_at IS NOT NULL AND termination_reason='order_completed' AND sanitized_at IS NOT NULL FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000166011'),'completion terminates and sanitizes the anchored Guest session');
SELECT is((SELECT access_token_hash FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000166011'),'sanitized:00000000-0000-4000-8000-000000166011','completion replaces the Guest access-token hash with the sanitized marker');
SELECT ok((SELECT retention_delete_at IS NOT NULL AND deleted_at IS NULL FROM public.order_files WHERE id='00000000-0000-4000-8000-000000166201'),'release preserves the canonical file and sets its retention deadline');

-- Sanitized credentials die, and duplicate release cannot repeat effects.
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.get_guest_claim_credential('00000000-0000-4000-8000-000000166011',repeat('a',64),(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'28000','SwiftPress Guest credentials are invalid or expired','old Guest token cannot read the completed claim credential');
SELECT throws_ok($$SELECT public.get_guest_order_tracking('00000000-0000-4000-8000-000000166011',repeat('a',64),(SELECT (value->>'order_id')::uuid FROM payment_166))$$,'28000','SwiftPress Guest credentials are invalid or expired','old Guest token cannot track the completed order');
RESET ROLE;
CREATE TEMP TABLE completed_state_166 AS
SELECT pg_catalog.jsonb_build_object(
  'order',(SELECT pg_catalog.to_jsonb(x) FROM public.orders x WHERE x.id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'claim',(SELECT pg_catalog.to_jsonb(x) FROM public.claim_tokens x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'releases',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.release_records x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'inventory',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.inventory_transactions x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'history',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.order_status_history x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'session',(SELECT pg_catalog.to_jsonb(x) FROM public.guest_sessions x WHERE x.id='00000000-0000-4000-8000-000000166011')
) value;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000166010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_book_binding_order((SELECT (value->>'order_id')::uuid FROM payment_166),(SELECT value->>'token' FROM credential_166),'pin_entry')$$,'55000','SwiftPress order is not ready for release','duplicate release fails closed after completion');
RESET ROLE;
SELECT is((SELECT value FROM completed_state_166),pg_catalog.jsonb_build_object(
  'order',(SELECT pg_catalog.to_jsonb(x) FROM public.orders x WHERE x.id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'claim',(SELECT pg_catalog.to_jsonb(x) FROM public.claim_tokens x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'releases',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.release_records x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'inventory',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.inventory_transactions x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'history',(SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(x) ORDER BY x.id) FROM public.order_status_history x WHERE x.order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)),
  'session',(SELECT pg_catalog.to_jsonb(x) FROM public.guest_sessions x WHERE x.id='00000000-0000-4000-8000-000000166011')
),'duplicate release creates no second record, inventory deduction, history, token, order, or session mutation');
SELECT ok((SELECT status='completed' FROM public.orders WHERE id=(SELECT (value->>'order_id')::uuid FROM payment_166)) AND (SELECT status='invalidated' FROM public.claim_tokens WHERE order_id=(SELECT (value->>'order_id')::uuid FROM payment_166)) AND (SELECT status='terminated' FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000166011'),'DB-1D-A ends at Completed with invalidated claim and terminated Guest session');

SELECT * FROM finish();
ROLLBACK;
