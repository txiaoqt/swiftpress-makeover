BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(64);

-- Source/authority contract.
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),40::bigint,'DB-1B creates no Table 41');
SELECT is((SELECT count(*) FROM public.services),5::bigint,'exactly five services remain');
SELECT is((SELECT array_agg(code ORDER BY code) FROM public.services WHERE is_active AND allows_walk_in_orders),ARRAY['book_binding','bw_print','colored_print','photo_print']::text[],'Guest payment eligibility remains exactly the four approved services');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.select_guest_payment(uuid,text,uuid,public.payment_method)'::regprocedure,
 'public.get_guest_payment_state(uuid,text,uuid)'::regprocedure,
 'public.attach_guest_paymongo_checkout(uuid,text,uuid,text,text)'::regprocedure,
 'public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure,
 'public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure)),5::bigint,'all five DB-1B public boundaries exist');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.select_guest_payment(uuid,text,uuid,public.payment_method)'::regprocedure,
 'public.get_guest_payment_state(uuid,text,uuid)'::regprocedure,
 'public.attach_guest_paymongo_checkout(uuid,text,uuid,text,text)'::regprocedure)
 AND pg_get_userbyid(proowner)='swiftpress_function_owner' AND prosecdef
 AND proconfig @> ARRAY['search_path=pg_catalog']),3::bigint,'Guest payment wrappers use the protected function owner');
SELECT is((SELECT count(*) FROM pg_proc WHERE oid IN(
 'public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method)'::regprocedure,
 'public.get_guest_payment_state_engine(uuid,uuid,uuid)'::regprocedure,
 'public.attach_guest_paymongo_checkout_engine(uuid,uuid,uuid,text,text)'::regprocedure,
 'public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure,
 'public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure)
 AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef
 AND proconfig @> ARRAY['search_path=pg_catalog']),5::bigint,'Guest mutation engines and dispatcher use the protected order owner');
SELECT ok(has_function_privilege('service_role','public.select_guest_payment(uuid,text,uuid,public.payment_method)','EXECUTE')
 AND has_function_privilege('service_role','public.get_guest_payment_state(uuid,text,uuid)','EXECUTE')
 AND has_function_privilege('service_role','public.attach_guest_paymongo_checkout(uuid,text,uuid,text,text)','EXECUTE')
 AND has_function_privilege('service_role','public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE')
 AND has_function_privilege('service_role','public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE'),'service_role has only the intended server execution boundaries');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl,acldefault('f',p.proowner))) a
 WHERE p.oid IN('public.select_guest_payment(uuid,text,uuid,public.payment_method)'::regprocedure,
 'public.get_guest_payment_state(uuid,text,uuid)'::regprocedure,
 'public.attach_guest_paymongo_checkout(uuid,text,uuid,text,text)'::regprocedure,
 'public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure,
 'public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure)
 AND a.grantee=0 AND a.privilege_type='EXECUTE'),'DB-1B exposes no PUBLIC execution fallback');
SELECT ok(NOT has_function_privilege('anon','public.select_guest_payment(uuid,text,uuid,public.payment_method)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.select_guest_payment(uuid,text,uuid,public.payment_method)','EXECUTE')
 AND NOT has_function_privilege('anon','public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE'),'browser roles cannot execute Guest payment or gateway boundaries');
