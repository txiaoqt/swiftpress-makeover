BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- Synthetic rollback-only fixtures. Production deductions/formulas are not replaced.
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000248001','Bottle QA','Local',false);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000024801'||n)::uuid,'authenticated','authenticated','bottle-qa-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(0,2)n;
UPDATE public.profiles SET is_active=false WHERE role='super_admin' AND is_active;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000248010','Bottle QA Super','super_admin',NULL,true),
 ('00000000-0000-4000-8000-000000248011','Bottle QA Customer','customer',NULL,true),
 ('00000000-0000-4000-8000-000000248012','Bottle QA Staff','branch_admin','00000000-0000-4000-8000-000000248001',true);
CREATE TEMP TABLE input248 AS SELECT (SELECT id FROM inventory_items WHERE code='black_ink') ink,
 (SELECT id FROM inventory_items WHERE code='cyan_ink') cyan,
 (SELECT jsonb_object_agg(code,jsonb_build_object('container_type','bottle','capacity_ml',65,'minimum_threshold_ml',65))
 FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) code) configuration,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',0,'cyan_ink',0,'magenta_ink',0,'yellow_ink',0)) FROM branches) openings;
GRANT SELECT ON input248 TO authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000248010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000248010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.configure_super_admin_printer_ink_cutover('standard',configuration,openings,'00000000-0000-4000-8000-000000248100') FROM input248;
SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000248001',ink,'bottle',3,'00000000-0000-4000-8000-000000248101','Three synthetic bottles') FROM input248;
RESET ROLE;
-- Minimal order/release references for synthetic successful ledger movements. No stock trigger disabled.
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,paper_size,total_pages,subtotal_amount,total_amount,branch_locked_at)
VALUES('00000000-0000-4000-8000-000000248201','00000000-0000-4000-8000-000000248001','00000000-0000-4000-8000-000000248011','book_binding','registered','draft',1,'a4',1,1,1,now());
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
VALUES('00000000-0000-4000-8000-000000248202','BOTTLE248','00000000-0000-4000-8000-000000248201','00000000-0000-4000-8000-000000248001','00000000-0000-4000-8000-000000248011','book_binding','registered','ready_for_claiming','standard',1,'a4',1,1,'Book','{}',now(),now(),now());
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.payments DISABLE TRIGGER USER;
INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at)
VALUES('00000000-0000-4000-8000-000000248201','00000000-0000-4000-8000-000000248202','00000000-0000-4000-8000-000000248001','cash','successful',1,'248:payment',now());
ALTER TABLE public.payments ENABLE TRIGGER USER;
INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint)
VALUES('00000000-0000-4000-8000-000000248202','00000000-0000-4000-8000-000000248001','order_released','pin_entry','00000000-0000-4000-8000-000000248012','BOTTLE248','QA Customer','registered',repeat('a',64));
CREATE FUNCTION pg_temp.deduct248(amount numeric,request text,item uuid DEFAULT NULL) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE before_quantity numeric;
BEGIN
 item:=coalesce(item,(SELECT ink FROM input248));
 SELECT quantity_on_hand INTO before_quantity FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=item FOR UPDATE;
 IF EXISTS(SELECT 1 FROM inventory_transactions WHERE idempotency_key=request) THEN RETURN; END IF;
 UPDATE public.branch_inventory SET quantity_on_hand=before_quantity-amount WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=item;
 INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key)
 SELECT '00000000-0000-4000-8000-000000248001',item,'00000000-0000-4000-8000-000000248202',id,'automatic_deduction',before_quantity,-amount,before_quantity-amount,'00000000-0000-4000-8000-000000248012',request
 FROM release_records WHERE order_id='00000000-0000-4000-8000-000000248202';
END $f$;
CREATE FUNCTION pg_temp.bottles248() RETURNS bigint LANGUAGE sql AS $f$
 SELECT (swiftpress_ink_bottles.presentation('00000000-0000-4000-8000-000000248001',ink,
 (SELECT quantity_on_hand FROM branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=ink))->>'unopened')::bigint FROM input248
