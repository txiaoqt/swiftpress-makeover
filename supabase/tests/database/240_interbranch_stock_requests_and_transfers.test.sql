BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.interbranch_stock_requests'::regclass)
  AND (SELECT relrowsecurity FROM pg_class WHERE oid='public.interbranch_stock_events'::regclass),
  'transfer and audit tables enforce RLS');
SELECT ok((SELECT prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND proowner='swiftpress_transfer_owner'::regrole FROM pg_proc
  WHERE oid='public.dispatch_interbranch_stock(uuid,uuid)'::regprocedure),
  'dispatch uses the dedicated fixed-path definer');
SELECT ok(NOT has_table_privilege('authenticated','public.interbranch_stock_requests','UPDATE')
  AND NOT has_table_privilege('authenticated','public.interbranch_stock_events','INSERT')
  AND NOT has_table_privilege('authenticated','public.branch_inventory','UPDATE'),
  'browser role cannot mutate transfer or stock tables directly');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.interbranch_stock_events'::regclass
  AND tgname='prevent_append_only_mutation' AND tgenabled<>'D'),'transfer event history is append only');
SELECT is((SELECT count(*)::int FROM pg_enum WHERE enumtypid='public.inventory_transaction_type'::regtype
  AND enumlabel IN ('transfer_dispatch','transfer_receipt','transfer_return')),3,
  'three dedicated transfer movement types exist');

-- Isolated fixture and all calls roll back with this file.
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin'::public.user_role AND is_active;
-- This regression tests stock/queue behavior, not initial staff onboarding.
-- The later protected onboarding guard intentionally forces newly inserted
-- real branches inactive. Bootstrap only the synthetic fixture rows with the
-- trigger disabled within this ROLLBACK-only transaction, then immediately
-- restore it BEFORE any application RPC is exercised.
ALTER TABLE public.branches DISABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000207001','MR04 Source','Source',true),
 ('00000000-0000-4000-8000-000000207002','MR04 Destination','Destination',true);
ALTER TABLE public.branches ENABLE TRIGGER six_initial_branch_onboarding;
SELECT ok((SELECT tgenabled='O' FROM pg_trigger
  WHERE tgrelid='public.branches'::regclass AND tgname='six_initial_branch_onboarding'),
  'protected branch onboarding trigger restored before behavior checks');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000207011','authenticated','authenticated','mr04-source@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000207012','authenticated','authenticated','mr04-dest@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000207013','authenticated','authenticated','mr04-super@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000207011','MR04 Source Admin','branch_admin','00000000-0000-4000-8000-000000207001',true),
 ('00000000-0000-4000-8000-000000207012','MR04 Receiving Admin','branch_admin','00000000-0000-4000-8000-000000207002',true),
 ('00000000-0000-4000-8000-000000207013','MR04 Super Admin','super_admin',NULL,true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;
INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,
 default_minimum_threshold,is_active,is_provisional)
VALUES('00000000-0000-4000-8000-000000207021','mr04_transfer_207','MR04 Transfer Item','paper','sheet',NULL,1,1,true,false);
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',0,1),
 ('00000000-0000-4000-8000-000000207002','00000000-0000-4000-8000-000000207021',0,1)
ON CONFLICT(branch_id,inventory_item_id) DO NOTHING;
UPDATE public.branch_inventory SET quantity_on_hand=20
WHERE branch_id='00000000-0000-4000-8000-000000207001'
 AND inventory_item_id='00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,
 quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',20,0,20,NULL,'mr04-207-opening','Isolated MR04 fixture opening',
 '{"source":"mr04_test_207"}'::jsonb);

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,
 '00000000-0000-4000-8000-000000207101', 'QA request reason 207101')$$,
 '22023',NULL::text,'source and receiving branch cannot be the same');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',1,gen_random_uuid())$$,'42501',NULL::text,'obsolete request cannot bypass mandatory remarks');