SELECT ok(NOT EXISTS(
 SELECT 1 FROM unnest(ARRAY['anon','authenticated','service_role']) role_name,
   unnest(ARRAY['order_submissions','order_files','submission_cost_items','payments','orders','order_status_history','queue_entries']) table_name,
   unnest(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER']) privilege_name
 WHERE has_table_privilege(role_name,'public.'||table_name,privilege_name)
 ) AND NOT EXISTS(
 SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
 CROSS JOIN LATERAL aclexplode(COALESCE(c.relacl,acldefault('r',c.relowner))) a
 WHERE n.nspname='public'
   AND c.relname=ANY(ARRAY['order_submissions','order_files','submission_cost_items','payments','orders','order_status_history','queue_entries'])
   AND a.grantee=0 AND a.privilege_type=ANY(ARRAY['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER'])
),'PUBLIC-facing application roles have no direct DB-1B table authority');
SELECT ok(NOT has_function_privilege('service_role','public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method)','EXECUTE')
 AND NOT has_function_privilege('service_role','public.get_guest_payment_state_engine(uuid,uuid,uuid)','EXECUTE')
 AND NOT has_function_privilege('service_role','public.attach_guest_paymongo_checkout_engine(uuid,uuid,uuid,text,text)','EXECUTE')
 AND NOT has_function_privilege('anon','public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.select_guest_payment_engine(uuid,uuid,uuid,public.payment_method)','EXECUTE'),'Guest payment engines remain internal to the protected wrapper owner');
SELECT ok(to_regprocedure('public.prepare_payment_engine(uuid,uuid,uuid,uuid,public.payment_method)') IS NULL
 AND to_regprocedure('public.get_payment_state_engine(uuid,uuid,uuid,uuid)') IS NULL
 AND to_regprocedure('public.attach_paymongo_checkout_engine(uuid,uuid,uuid,uuid,text,text)') IS NULL
 AND to_regprocedure('public.confirm_paymongo_payment_engine(uuid,text,text,bigint,timestamptz,text,boolean)') IS NULL,'rejected actor-neutral engines remain absent');
SELECT ok((SELECT proargnames=ARRAY['p_payment_id','p_checkout_session_id','p_provider_payment_id','p_amount_centavos','p_paid_at','p_event_id','p_livemode']::text[]
 AND pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef
 FROM pg_proc WHERE oid='public.confirm_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure),'trusted dispatcher has the explicit protected gateway contract');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef
 AND proconfig @> ARRAY['search_path=pg_catalog']
 FROM pg_proc WHERE oid='public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'::regprocedure)
 AND has_function_privilege('service_role','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE')
 AND NOT has_function_privilege('authenticated','public.confirm_registered_customer_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)','EXECUTE'),'frozen Registered finalizer metadata and gateway ACL remain intact');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef
 AND proconfig @> ARRAY['search_path=pg_catalog']
 FROM pg_proc WHERE oid='public.confirm_branch_admin_walk_in_payment(uuid)'::regprocedure)
 AND has_function_privilege('authenticated','public.confirm_branch_admin_walk_in_payment(uuid)','EXECUTE')
 AND NOT has_function_privilege('service_role','public.confirm_branch_admin_walk_in_payment(uuid)','EXECUTE'),'Branch Admin confirmation metadata and ACL remain intact');
SELECT ok((SELECT NOT allows_walk_in_orders AND allows_registered_orders AND NOT requires_afa FROM public.services WHERE code='tarpaulin_printing')
 AND NOT EXISTS(SELECT 1 FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid
   WHERE p.polname LIKE '%guest_payment%'
     AND lower(COALESCE(pg_get_expr(p.polqual,p.polrelid),'')||' '||COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'')) LIKE '%tarpaulin_printing%'),'Guest payment policy authority excludes Tarpaulin while Registered Tarpaulin remains enabled');
SELECT ok(NOT has_schema_privilege('swiftpress_function_owner','public','CREATE')
 AND NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),'protected owners retain no schema CREATE privilege');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.roleid IN(
 'swiftpress_function_owner'::regrole,'swiftpress_registered_order_owner'::regrole)
 AND (m.member IN('anon'::regrole,'authenticated'::regrole,'service_role'::regrole)
   OR m.inherit_option OR m.set_option
   OR (m.admin_option AND m.grantor<>'supabase_admin'::regrole))),'temporary owner memberships are cleaned');