$f$;
SELECT is(pg_temp.bottles248(),3::bigint,'three unopened bottles after 195 mL acquisition');
SELECT pg_temp.deduct248(0.50,'248:half');
SELECT is(pg_temp.bottles248(),2::bigint,'active bottle is excluded from unopened count');
SELECT is((SELECT active_remaining FROM swiftpress_ink_bottles.batches WHERE transaction_id=(SELECT id FROM inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000248101')),64.50::numeric,'first original 65 mL bottle has 64.50 remaining');
SELECT pg_temp.deduct248(64.50,'248:finish');
SELECT is(pg_temp.bottles248(),2::bigint,'empty first bottle leaves two unopened');
SELECT pg_temp.deduct248(0.5,'248:next');
SELECT is(pg_temp.bottles248(),1::bigint,'next consumption opens the next bottle');
SELECT pg_temp.deduct248(64.6,'248:cross');
SELECT is(pg_temp.bottles248(),0::bigint,'boundary crossing opens the third bottle');
SELECT is((SELECT active_remaining FROM swiftpress_ink_bottles.batches WHERE transaction_id=(SELECT id FROM inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000248101')),64.9::numeric,'excess consumption carries exactly');
SELECT pg_temp.deduct248(30.25,'248:to3465');
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=(SELECT ink FROM input248)),34.65::numeric,'only existing ledger amounts change Base stock');
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000248001',ink,'bottle',2,'00000000-0000-4000-8000-000000248102','Two older bottles') FROM input248;
SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000248001',ink,65,'bottle',1,'milliliter','bottle',65) FROM input248;
RESET ROLE;
-- Only this synthetic item's otherwise ambiguous defaults/branches are explicitly reconciled.
UPDATE inventory_items SET default_threshold_intent=public.swiftpress_make_threshold_intent('package',1,'bottle',65,65,'synthetic verified default') WHERE id=(SELECT ink FROM input248);
UPDATE branch_inventory SET threshold_intent=public.swiftpress_make_threshold_intent('package',minimum_threshold/65,'bottle',65,minimum_threshold,'synthetic verified branch') WHERE inventory_item_id=(SELECT ink FROM input248);
SET LOCAL ROLE authenticated;
SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input248;
SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000248001',ink,'bottle',2,'00000000-0000-4000-8000-000000248103','Two newer bottles') FROM input248;
SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000248001',ink,'bottle',2,'00000000-0000-4000-8000-000000248103','Two newer bottles') FROM input248;
RESET ROLE;
SELECT is(pg_temp.bottles248(),4::bigint,'capacity change and retry leave four unopened bottles');
SELECT results_eq($$SELECT original_capacity,original_count FROM swiftpress_ink_bottles.batches WHERE item_id=(SELECT ink FROM input248) ORDER BY id$$,$$SELECT * FROM (VALUES(65::numeric,3::bigint),(65::numeric,2::bigint),(75::numeric,2::bigint)) expected$$,'immutable acquired capacities and counts');
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=(SELECT ink FROM input248)),314.65::numeric,'old contents plus exact future acquisitions');
SELECT is((SELECT minimum_threshold FROM branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=(SELECT ink FROM input248)),75::numeric,'one-package threshold follows current capacity');
SELECT pg_temp.deduct248(35,'248:mixed');
SELECT is(pg_temp.bottles248(),3::bigint,'active old bottle emptied before older unopened bottle');
SELECT is((SELECT active_remaining FROM swiftpress_ink_bottles.batches WHERE transaction_id=(SELECT id FROM inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000248102')),64.65::numeric,'older unopened batch supplies excess');
SELECT pg_temp.deduct248(129.65,'248:newbatch');
SELECT is(pg_temp.bottles248(),2::bigint,'both older bottles empty before newer batch opens');
SELECT pg_temp.deduct248(0.0001,'248:precision');
SELECT is(pg_temp.bottles248(),1::bigint,'new 75 mL batch opens next');
SELECT is((SELECT active_remaining FROM swiftpress_ink_bottles.batches WHERE transaction_id=(SELECT id FROM inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000248103')),74.9999::numeric,'four decimal contents remain exact');
SELECT pg_temp.deduct248(0.0001,'248:precision');
SELECT is((SELECT count(*) FROM inventory_transactions WHERE idempotency_key='248:precision'),1::bigint,'retry inserts no duplicate deduction');
SELECT is((SELECT active_remaining FROM swiftpress_ink_bottles.batches WHERE transaction_id=(SELECT id FROM inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000248103')),74.9999::numeric,'retry does not advance bottles twice');
SELECT is((SELECT sum(quantity_delta) FROM inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=(SELECT ink FROM input248)),149.9999::numeric,'ledger and Base remain equal without bookkeeping deductions');
-- Unsupported attribution must never manufacture a count.
SET LOCAL ROLE authenticated;
SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000248001',ink,'milliliter',1,'00000000-0000-4000-8000-000000248104','Synthetic loss','decrease') FROM input248;
RESET ROLE;
SELECT is(pg_temp.bottles248(),NULL::bigint,'unsupported manual movement marks count unresolved');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.reconcile_ink_bottles('00000000-0000-4000-8000-000000248001',ink,148.9999,0,'[]','synthetic evidence','00000000-0000-4000-8000-000000248105') FROM input248$$,'PT409',NULL::text,'stale reconciliation rejected');
RESET ROLE;
CREATE TEMP TABLE recon248 AS SELECT version FROM swiftpress_ink_bottles.scopes WHERE branch_id='00000000-0000-4000-8000-000000248001' AND item_id=(SELECT ink FROM input248);
GRANT SELECT ON recon248 TO authenticated;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.reconcile_ink_bottles('00000000-0000-4000-8000-000000248001',ink,148.9999,version,'[]','synthetic evidence','00000000-0000-4000-8000-000000248105') FROM input248,recon248$$,'22023',NULL::text,'mismatched physical total rejected');
SELECT public.reconcile_ink_bottles('00000000-0000-4000-8000-000000248001',ink,148.9999,version,'[{"capacity":75,"remaining":73.9999,"count":1,"unopened":false},{"capacity":75,"remaining":75,"count":1,"unopened":true}]','Synthetic measured contents; original capacities verified','00000000-0000-4000-8000-000000248105') FROM input248,recon248;
SELECT public.reconcile_ink_bottles('00000000-0000-4000-8000-000000248001',ink,148.9999,version,'[{"capacity":75,"remaining":73.9999,"count":1,"unopened":false},{"capacity":75,"remaining":75,"count":1,"unopened":true}]','Synthetic measured contents; original capacities verified','00000000-0000-4000-8000-000000248105') FROM input248,recon248;
RESET ROLE;
SELECT is(pg_temp.bottles248(),1::bigint,'protected verified reconciliation restores exact count once');
SELECT is((SELECT count(*) FROM swiftpress_ink_bottles.reconciliations),1::bigint,'reconciliation retry is idempotent');
SELECT throws_ok('UPDATE swiftpress_ink_bottles.batches SET original_capacity=80','55000',NULL::text,'original acquired capacity cannot be rewritten');
SELECT throws_ok('DELETE FROM swiftpress_ink_bottles.reconciliations','55000',NULL::text,'reconciliation evidence cannot be erased');
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=(SELECT ink FROM input248)),148.9999::numeric,'reconciliation leaves Base untouched');
-- Unknown positive legacy stock plus new acquisitions remains unresolved.
UPDATE branch_inventory SET quantity_on_hand=20 WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=(SELECT cyan FROM input248);
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000248001',cyan,'bottle',1,'00000000-0000-4000-8000-000000248106','New bottle over unknown legacy') FROM input248;
RESET ROLE;
SELECT is((swiftpress_ink_bottles.presentation('00000000-0000-4000-8000-000000248001',(SELECT cyan FROM input248),85)->>'status'),'unresolved','unknown legacy cannot be hidden by new bottles');
SELECT pg_temp.deduct248(0.5,'248:legacy',(SELECT cyan FROM input248));
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000248001' AND inventory_item_id=(SELECT cyan FROM input248)),84.5::numeric,'unresolved stock continues normal deductions');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000248011',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000248011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.reconcile_ink_bottles('00000000-0000-4000-8000-000000248001',ink,148.9999,0,'[]','bad caller','00000000-0000-4000-8000-000000248107') FROM input248$$,'42501',NULL::text,'customer cannot reconcile');
SELECT throws_ok('SELECT * FROM swiftpress_ink_bottles.batches','42501',NULL::text,'no direct authenticated batch access');
RESET ROLE;
SELECT ok(NOT has_schema_privilege('anon','swiftpress_ink_bottles','USAGE') AND NOT has_schema_privilege('service_role','swiftpress_ink_bottles','USAGE'),'private accounting is not exposed to API roles');
SELECT ok((SELECT bool_and(relrowsecurity) FROM pg_class WHERE relnamespace='swiftpress_ink_bottles'::regnamespace AND relkind='r'),'all private accounting tables have RLS');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000248010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000248010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT item#>>'{logical_bottles,unopened}' FROM jsonb_array_elements(public.get_super_admin_inventory('00000000-0000-4000-8000-000000248001')->'items') item WHERE item->>'code'='black_ink'),'1','Super Admin read supplies authoritative logical count');
SELECT is((SELECT item#>>'{threshold_intent,basis}' FROM jsonb_array_elements(public.get_super_admin_inventory('00000000-0000-4000-8000-000000248001')->'items') item WHERE item->>'code'='black_ink'),'package','read retains durable threshold intent');
RESET ROLE;
SAVEPOINT rollback248;
SELECT pg_temp.deduct248(1,'248:rollback');
ROLLBACK TO rollback248;
SELECT is((SELECT count(*) FROM inventory_transactions WHERE idempotency_key='248:rollback'),0::bigint,'failed transaction restores ledger');
SELECT is(pg_temp.bottles248(),1::bigint,'failed transaction restores logical bottles');
-- A measured opened bottle may have unknown original capacity; never invent it.
CREATE TEMP TABLE unknown248 AS SELECT version FROM swiftpress_ink_bottles.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000248001' AND item_id=(SELECT cyan FROM input248);
GRANT SELECT ON unknown248 TO authenticated;
SET LOCAL ROLE authenticated;
SELECT public.reconcile_ink_bottles('00000000-0000-4000-8000-000000248001',cyan,84.5,version,
 '[{"capacity":null,"remaining":84.5,"count":1,"unopened":false}]','Synthetic measured opened contents; original capacity unknown','00000000-0000-4000-8000-000000248108') FROM input248,unknown248;
RESET ROLE;
SELECT pg_temp.deduct248(0.5,'248:unknown-capacity',(SELECT cyan FROM input248));
SELECT is((swiftpress_ink_bottles.presentation('00000000-0000-4000-8000-000000248001',(SELECT cyan FROM input248),84)->>'status'),'verified','measured contents remain exact without invented original capacity');
SELECT ok(EXISTS(SELECT 1 FROM swiftpress_ink_bottles.batches WHERE reconciliation_id='00000000-0000-4000-8000-000000248108' AND original_capacity IS NULL AND active_remaining=84),'unknown original capacity stays NULL');
SELECT pg_temp.deduct248(84,'248:empty-pool',(SELECT cyan FROM input248));
SELECT is((swiftpress_ink_bottles.presentation('00000000-0000-4000-8000-000000248001',(SELECT cyan FROM input248),0)->>'unopened'),'0','empty pool starts a verified zero generation');
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000248001',cyan,'bottle',1,'00000000-0000-4000-8000-000000248109','Known bottle after empty pool') FROM input248;
RESET ROLE;
SELECT is((swiftpress_ink_bottles.presentation('00000000-0000-4000-8000-000000248001',(SELECT cyan FROM input248),65)->>'unopened'),'1','future known bottle is exact after pool empties');
SELECT * FROM finish();
ROLLBACK;