SELECT throws_ok(format('SELECT public.request_interbranch_stock(%L,%L,%L,1,gen_random_uuid(),%L)',
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',reason),'22023',NULL::text,'invalid reason denied: '||label)
 FROM (VALUES('missing',NULL::text),('blank',''),('spaces','   '),('tabs/newlines',E'\t\n'),('overlength',repeat('x',201))) v(label,reason);

SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,
 '00000000-0000-4000-8000-000000207102', E' \tQA request reason 207102\n ')->>'status'),'requested',
 'receiving Branch Admin creates a request');
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,
 '00000000-0000-4000-8000-000000207102', 'QA request reason 207102')->>'status'),'requested',
 'same request identifier replays without a second request');
SELECT throws_ok($$SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,'00000000-0000-4000-8000-000000207102','Different reason')$$,'23505',NULL::text,'same request ID with different reason fails');
SELECT throws_ok($$SELECT public.request_interbranch_stock('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',11,'00000000-0000-4000-8000-000000207102','QA request reason 207102')$$,'23505',NULL::text,'same request ID with different quantity fails');
RESET ROLE;
SELECT is((SELECT reason FROM public.interbranch_stock_events WHERE operation_id='00000000-0000-4000-8000-000000207102'),'QA request reason 207102','immutable request event stores normalized remarks');
SELECT is((SELECT count(*) FROM public.interbranch_stock_events WHERE operation_id='00000000-0000-4000-8000-000000207102'),1::bigint,'request retry appends no duplicate event');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000207001' AND inventory_item_id='00000000-0000-4000-8000-000000207021'),20::numeric,'request and retries do not move stock');
SET LOCAL ROLE authenticated;

RESET ROLE;
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207102' AND event_type='interbranch_transfer_requested'),2::bigint,
 'request creation notifies the eligible fulfilling Branch Admin and Super Admin once each');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207102' AND recipient_profile_id=
 '00000000-0000-4000-8000-000000207012'),
 'request creation does not notify the requesting Branch Admin');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207102' AND branch_id<>
 '00000000-0000-4000-8000-000000207001'),
 'every request-created notification is attributed to the fulfilling branch');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',8,
 '00000000-0000-4000-8000-000000207103',NULL)$$,
 '42501',NULL::text,'requesting Branch Admin cannot decide');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207013","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207013',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',8,
 '00000000-0000-4000-8000-000000207104',NULL)$$,
 '42501',NULL::text,'Super Admin has decision visibility only');
SELECT throws_ok($$SELECT public.cancel_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207105',NULL)$$,
 '42501',NULL::text,'Super Admin cannot cancel');
SELECT is(jsonb_array_length(public.get_interbranch_stock_requests()),1,
 'Super Admin retains read visibility');
RESET ROLE;

UPDATE public.branch_inventory SET quantity_on_hand=15 WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,
 quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',-5,20,15,NULL,'mr04-207-stock-fifteen','Isolated sufficient-stock fixture',
 '{"source":"mr04_test_231"}'::jsonb);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',6,
 '00000000-0000-4000-8000-000000207109',NULL)$$,
 '22023',NULL::text,'partial approval is rejected even when stock is sufficient');
RESET ROLE; -- privileged fixture inspection; no browser ledger grant
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207102'),0::bigint,
 'partial approval creates no movement');
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',10,
 '00000000-0000-4000-8000-000000207106',NULL)->>'status'),'settled',
 'fulfilling Branch Admin atomically approves the full request');
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',10,
 '00000000-0000-4000-8000-000000207106',NULL)->>'status'),'settled',
 'same operation identifier replays without another settlement');
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',10,
 '00000000-0000-4000-8000-000000207107',NULL)$$,
 'PT409',NULL::text,'new operation cannot settle stale request');
SELECT throws_ok($$SELECT public.dispatch_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207108')$$,
 '42501',NULL::text,'obsolete dispatch RPC has no browser execution grant');
RESET ROLE;

SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),5::numeric,'source balance debited once');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207002' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),10::numeric,'destination balance credited once');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207102'),2::bigint,'exactly two linked ledger movements');
SELECT is((SELECT sum(quantity_delta) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207102'),0::numeric,'ledger movements conserve stock');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions WHERE idempotency_key=
 '00000000-0000-4000-8000-000000207106:source' AND quantity_before=15
 AND quantity_delta=-10 AND quantity_after=5)
 AND EXISTS(SELECT 1 FROM public.inventory_transactions WHERE idempotency_key=
 '00000000-0000-4000-8000-000000207106:destination' AND quantity_before=0
 AND quantity_delta=10 AND quantity_after=10),'both ledger chains record exact before and after balances');
SELECT is((SELECT count(*) FROM public.interbranch_stock_events WHERE transfer_id=
 '00000000-0000-4000-8000-000000207102' AND event_type='approved'),1::bigint,
 'one immutable approved decision event');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207106' AND event_type='interbranch_transfer_decided'),
 2::bigint,'requesting Branch Admin and Super Admin notified once each');
SELECT is((SELECT recipient_profile_id FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207106' AND recipient_profile_id='00000000-0000-4000-8000-000000207012'),
 '00000000-0000-4000-8000-000000207012'::uuid,
 'the requesting branch active Branch Admin receives approval notification');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207106'
 AND recipient_profile_id='00000000-0000-4000-8000-000000207011'),
 'deciding actor excluded from fulfilling recipients');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications n JOIN public.profiles p
 ON p.id=n.recipient_profile_id WHERE n.event_id='00000000-0000-4000-8000-000000207106'
 AND (n.branch_id IS DISTINCT FROM CASE WHEN p.role='super_admin' THEN '00000000-0000-4000-8000-000000207002'::uuid ELSE p.branch_id END OR n.data->>'request_id'<>
 '00000000-0000-4000-8000-000000207102' OR n.data->>'decision'<>'approved'
 OR n.data->>'deciding_actor_id'<>'00000000-0000-4000-8000-000000207011'
 OR (n.data->>'quantity_base')::numeric<>10)),
 'notification payload and branch attribution follow the protected decision');

UPDATE public.branch_inventory SET quantity_on_hand=20 WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,
 quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',15,5,20,NULL,'mr04-207-stock-exact','Isolated exact-stock fixture',
 '{"source":"mr04_test_231"}'::jsonb);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,
 '00000000-0000-4000-8000-000000207111', 'QA request reason 207111')->>'status'),'requested',
 'requesting branch creates exact-stock request');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207111','approve',10,
 '00000000-0000-4000-8000-000000207112',NULL)->>'status'),'settled',
 'approval transfers the full requested quantity while preserving safe source stock');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),10::numeric,'approval retains source minimum plus safety allowance');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207111'),2::bigint,'exact-stock approval records two ledger movements');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',6,
 '00000000-0000-4000-8000-000000207201', 'QA request reason 207201')->>'status'),'requested',
 'requesting branch creates rejection-path request');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207201','reject',NULL,
 '00000000-0000-4000-8000-000000207106',NULL)$$,
 '23505',NULL::text,'decision operation ID cannot be reused for another request');
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207201','reject',NULL,
 '00000000-0000-4000-8000-000000207202','Cannot fulfill')->>'status'),'rejected',
 'fulfilling Branch Admin rejects without stock movement');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207201'),0::bigint,'rejection has no ledger movement');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207202'),2::bigint,
 'rejection persists requester and Super Admin recipients atomically');
SELECT is((SELECT recipient_profile_id FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207202' AND recipient_profile_id='00000000-0000-4000-8000-000000207012'),
 '00000000-0000-4000-8000-000000207012'::uuid,
 'the requesting branch active Branch Admin receives rejection notification');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',8,
 '00000000-0000-4000-8000-000000207301', 'QA request reason 207301')->>'status'),'requested',
 'requesting branch creates insufficient-stock request');