-- Transaction-local Guest fixtures.
INSERT INTO public.branches(id,name,address,is_active) VALUES
('00000000-0000-4000-8000-000000164001','DB-1B Branch','QA',true);
UPDATE public.branches SET operating_hours=(
  SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb)
  FROM generate_series(1,7) day
) WHERE id='00000000-0000-4000-8000-000000164001';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000164010','authenticated','authenticated','db1b-admin@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-4000-8000-000000164010','DB-1B Admin','branch_admin','00000000-0000-4000-8000-000000164001',true);
INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,submission_expires_at,created_at) VALUES
('00000000-0000-4000-8000-000000164011','00000000-0000-4000-8000-000000164001',extensions.crypt(repeat('a',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now()),
('00000000-0000-4000-8000-000000164012','00000000-0000-4000-8000-000000164001',extensions.crypt(repeat('b',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now()),
('00000000-0000-4000-8000-000000164013','00000000-0000-4000-8000-000000164001',extensions.crypt(repeat('c',64),extensions.gen_salt('bf',4)),'open',now()-interval '1 minute',now()-interval '1 hour'),
('00000000-0000-4000-8000-000000164014','00000000-0000-4000-8000-000000164001',extensions.crypt(repeat('d',64),extensions.gen_salt('bf',4)),'open',now()+interval '30 minutes',now());
INSERT INTO public.order_submissions(id,branch_id,guest_session_id,service_code,order_type,status,paper_size,quantity,total_pages,subtotal_amount,finishing_amount,addon_amount,total_amount,calculation_snapshot,branch_locked_at,configuration_locked_at,expires_at) VALUES
('00000000-0000-4000-8000-000000164101','00000000-0000-4000-8000-000000164001','00000000-0000-4000-8000-000000164011','book_binding','walk_in','payment_pending','a4',2,10,100,0,0,100,'{"version":1,"service_code":"book_binding","locked_total_amount":"100.00","locked_at":"2026-09-19T00:00:00Z"}',now(),now(),now()+interval '30 minutes'),
('00000000-0000-4000-8000-000000164102','00000000-0000-4000-8000-000000164001','00000000-0000-4000-8000-000000164012','book_binding','walk_in','payment_pending','a4',1,5,50,0,0,50,'{"version":1,"service_code":"book_binding","locked_total_amount":"50.00","locked_at":"2026-09-19T00:00:00Z"}',now(),now(),now()+interval '30 minutes'),
('00000000-0000-4000-8000-000000164103','00000000-0000-4000-8000-000000164001','00000000-0000-4000-8000-000000164014','book_binding','walk_in','payment_pending','a4',1,6,60,0,0,60,'{"version":1,"service_code":"book_binding","locked_total_amount":"60.00","locked_at":"2026-09-19T00:00:00Z"}',now(),now(),now()+interval '30 minutes');
INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,sha256_hex,canonical_sha256_hex,original_bucket,original_object_path,page_count,validation_status) VALUES
('00000000-0000-4000-8000-000000164201','00000000-0000-4000-8000-000000164101',1,'walk_in_temporary','online-164.pdf','application/pdf','pdf',2048,repeat('1',64),repeat('1',64),'order-files','walk-in/164/online.pdf',10,'valid'),
('00000000-0000-4000-8000-000000164202','00000000-0000-4000-8000-000000164102',1,'walk_in_temporary','cash-164.pdf','application/pdf','pdf',1024,repeat('2',64),repeat('2',64),'order-files','walk-in/164/cash.pdf',5,'valid'),
('00000000-0000-4000-8000-000000164203','00000000-0000-4000-8000-000000164103',1,'walk_in_temporary','counter-164.pdf','application/pdf','pdf',1024,repeat('3',64),repeat('3',64),'order-files','walk-in/164/counter.pdf',6,'valid');
INSERT INTO public.submission_cost_items(submission_id,item_type,service_code,description,quantity,unit_amount,metadata) VALUES
('00000000-0000-4000-8000-000000164101','book_binding_base','book_binding','DB-1B Book Binding',1,100,'{}'),
('00000000-0000-4000-8000-000000164102','book_binding_base','book_binding','DB-1B Cash Book Binding',1,50,'{}'),
('00000000-0000-4000-8000-000000164103','book_binding_base','book_binding','DB-1B Counter Book Binding',1,60,'{}');
CREATE TEMP TABLE inventory_164 AS SELECT count(*)::bigint AS transaction_count FROM public.inventory_transactions;

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164011','bad','00000000-0000-4000-8000-000000164101','cash')$$,'28000','SwiftPress Guest credentials are invalid','invalid Guest token fails closed');
SELECT throws_ok($$SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164013',repeat('c',64),'00000000-0000-4000-8000-000000164101','cash')$$,'28000','SwiftPress Guest credentials are invalid or expired','expired or cross-session Guest fails closed');
CREATE TEMP TABLE cash_164 AS SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164011',repeat('a',64),'00000000-0000-4000-8000-000000164101','cash') value;
RESET ROLE;

SELECT ok((SELECT value->>'payment_status'='pending' AND value->>'order_status'='pending' AND value->>'order_id' IS NOT NULL FROM cash_164),'Cash selection creates the canonical Pending order');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000164101'),1::bigint,'exactly one canonical order exists');
SELECT ok((SELECT customer_id IS NULL AND guest_session_id='00000000-0000-4000-8000-000000164011' AND order_type='walk_in' AND status='pending' AND queue_lane='standard' AND total_amount=100 FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000164101'),'canonical order preserves Guest identity, total, and Standard Pending state');
SELECT ok((SELECT customer_display_name_snapshot='Walk-in Customer' AND service_display_name_snapshot='Book Binding' AND jsonb_array_length(pricing_snapshot->'cost_items')=1 FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000164101'),'canonical order contains immutable display and cost snapshots');
SELECT is((SELECT count(*) FROM public.order_status_history h JOIN public.orders o ON o.id=h.order_id WHERE o.submission_id='00000000-0000-4000-8000-000000164101' AND h.from_status IS NULL AND h.to_status='pending' AND h.actor_type='system'),1::bigint,'initial NULL to pending history exists exactly once');
SELECT is((SELECT count(*) FROM public.queue_entries q JOIN public.orders o ON o.id=q.order_id WHERE o.submission_id='00000000-0000-4000-8000-000000164101'),0::bigint,'Pending order is not queued');
SELECT ok((SELECT status='anchored' AND anchored_at IS NOT NULL AND fallback_expires_at IS NOT NULL FROM public.guest_sessions WHERE id='00000000-0000-4000-8000-000000164011'),'payment selection anchors the Guest session');
SELECT is((SELECT order_id FROM public.order_files WHERE id='00000000-0000-4000-8000-000000164201'),(SELECT id FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000164101'),'all active production files link to the canonical order');

SET LOCAL ROLE service_role;
CREATE TEMP TABLE retry_164 AS SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164011',repeat('a',64),'00000000-0000-4000-8000-000000164101','cash') value;
CREATE TEMP TABLE counter_164 AS SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164011',repeat('a',64),'00000000-0000-4000-8000-000000164101','gcash_counter') value;
CREATE TEMP TABLE online_164 AS SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164011',repeat('a',64),'00000000-0000-4000-8000-000000164101','gcash_online') value;
SELECT lives_ok($$SELECT public.attach_guest_paymongo_checkout('00000000-0000-4000-8000-000000164011',repeat('a',64),(SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','https://checkout.paymongo.com/cs_guest164')$$,'PayMongo checkout attaches to the Online attempt');
RESET ROLE;
CREATE TEMP TABLE checkout_attachment_164 AS
SELECT pg_catalog.to_jsonb(payment_record) AS payment_row,payment_record.provider_reference,
 payment_record.metadata->>'checkout_url' AS checkout_url,
 payment_record.metadata->>'checkout_attached_at' AS checkout_attached_at
FROM public.payments AS payment_record
WHERE payment_record.id=(SELECT (value->>'payment_id')::uuid FROM online_164);
SELECT ok((SELECT provider_reference='cs_guest164'
 AND checkout_url='https://checkout.paymongo.com/cs_guest164'
 AND checkout_attached_at IS NOT NULL FROM checkout_attachment_164),'initial checkout attachment persists the exact reference URL and attachment timestamp');
SET LOCAL ROLE service_role;
SELECT lives_ok($$SELECT public.attach_guest_paymongo_checkout('00000000-0000-4000-8000-000000164011',repeat('a',64),(SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','https://checkout.paymongo.com/cs_guest164')$$,'exact checkout retry returns the existing attachment without rewriting it');
RESET ROLE;
SELECT ok((SELECT pg_catalog.to_jsonb(p)=s.payment_row
 AND p.provider_reference IS NOT DISTINCT FROM s.provider_reference
 AND p.metadata->>'checkout_url' IS NOT DISTINCT FROM s.checkout_url
 AND p.metadata->>'checkout_attached_at' IS NOT DISTINCT FROM s.checkout_attached_at
 FROM public.payments p CROSS JOIN checkout_attachment_164 s
 WHERE p.id=(SELECT (value->>'payment_id')::uuid FROM online_164)),'exact checkout retry preserves reference URL and attachment timestamp byte-for-byte');
SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.attach_guest_paymongo_checkout('00000000-0000-4000-8000-000000164011',repeat('a',64),(SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','https://checkout.paymongo.com/cs_changed164')$$,'55000','SwiftPress Guest checkout attachment is inconsistent','same checkout session with a different URL fails closed');
SELECT throws_ok($$SELECT public.attach_guest_paymongo_checkout('00000000-0000-4000-8000-000000164011',repeat('a',64),(SELECT (value->>'payment_id')::uuid FROM online_164),'cs_different164','https://checkout.paymongo.com/cs_different164')$$,'55000','SwiftPress Guest checkout attachment is inconsistent','different checkout session fails closed');
RESET ROLE;
SELECT ok((SELECT pg_catalog.to_jsonb(p)=s.payment_row
 AND p.provider_reference IS NOT DISTINCT FROM s.provider_reference
 AND p.metadata->>'checkout_url' IS NOT DISTINCT FROM s.checkout_url
 AND p.metadata->>'checkout_attached_at' IS NOT DISTINCT FROM s.checkout_attached_at
 FROM public.payments p CROSS JOIN checkout_attachment_164 s
 WHERE p.id=(SELECT (value->>'payment_id')::uuid FROM online_164)),'contradictory checkout retries leave the persisted attachment unchanged');
SET LOCAL ROLE service_role;
CREATE TEMP TABLE state_164 AS SELECT public.get_guest_payment_state('00000000-0000-4000-8000-000000164011',repeat('a',64),'00000000-0000-4000-8000-000000164101') value;
RESET ROLE;
SELECT is((SELECT value->>'order_id' FROM retry_164),(SELECT value->>'order_id' FROM cash_164),'same-method retry reuses order identity');
SELECT is((SELECT value->>'order_id' FROM counter_164),(SELECT value->>'order_id' FROM cash_164),'Cash to counter switch preserves order identity');
SELECT is((SELECT value->>'order_id' FROM online_164),(SELECT value->>'order_id' FROM cash_164),'counter to Online switch preserves order identity');
SELECT ok((SELECT count(*)=3 AND count(*) FILTER(WHERE status='pending' AND order_id IS NOT NULL)=1 AND count(*) FILTER(WHERE status='expired' AND order_id IS NULL AND metadata->>'expired_reason'='payment_method_changed')=2 FROM public.payments WHERE submission_id='00000000-0000-4000-8000-000000164101'),'method switching preserves history with one order-linked active payment');
SELECT ok((SELECT value->>'payment_method'='gcash_online' AND value->>'provider_reference'='cs_guest164' AND value->>'order_status'='pending' FROM state_164),'anchored Guest reads authoritative current payment state');
CREATE TEMP TABLE provider_164 AS SELECT pg_catalog.clock_timestamp() AS paid_at;
GRANT SELECT ON provider_164 TO service_role;

SET LOCAL ROLE service_role;
SELECT throws_ok($$SELECT public.confirm_guest_paymongo_payment((SELECT (value->>'payment_id')::uuid FROM online_164),'cs_wrong','pay_guest164',10000,(SELECT paid_at FROM provider_164),'evt_guest164',false)$$,'55000','SwiftPress locked Guest transaction does not match the provider payment','mismatched checkout confirmation fails closed');
SELECT throws_ok($$SELECT public.confirm_guest_paymongo_payment((SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','pay_guest164',9999,(SELECT paid_at FROM provider_164),'evt_guest164',false)$$,'55000','SwiftPress locked Guest transaction does not match the provider payment','mismatched provider amount fails closed');
CREATE TEMP TABLE finalized_164 AS SELECT public.confirm_paymongo_payment((SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','pay_guest164',10000,(SELECT paid_at FROM provider_164),'evt_guest164',false) value;
CREATE TEMP TABLE repeated_164 AS SELECT public.confirm_paymongo_payment((SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','pay_guest164',10000,(SELECT paid_at FROM provider_164),'evt_guest164',false) value;
RESET ROLE;
SELECT ok((SELECT value->>'order_id'=(SELECT value->>'order_id' FROM cash_164) AND value->>'status'='successful' FROM finalized_164),'dispatcher confirms the same canonical Guest order');
SELECT ok((SELECT status='confirmed' AND confirmed_at=(SELECT paid_at FROM provider_164) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000164101')
 AND (SELECT status='successful' AND paid_at=(SELECT paid_at FROM provider_164) AND metadata->>'provider_payment_id'='pay_guest164' FROM public.payments WHERE id=(SELECT (value->>'payment_id')::uuid FROM online_164)),'Online confirmation atomically records authoritative order and payment state');
SELECT ok((SELECT (value->>'already_finalized')::boolean FROM repeated_164),'duplicate identical provider delivery is idempotent');
SELECT is((SELECT count(*) FROM public.order_status_history h JOIN public.orders o ON o.id=h.order_id WHERE o.submission_id='00000000-0000-4000-8000-000000164101' AND h.from_status='pending' AND h.to_status='confirmed' AND h.actor_type='payment_gateway'),1::bigint,'Online confirmation records one pending to confirmed history');
SELECT is((SELECT count(*) FROM public.queue_entries q JOIN public.orders o ON o.id=q.order_id WHERE o.submission_id='00000000-0000-4000-8000-000000164101' AND q.queue_lane='standard' AND q.removed_at IS NULL),1::bigint,'Online confirmation enqueues once in Standard');
SELECT is((SELECT count(*) FROM public.notifications n JOIN public.orders o ON o.id=n.order_id WHERE o.submission_id='00000000-0000-4000-8000-000000164101'),0::bigint,'Guest Online confirmation creates no Registered notification');

-- A delayed identical webhook remains idempotent after legitimate production progression.
CREATE TEMP TABLE progression_164 AS SELECT pg_catalog.clock_timestamp() AS progressed_at;
UPDATE public.orders SET status='processing',processing_started_at=(SELECT progressed_at FROM progression_164)
WHERE id=(SELECT (value->>'order_id')::uuid FROM finalized_164) AND status='confirmed';
UPDATE public.queue_entries SET removed_at=(SELECT progressed_at FROM progression_164),removal_reason='processing_started'
WHERE order_id=(SELECT (value->>'order_id')::uuid FROM finalized_164) AND removed_at IS NULL;
INSERT INTO public.order_status_history(order_id,from_status,to_status,actor_type,changed_by,reason,changed_at)
VALUES((SELECT (value->>'order_id')::uuid FROM finalized_164),'confirmed','processing','admin',
 '00000000-0000-4000-8000-000000164010','Production started',(SELECT progressed_at FROM progression_164));
CREATE TEMP TABLE progressed_before_164 AS
SELECT pg_catalog.to_jsonb(p) AS payment_row,pg_catalog.to_jsonb(o) AS order_row,
 (SELECT pg_catalog.count(*) FROM public.orders x WHERE x.submission_id=o.submission_id) AS order_count,
 (SELECT pg_catalog.count(*) FROM public.queue_entries q WHERE q.order_id=o.id) AS queue_count,
 (SELECT pg_catalog.count(*) FROM public.queue_entries q WHERE q.order_id=o.id AND q.removed_at IS NULL) AS active_queue_count,
 (SELECT pg_catalog.count(*) FROM public.order_status_history h WHERE h.order_id=o.id) AS history_count,
 (SELECT pg_catalog.count(*) FROM public.order_status_history h WHERE h.order_id=o.id AND h.from_status='pending' AND h.to_status='confirmed' AND h.actor_type='payment_gateway') AS confirmation_history_count,
 COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(e) ORDER BY e.order_id::text) FROM public.order_estimates e WHERE e.order_id=o.id),'[]'::jsonb) AS estimate_rows
FROM public.payments p JOIN public.orders o ON o.id=p.order_id
WHERE p.id=(SELECT (value->>'payment_id')::uuid FROM online_164);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE progressed_replay_164 AS SELECT public.confirm_paymongo_payment((SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','pay_guest164',10000,(SELECT paid_at FROM provider_164),'evt_guest164',false) value;
SELECT throws_ok($$SELECT public.confirm_paymongo_payment((SELECT (value->>'payment_id')::uuid FROM online_164),'cs_guest164','pay_contradiction164',10000,(SELECT paid_at FROM provider_164),'evt_guest164',false)$$,'55000','SwiftPress finalized Guest payment is inconsistent','contradictory delayed provider replay fails closed');
RESET ROLE;
SELECT ok((SELECT (value->>'already_finalized')::boolean FROM progressed_replay_164),'identical delayed webhook returns the already-finalized canonical order');
SELECT ok((SELECT o.status='processing' AND pg_catalog.to_jsonb(o)=b.order_row
 FROM public.orders o CROSS JOIN progressed_before_164 b
 WHERE o.id=(SELECT (value->>'order_id')::uuid FROM finalized_164)),'delayed replay leaves the progressed order byte-identical and never moves it backward');
SELECT ok((SELECT pg_catalog.count(*)=b.queue_count AND pg_catalog.count(*) FILTER(WHERE q.removed_at IS NULL)=b.active_queue_count AND b.active_queue_count=0
 FROM public.queue_entries q CROSS JOIN progressed_before_164 b
 WHERE q.order_id=(SELECT (value->>'order_id')::uuid FROM finalized_164)
 GROUP BY b.queue_count,b.active_queue_count),'delayed replay creates no queue row and leaves no active queue entry');
SELECT ok((SELECT p.status='successful' AND pg_catalog.to_jsonb(p)=b.payment_row
 FROM public.payments p CROSS JOIN progressed_before_164 b
 WHERE p.id=(SELECT (value->>'payment_id')::uuid FROM online_164)),'delayed replay leaves successful payment and provider metadata byte-identical');
SELECT ok((SELECT pg_catalog.count(*)=b.history_count
 AND pg_catalog.count(*) FILTER(WHERE h.from_status='pending' AND h.to_status='confirmed' AND h.actor_type='payment_gateway')=b.confirmation_history_count
 AND b.confirmation_history_count=1
 FROM public.order_status_history h CROSS JOIN progressed_before_164 b
 WHERE h.order_id=(SELECT (value->>'order_id')::uuid FROM finalized_164)
 GROUP BY b.history_count,b.confirmation_history_count),'delayed replay creates no history and preserves one payment-gateway confirmation');
SELECT is((SELECT count(*) FROM public.orders WHERE submission_id='00000000-0000-4000-8000-000000164101'),(SELECT order_count FROM progressed_before_164),'delayed replay creates no duplicate canonical order');
SELECT is(COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(e) ORDER BY e.order_id::text) FROM public.order_estimates e WHERE e.order_id=(SELECT (value->>'order_id')::uuid FROM finalized_164)),'[]'::jsonb),(SELECT estimate_rows FROM progressed_before_164),'delayed replay performs no estimate recalculation');

-- Existing Branch Admin cash authority consumes the same canonical Pending shape.
SET LOCAL ROLE service_role;
CREATE TEMP TABLE branch_cash_164 AS SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164012',repeat('b',64),'00000000-0000-4000-8000-000000164102','cash') value;
GRANT SELECT ON branch_cash_164 TO authenticated;
SELECT throws_ok($$SELECT public.attach_guest_paymongo_checkout('00000000-0000-4000-8000-000000164012',repeat('b',64),(SELECT (value->>'payment_id')::uuid FROM branch_cash_164),'cs_cash164','https://checkout.paymongo.com/cs_cash164')$$,'P0002','SwiftPress Guest payment attempt is unavailable','Cash cannot receive a PayMongo checkout');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000164010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.confirm_branch_admin_walk_in_payment((SELECT (value->>'order_id')::uuid FROM branch_cash_164))->>'already_confirmed','false','unchanged Branch Admin boundary confirms canonical Guest Cash order');
RESET ROLE;
SELECT ok((SELECT p.status='successful' AND p.method='cash' AND o.status='confirmed' AND q.queue_lane='standard'
 FROM public.payments p JOIN public.orders o ON o.id=p.order_id JOIN public.queue_entries q ON q.order_id=o.id
 WHERE o.submission_id='00000000-0000-4000-8000-000000164102'),'Cash confirmation preserves method and creates the complete atomic handoff');

SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
CREATE TEMP TABLE branch_counter_164 AS SELECT public.select_guest_payment('00000000-0000-4000-8000-000000164014',repeat('d',64),'00000000-0000-4000-8000-000000164103','gcash_counter') value;
GRANT SELECT ON branch_counter_164 TO authenticated;
SELECT throws_ok($$SELECT public.attach_guest_paymongo_checkout('00000000-0000-4000-8000-000000164014',repeat('d',64),(SELECT (value->>'payment_id')::uuid FROM branch_counter_164),'cs_counter164','https://checkout.paymongo.com/cs_counter164')$$,'P0002','SwiftPress Guest payment attempt is unavailable','Counter GCash cannot receive a PayMongo checkout');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000164010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is(public.confirm_branch_admin_walk_in_payment((SELECT (value->>'order_id')::uuid FROM branch_counter_164))->>'already_confirmed','false','unchanged Branch Admin boundary confirms canonical Counter GCash order');
RESET ROLE;
SELECT ok((SELECT p.status='successful' AND p.method='gcash_counter' AND o.status='confirmed' AND q.queue_lane='standard'
 FROM public.payments p JOIN public.orders o ON o.id=p.order_id JOIN public.queue_entries q ON q.order_id=o.id
 WHERE o.submission_id='00000000-0000-4000-8000-000000164103'),'Counter GCash confirmation preserves method and creates the complete atomic handoff');
SELECT is((SELECT transaction_count FROM inventory_164),(SELECT count(*)::bigint FROM public.inventory_transactions),'payment confirmation does not consume inventory');
SELECT ok((SELECT status='payment_pending' AND configuration_locked_at IS NOT NULL FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000164101'),'Guest submission remains locked payment_pending after order confirmation');

SELECT * FROM finish();
ROLLBACK;
