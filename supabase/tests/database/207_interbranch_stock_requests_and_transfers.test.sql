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
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',8,
 '00000000-0000-4000-8000-000000207103',NULL)$$,
 '42501',NULL::text,'requesting Branch Admin cannot decide');
RESET ROLE;

ALTER TABLE public.profiles DISABLE TRIGGER USER;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000207014','authenticated','authenticated','mr04-source-second@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000207015','authenticated','authenticated','mr04-dest-second@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000207014','MR04 Source Second','branch_admin','00000000-0000-4000-8000-000000207001',true),
 ('00000000-0000-4000-8000-000000207015','MR04 Destination Second','branch_admin','00000000-0000-4000-8000-000000207002',true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;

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

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',8,
 '00000000-0000-4000-8000-000000207106',NULL)->>'status'),'settled',
 'fulfilling Branch Admin atomically approves and settles');
SELECT is((public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',8,
 '00000000-0000-4000-8000-000000207106',NULL)->>'status'),'settled',
 'same operation identifier replays without another settlement');
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','approve',8,
 '00000000-0000-4000-8000-000000207107',NULL)$$,
 'PT409',NULL::text,'new operation cannot settle stale request');
SELECT throws_ok($$SELECT public.dispatch_interbranch_stock(
 '00000000-0000-4000-8000-000000207102','00000000-0000-4000-8000-000000207108')$$,
 '42501',NULL::text,'obsolete dispatch RPC has no browser execution grant');
RESET ROLE;

SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),12::numeric,'source balance debited once');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207002' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),8::numeric,'destination balance credited once');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207102'),2::bigint,'exactly two linked ledger movements');
SELECT is((SELECT sum(quantity_delta) FROM public.inventory_transactions WHERE metadata->>'transfer_id'=
 '00000000-0000-4000-8000-000000207102'),0::numeric,'ledger movements conserve stock');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions WHERE idempotency_key=
 '00000000-0000-4000-8000-000000207106:source' AND quantity_before=20
 AND quantity_delta=-8 AND quantity_after=12)
 AND EXISTS(SELECT 1 FROM public.inventory_transactions WHERE idempotency_key=
 '00000000-0000-4000-8000-000000207106:destination' AND quantity_before=0
 AND quantity_delta=8 AND quantity_after=8),'both ledger chains record exact before and after balances');
SELECT is((SELECT count(*) FROM public.interbranch_stock_events WHERE transfer_id=
 '00000000-0000-4000-8000-000000207102' AND event_type='approved'),1::bigint,
 'one immutable approved decision event');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207106' AND event_type='interbranch_transfer_decided'),
 3::bigint,'requesting admins and non-actor fulfilling admins notified once');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207106'
 AND recipient_profile_id='00000000-0000-4000-8000-000000207011'),
 'deciding actor excluded from fulfilling recipients');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.staff_notifications n JOIN public.profiles p
 ON p.id=n.recipient_profile_id WHERE n.event_id='00000000-0000-4000-8000-000000207106'
 AND (n.branch_id<>p.branch_id OR n.data->>'request_id'<>
 '00000000-0000-4000-8000-000000207102' OR n.data->>'decision'<>'approved'
 OR n.data->>'deciding_actor_id'<>'00000000-0000-4000-8000-000000207011'
 OR (n.data->>'quantity_base')::numeric<>8)),
 'notification payload and branch attribution follow the protected decision');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',6,
 '00000000-0000-4000-8000-000000207201')->>'status'),'requested',
 'requesting branch creates rejection-path request');
RESET ROLE;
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
 '00000000-0000-4000-8000-000000207202'),3::bigint,
 'rejection persists the same recipient set atomically');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',99,
 '00000000-0000-4000-8000-000000207301')->>'status'),'requested',
 'requesting branch creates insufficient-stock request');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','approve',99,
 '00000000-0000-4000-8000-000000207302',NULL)$$,
 '22003',NULL::text,'insufficient stock rolls back approval');
RESET ROLE;
SELECT is((SELECT status FROM public.interbranch_stock_requests WHERE id=
 '00000000-0000-4000-8000-000000207301'),'requested','failed approval leaves request pending');
SELECT is((SELECT count(*) FROM public.staff_notifications WHERE event_id=
 '00000000-0000-4000-8000-000000207302'),0::bigint,
 'failed approval creates no transfer notification');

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
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207011',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.decide_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','reject',NULL,
 '00000000-0000-4000-8000-000000207303',NULL)$$,
 'P0001',NULL::text,'required notification failure rolls back rejection');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000207001','00000000-0000-4000-8000-000000207021','sheet',1,
 '00000000-0000-4000-8000-000000207401')->>'status'),'requested',
 'requesting branch creates notification-rollback approval case');
RESET ROLE;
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
 '00000000-0000-4000-8000-000000207301'),'requested',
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
 '00000000-0000-4000-8000-000000207021'),12::numeric,
 'notification failure preserves source balance');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id=
 '00000000-0000-4000-8000-000000207002' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),8::numeric,
 'notification failure preserves destination balance');

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000207012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.cancel_interbranch_stock(
 '00000000-0000-4000-8000-000000207301','00000000-0000-4000-8000-000000207304',NULL)->>'status'),
 'cancelled','requesting Branch Admin may cancel a pending request');
RESET ROLE;
SELECT is((SELECT sum(transfer_dispatch) FROM public.vw_inventory_movement WHERE branch_id=
 '00000000-0000-4000-8000-000000207001' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),8::numeric,
 'source movement report classifies the atomic debit');
SELECT is((SELECT sum(transfer_receipt) FROM public.vw_inventory_movement WHERE branch_id=
 '00000000-0000-4000-8000-000000207002' AND inventory_item_id=
 '00000000-0000-4000-8000-000000207021'),8::numeric,
 'destination movement report classifies the atomic credit');
SELECT ok(NOT has_function_privilege('authenticated',
 'public.receive_interbranch_stock(uuid,uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated',
 'public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)','EXECUTE'),
 'obsolete receipt and exception RPCs have no browser execution grant');
SELECT * FROM finish();
ROLLBACK;