RESET ROLE;
UPDATE public.branch_inventory SET quantity_on_hand=6 WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,
 quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',-4,10,6,NULL,'mr04-207-stock-six','Isolated insufficient-stock fixture',
 '{"source":"mr04_test_231"}'::jsonb);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','approve',6,
 '00000000-0000-4000-8000-000000207305',NULL)$$,
 '22023',NULL::text,'partial approval is rejected when only partial stock is available');
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','approve',8,
 '00000000-0000-4000-8000-000000207302',NULL)->>'status'),
 'rejected','insufficient stock commits an automatic rejection');
RESET ROLE;

SELECT is((SELECT status FROM public.interbranch_stock_requests WHERE id=
 '00000000-0000-4000-8000-000000207301'),'rejected','insufficient stock leaves a terminal rejection');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),6::numeric,'automatic rejection preserves source stock');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207002' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),20::numeric,'automatic rejection preserves destination stock after both full approvals');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207301'),0::bigint,'automatic rejection creates no transfer ledger movement');
SELECT is((SELECT count(*) FROM public.interbranch_stock_events WHERE transfer_id=
 '00000000-0000-4000-8000-000000207301' AND event_type='rejected' AND quantity_base=0),1::bigint,
 'automatic rejection records one zero-quantity rejected event');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207302'),2::bigint,
 'automatic rejection notifies requester and Super Admin once each');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','approve',8,
 '00000000-0000-4000-8000-000000207302',NULL)->>'rejection_code'),'INSUFFICIENT_STOCK',
 'automatic rejection replays the same result');
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','approve',9,
 '00000000-0000-4000-8000-000000207302',NULL)$$,
 '23505',NULL::text,'operation identifier rejects a changed approval quantity');
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','reject',NULL,
 '00000000-0000-4000-8000-000000207302',NULL)$$,
 '23505',NULL::text,'operation identifier rejects a changed requested action');
RESET ROLE;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',4,
 '00000000-0000-4000-8000-000000207311', 'QA request reason 207311')->>'status'),'requested',
 'requesting branch creates zero-stock request');
RESET ROLE;
UPDATE public.branch_inventory SET quantity_on_hand=0 WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,
 quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',-6,6,0,NULL,'mr04-207-stock-zero','Isolated zero-stock fixture',
 '{"source":"mr04_test_231"}'::jsonb);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207311','approve',4,
 '00000000-0000-4000-8000-000000207312',NULL)->>'status'),'rejected',
 'zero available stock commits an automatic rejection');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207311'),0::bigint,'zero-stock rejection creates no transfer ledger movement');

-- Restore source stock before the notification rollback cases. Requests
-- from an empty source are no longer permitted.
UPDATE public.branch_inventory SET quantity_on_hand=10 WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
 quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',10,0,10,NULL,'mr04-207-stock-restore',
 'Isolated stock replenishment fixture','{"source":"mr04_test_231"}'::jsonb);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',1,
 '00000000-0000-4000-8000-000000207306', 'QA request reason 207306')->>'status'),'requested',
 'requesting branch creates notification-rollback rejection case');
RESET ROLE;

CREATE FUNCTION public.mr04_test_reject_notification() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.event_type='interbranch_transfer_decided' THEN
  RAISE EXCEPTION 'Injected notification failure';
 END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER mr04_test_reject_notification BEFORE INSERT ON public.staff_notifications
FOR EACH ROW EXECUTE FUNCTION public.mr04_test_reject_notification();
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207306','reject',NULL,
 '00000000-0000-4000-8000-000000207303',NULL)$$,
 'P0001',NULL::text,'required notification failure rolls back rejection');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',1,
 '00000000-0000-4000-8000-000000207401', 'QA request reason 207401')->>'status'),'requested',
 'requesting branch creates notification-rollback approval case');
RESET ROLE;
UPDATE public.branch_inventory SET quantity_on_hand=1 WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,
 quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',-9,10,1,NULL,'mr04-207-stock-one','Isolated notification rollback fixture',
 '{"source":"mr04_test_231"}'::jsonb);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207401','approve',1,
 '00000000-0000-4000-8000-000000207402',NULL)$$,
 'P0001',NULL::text,'required notification failure rolls back both stock movements');
