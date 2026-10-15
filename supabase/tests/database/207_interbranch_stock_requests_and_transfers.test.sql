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
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000207001','MR04 Source','Source',true),
 ('00000000-0000-4000-8000-000000207002','MR04 Destination','Destination',true);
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

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,
 '00000000-0000-4000-8000-000000207101')$$,
 '22023',NULL::text,'source and receiving branch cannot be the same');
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,
 '00000000-0000-4000-8000-000000207102')->>'status'),'requested',
 'receiving Branch Admin creates a request');
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',10,
 '00000000-0000-4000-8000-000000207102')->>'status'),'requested',
 'same request identifier replays without a second request');
SELECT throws_ok($$SELECT public.dispatch_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207103')$$,
 '42501',NULL::text,'receiving Branch Admin cannot dispatch');
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207013',true);
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',8,
 '00000000-0000-4000-8000-000000207104',NULL)->>'approved_base')::numeric,8::numeric,
 'Super Admin partially approves without reserving stock');
SELECT throws_ok($$SELECT public.cancel_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207105',NULL)$$,
 '22023',NULL::text,'Super Admin cancellation requires reason');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000207001'
 AND inventory_item_id='00000000-0000-4000-8000-000000207021'),20::numeric,
 'approval did not reserve or deduct source stock');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.dispatch_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207106')->>'status'),
 'dispatched','source Branch Admin dispatches approved stock');
SELECT is((public.dispatch_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207106')->>'status'),
 'dispatched','same dispatch identifier is idempotent');
SELECT throws_ok($$SELECT public.cancel_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207107',NULL)$$,
 '42501',NULL::text,'source Branch Admin has no cancellation authority');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000207001'
 AND inventory_item_id='00000000-0000-4000-8000-000000207021'),12::numeric,'dispatch deducts exactly eight source sheets');
SELECT is((SELECT in_transit_base FROM public.interbranch_stock_requests WHERE id='00000000-0000-4000-8000-000000207102'),
 8::numeric,'dispatch establishes eight in-transit sheets');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000207106'),
 1::bigint,'dispatch creates exactly one linked ledger entry');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.cancel_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207108',NULL)$$,
 'PT409',NULL::text,'receiving Branch Admin cannot cancel dispatched stock');
SELECT is((public.receive_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207109')->>'status'),
 'settled','receiving Branch Admin confirms one full receipt');
SELECT is((public.receive_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207109')->>'status'),
 'settled','same receipt identifier is idempotent');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000207002'
 AND inventory_item_id='00000000-0000-4000-8000-000000207021'),8::numeric,'receipt credits exactly eight destination sheets');
SELECT is((SELECT dispatched_base-received_base-returned_base-written_off_base-in_transit_base
 FROM public.interbranch_stock_requests WHERE id='00000000-0000-4000-8000-000000207102'),
 0::numeric,'dispatched stock conservation holds after receipt');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207102'),2::bigint,'dispatch and receipt have two immutable linked ledger movements');
SELECT ok((SELECT NOT (rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls)
 FROM pg_roles WHERE rolname='swiftpress_transfer_owner'),'transfer owner has restricted NOLOGIN attributes');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',6,
 '00000000-0000-4000-8000-000000207201')->>'status'),'requested',
 'receiving branch creates an exception-path request');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207013',true);
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207201','approve',6,
 '00000000-0000-4000-8000-000000207202',NULL)->>'status'),'approved',
 'Super Admin approves exception-path quantity');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.dispatch_interbranch_stock(
 '00000000-0000-4000-8000-000000207201','00000000-0000-4000-8000-000000207203')->>'status'),
 'dispatched','exception-path dispatch deducts source stock');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207013',true);
SET LOCAL ROLE authenticated;
SELECT is((public.settle_interbranch_stock_exception(
 '00000000-0000-4000-8000-000000207201','receive',2,
 '00000000-0000-4000-8000-000000207204','Verified partial arrival','Receiving note 207')->>'in_transit_base')::numeric,
 4::numeric,'verified partial destination arrival credits two and leaves four in transit');
SELECT is((public.settle_interbranch_stock_exception(
 '00000000-0000-4000-8000-000000207201','return',2,
 '00000000-0000-4000-8000-000000207205','Verified physical return','Return receipt 207')->>'in_transit_base')::numeric,
 2::numeric,'verified physical return credits source and leaves two in transit');
SELECT is((public.settle_interbranch_stock_exception(
 '00000000-0000-4000-8000-000000207201','writeoff',2,
 '00000000-0000-4000-8000-000000207206','Damaged stock',NULL)->>'status'),'settled',
 'audited write-off settles the remaining in-transit quantity');
SELECT is((public.settle_interbranch_stock_exception(
 '00000000-0000-4000-8000-000000207201','writeoff',2,
 '00000000-0000-4000-8000-000000207206','Damaged stock',NULL)->>'status'),'settled',
 'same write-off identifier replays without duplicate settlement');
RESET ROLE;
SELECT is((SELECT dispatched_base-received_base-returned_base-written_off_base-in_transit_base
 FROM public.interbranch_stock_requests WHERE id='00000000-0000-4000-8000-000000207201'),
 0::numeric,'exception settlement conserves every dispatched base unit');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207201'),3::bigint,
 'exception transfer has dispatch, partial receipt, and physical-return ledger rows');
SELECT is((SELECT count(*) FROM public.interbranch_stock_events WHERE transfer_id=
 '00000000-0000-4000-8000-000000207201' AND event_type='written_off'),1::bigint,
 'write-off audit is not duplicated by retry');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SELECT is((SELECT sum(transfer_dispatch) FROM public.vw_inventory_movement
 WHERE branch_id='00000000-0000-4000-8000-000000207001' AND inventory_item_id='00000000-0000-4000-8000-000000207021'),
 14::numeric,'source report classifies dispatches separately from restock and adjustment');
SELECT is((SELECT sum(transfer_return) FROM public.vw_inventory_movement
 WHERE branch_id='00000000-0000-4000-8000-000000207001' AND inventory_item_id='00000000-0000-4000-8000-000000207021'),
 2::numeric,'source report classifies verified physical return separately');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SELECT is((SELECT sum(transfer_receipt) FROM public.vw_inventory_movement
 WHERE branch_id='00000000-0000-4000-8000-000000207002' AND inventory_item_id='00000000-0000-4000-8000-000000207021'),
 10::numeric,'destination report classifies ordinary and exception receipts');
SELECT is((SELECT sum(manual_restock+manual_adjustment+automatic_consumption) FROM public.vw_inventory_movement
 WHERE inventory_item_id='00000000-0000-4000-8000-000000207021'),
 0::numeric,'transfer movements do not appear as purchases, adjustments or consumption');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207013',true);

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',1,
 '00000000-0000-4000-8000-000000207301')->>'status'),'requested',
 'receiving branch creates cancellable request');
SELECT is((public.cancel_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','00000000-0000-4000-8000-000000207302',NULL)->>'status'),
 'cancelled','receiving branch may cancel before dispatch');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207301'),0::bigint,
 'cancellation creates no stock-movement ledger entry');
SELECT * FROM finish();
ROLLBACK;