RESET ROLE;
DROP TRIGGER mr04_test_reject_notification ON public.staff_notifications;
DROP FUNCTION public.mr04_test_reject_notification();
SELECT is((SELECT status FROM public.interbranch_stock_requests WHERE id=
 '00000000-0000-4000-8000-000000207306'),'requested',
 'notification failure leaves decision pending');
SELECT is((SELECT count(*) FROM public.interbranch_stock_events WHERE operation_id=
 '00000000-0000-4000-8000-000000207303'),0::bigint,
 'notification failure rolls back decision history');
SELECT is((SELECT status FROM public.interbranch_stock_requests WHERE id=
 '00000000-0000-4000-8000-000000207401'),'requested',
 'notification failure leaves approval request pending');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207401'),0::bigint,
 'notification failure rolls back both ledger movements');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),1::numeric,
 'notification failure preserves source balance');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207002' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),20::numeric,
 'notification failure preserves destination balance');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.cancel_interbranch_stock(
 '00000000-0000-4000-8000-000000207306','00000000-0000-4000-8000-000000207304',NULL)->>'status'),
 'cancelled','requesting Branch Admin may cancel a pending request');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SELECT is((SELECT sum(transfer_dispatch) FROM public.vw_inventory_movement WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),20::numeric,
 'source movement report classifies the atomic debit');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SELECT is((SELECT sum(transfer_receipt) FROM public.vw_inventory_movement WHERE branch_id=
 '00000000-0000-4000-8000-000000207002' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),20::numeric,
 'destination movement report classifies the atomic credit');
SELECT ok(NOT has_function_privilege('authenticated',
 'public.receive_interbranch_stock(uuid,uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated',
 'public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)','EXECUTE'),
 'obsolete receipt and exception RPCs have no browser execution grant');
RESET ROLE;
SELECT is((SELECT branch_id FROM public.staff_notifications WHERE event_id='00000000-0000-4000-8000-000000207106' AND recipient_profile_id='00000000-0000-4000-8000-000000207013'),'00000000-0000-4000-8000-000000207002'::uuid,'Super Admin decision associates requesting branch');
SELECT ok((SELECT data ?& ARRAY['request_id','decision','requesting_branch_id','fulfilling_branch_id','inventory_item_id','quantity_base','selected_quantity','decision_selected_quantity','selected_unit','deciding_actor_id','requesting_branch_name','fulfilling_branch_name','item_display_name','status','reason','rejection_code','rejection_reason'] FROM public.staff_notifications WHERE event_id='00000000-0000-4000-8000-000000207106' AND recipient_profile_id='00000000-0000-4000-8000-000000207013'),'all rich decision payload fields retained');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_id='00000000-0000-4000-8000-000000207106'),2::bigint,'retries preserve one notification per eligible recipient');

-- The rollback tests intentionally reduced source stock to its 1-sheet
-- minimum. Restore safe requestable stock before testing reason lengths, so
-- lives_ok verifies the reason boundary instead of failing for low stock.
-- This remains inside the enclosing ROLLBACK-only test transaction.
UPDATE public.branch_inventory SET quantity_on_hand=3 WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
 quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021',
 'system_adjustment',2,1,3,NULL,'mr04-207-reason-boundary-stock',
 'Isolated request reason-length fixture','{"source":"mr04_test_240"}'::jsonb);

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000207012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.request_interbranch_stock(%L,%L,%L,1,gen_random_uuid(),%L)',
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',repeat('x',n)),'valid reason length '||n) FROM (VALUES(1),(200)) v(n);
SELECT is((SELECT event->>'reason' FROM jsonb_array_elements(public.get_interbranch_stock_requests()) r CROSS JOIN LATERAL jsonb_array_elements(r->'events') event WHERE r->>'id'='00000000-0000-4000-8000-000000207102' AND event->>'event_type'='requested'),'QA request reason 207102','authorized history preserves submitted reason');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
