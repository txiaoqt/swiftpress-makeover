BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(101);
GRANT USAGE ON SCHEMA extensions TO swiftpress_physical_stock_correction_owner,swiftpress_inventory_finishing_owner;

SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN CASE WHEN to_regclass('public.staff_notifications') IS NULL THEN 40 ELSE 41 END
 ELSE -1 END)::bigint,'physical units coexist with MR04 transfer tables');
SELECT ok(EXISTS(SELECT 1 FROM pg_enum WHERE enumtypid='public.inventory_unit'::regtype AND enumlabel='meter'),'meter enum exists');
SELECT ok((SELECT base_unit='sheet' AND reporting_unit='ream' AND units_per_reporting_unit=100 FROM public.inventory_items WHERE code='lamination_unit'),'Lamination initial sheet/ream conversion');
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short') AND is_active AND base_unit='piece' AND reporting_unit='piece' AND units_per_reporting_unit=1),6::bigint,'six finishing identities use piece/piece/1');
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('tarpaulin_vinyl_10oz','tarpaulin_vinyl_13oz','tarpaulin_vinyl_15oz') AND base_unit='square_foot' AND reporting_unit IS NULL),3::bigint,'vinyl remains area stock with no Roll');
SELECT ok((SELECT base_unit='piece' AND reporting_unit='pack' AND units_per_reporting_unit=100 FROM public.inventory_items WHERE code='tarpaulin_eyelets'),'Eyelets initial package conversion');
SELECT ok((SELECT base_unit='linear_foot' AND NOT is_active FROM public.inventory_items WHERE code='tarpaulin_hem_tape'),'legacy Hem Tape retains foot identity');
SELECT ok((SELECT base_unit='meter' AND reporting_unit IS NULL AND is_active FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter'),'new Hem Tape has meters and no fabricated roll');
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND base_unit='milliliter' AND NOT is_active AND reporting_unit IS NULL),4::bigint,'Tarpaulin pool starts inert and uncalibrated');
SELECT ok((SELECT is_active FROM public.inventory_items WHERE code='tarpaulin_ink_allowance'),'aggregate ink remains authoritative before cutover');

INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000196001','Physical QA 196','QA',true),('00000000-0000-4000-8000-000000196002','Other QA 196','QA',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000019601'||n)::uuid,'authenticated','authenticated','physical196-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(1,3) n;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000196011','Customer 196','customer',NULL,true),
 ('00000000-0000-4000-8000-000000196012','Staff 196','branch_admin','00000000-0000-4000-8000-000000196001',true),
 ('00000000-0000-4000-8000-000000196013','Super 196','super_admin',NULL,true);
UPDATE public.branch_inventory SET quantity_on_hand=24995.95 WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper');
UPDATE public.branch_inventory SET quantity_on_hand=99.4 WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id IN(SELECT id FROM public.inventory_items WHERE code IN ('a4_matte_photo_paper','a4_glossy_photo_paper'));
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper')),0::bigint,'document correction starts with explicitly zero history');
UPDATE public.branch_inventory SET quantity_on_hand=10.5 WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='short_bond_paper');
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata,created_at)
SELECT '00000000-0000-4000-8000-000000196001',id,'system_adjustment',0,10.5,10.5,NULL,'196-existing-future-paper','Synthetic valid history','{"test":196}',clock_timestamp()+interval '1 day' FROM public.inventory_items WHERE code='short_bond_paper';
GRANT swiftpress_physical_stock_correction_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_physical_stock_correction_owner;
SELECT lives_ok('SELECT public.swiftpress_normalize_document_paper_stock()','document cleanup establishes traceable seed baseline');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper')),24995::numeric,'document paper floors');
SELECT results_eq($$SELECT metadata->>'operation',quantity_before,quantity_after FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper') ORDER BY created_at,id$$,
 $$VALUES ('existing_stock_baseline',0::numeric,24995.95::numeric),('document_paper_floor',24995.95::numeric,24995::numeric)$$,'zero-history document baseline sorts first and joins exactly to floor correction');
SELECT ok((SELECT min(created_at) FILTER (WHERE metadata->>'operation'='existing_stock_baseline') < min(created_at) FILTER (WHERE metadata->>'operation'='document_paper_floor') FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper')),'document correction timestamp is strictly after synthetic baseline');
SELECT ok((SELECT max(created_at) FILTER (WHERE metadata->>'operation'='document_paper_floor') > max(created_at) FILTER (WHERE idempotency_key='196-existing-future-paper') FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='short_bond_paper')),'document correction sorts after even future-dated valid history');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT results_eq($$SELECT x->>'item_code',(x->>'first_quantity_before')::numeric,(x->>'chain_break_count')::integer,(x->>'latest_quantity_after')::numeric,(x->>'quantity_on_hand')::numeric,x->>'status',x->'issues' FROM jsonb_array_elements(public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000196001')->'items') x WHERE x->>'item_code' IN ('a4_bond_paper','short_bond_paper') ORDER BY x->>'item_code'$$,
 $$VALUES ('a4_bond_paper',0::numeric,0,24995::numeric,24995::numeric,'consistent','[]'::jsonb),('short_bond_paper',0::numeric,0,10::numeric,10::numeric,'consistent','[]'::jsonb)$$,'protected strict document reconciliation has no nonzero start, chain break or current balance mismatch');
RESET ROLE;

SELECT is((SELECT count(*) FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id WHERE b.branch_id='00000000-0000-4000-8000-000000196001' AND i.code IN ('a4_matte_photo_paper','a4_glossy_photo_paper') AND quantity_on_hand=99.4),2::bigint,'both Photo balances remain fractional');
SELECT is((SELECT sum(quantity_delta) FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_bond_paper')),24995::numeric,'document baseline and flooring reconcile');
SET LOCAL ROLE swiftpress_physical_stock_correction_owner;
SELECT lives_ok('SELECT public.swiftpress_normalize_document_paper_stock()','repeat cleanup leaves normalized quantities alone');
RESET ROLE;
REVOKE swiftpress_physical_stock_correction_owner FROM postgres;
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions WHERE metadata->>'source'='physical_units_correction' AND (performed_by IS NOT NULL OR order_id IS NOT NULL OR release_record_id IS NOT NULL OR reason IS NULL OR metadata='{}')),'correction movements satisfy System actor/provenance contract');

CREATE TEMP TABLE cal196 AS SELECT jsonb_build_object(
 'black_ink',jsonb_build_object('container_type','cartridge','capacity_ml',120,'minimum_threshold_ml',5),
 'cyan_ink',jsonb_build_object('container_type','pack','capacity_ml',150,'minimum_threshold_ml',6),
 'magenta_ink',jsonb_build_object('container_type','bottle','capacity_ml',200,'minimum_threshold_ml',7),
 'yellow_ink',jsonb_build_object('container_type','pack','capacity_ml',250,'minimum_threshold_ml',8),
 'black_ml_per_coverage_equivalent',0.25,'equal_cmy_ml_per_channel_coverage_equivalent',0.5,'book_binding_medium_ml_per_page',0.6,
 'photo_ml_per_piece',(SELECT jsonb_object_agg(size_code,jsonb_build_object('black_ink',CASE WHEN size_code='2x2' THEN 0.2 ELSE 0.1 END,
 'cyan_ink',CASE WHEN size_code='2x2' THEN 0.4 ELSE 0.2 END,'magenta_ink',CASE WHEN size_code='2x2' THEN 0.6 ELSE 0.3 END,'yellow_ink',CASE WHEN size_code='2x2' THEN 0.8 ELSE 0.4 END)) FROM (VALUES('1x1'),('2x2'),('passport'),('loose_cute'),('loose_wallet'),('loose_3r'),('loose_4r'),('loose_5r'),('loose_8r')) sizes(size_code))) standard,
 (SELECT jsonb_object_agg('tarpaulin_'||code,jsonb_build_object('container_type','pack','capacity_ml',350,'minimum_threshold_ml',5,'ml_per_square_foot',coefficient))
 FROM (VALUES('black_ink',0.1),('cyan_ink',0.2),('magenta_ink',0.3),('yellow_ink',0.4)) c(code,coefficient)) tarp,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',100,'cyan_ink',100,'magenta_ink',100,'yellow_ink',100)) FROM public.branches) openings,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'tarpaulin_black_ink',100,'tarpaulin_cyan_ink',100,'tarpaulin_magenta_ink',100,'tarpaulin_yellow_ink',100)) FROM public.branches) tarp_openings;
GRANT SELECT ON cal196 TO authenticated;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok('SELECT public.get_super_admin_physical_inventory_configuration()','42501',NULL::text,'customer cannot inspect calibration');
SELECT throws_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',standard,openings,gen_random_uuid()) FROM cal196$$,'42501',NULL::text,'customer cannot cut over ink');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',jsonb_set(standard,'{book_binding_medium_ml_per_page}','-1'),openings,gen_random_uuid()) FROM cal196$$,'22023',NULL::text,'invalid nonblank Book estimate fails closed');
SELECT throws_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',jsonb_set(standard,'{photo_ml_per_piece,1x1,black_ink}','-1'),openings,gen_random_uuid()) FROM cal196$$,'22023',NULL::text,'invalid nonblank Photo estimate fails closed');
SELECT throws_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',jsonb_set(standard,'{black_ink,container_type}','"roll"'),openings,gen_random_uuid()) FROM cal196$$,'22023',NULL::text,'invalid container fails closed');
RESET ROLE;
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND is_active),'failed cutovers leave all channels inactive');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',standard,openings,'00000000-0000-4000-8000-000000196901') FROM cal196$$,'complete Standard cutover succeeds');
SELECT ok((SELECT (public.configure_super_admin_printer_ink_cutover('standard',standard,openings,'00000000-0000-4000-8000-000000196901')->>'already_applied')::boolean FROM cal196),'same cutover request is idempotent');
SELECT throws_ok($$SELECT public.configure_super_admin_printer_ink_cutover('tarpaulin',tarp-'tarpaulin_yellow_ink',tarp_openings,gen_random_uuid()) FROM cal196$$,'22023',NULL::text,'partial Tarpaulin cutover rejects');
SELECT lives_ok($$SELECT public.configure_super_admin_printer_ink_cutover('tarpaulin',tarp,tarp_openings,'00000000-0000-4000-8000-000000196902') FROM cal196$$,'independent Tarpaulin cutover succeeds');
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package((SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='a4_matte_photo_paper'),'ream',100,'{"reporting_unit":null,"capacity":1}')$$,'22023',NULL::text,'Photo paper package is not invented');
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package((SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='lamination_unit'),'ream',150,'{"reporting_unit":"ream","capacity":100}')$$,'Lamination conversion can be configured');
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package((SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',2.5,'{"reporting_unit":null,"capacity":1}')$$,'explicit fractional meter roll can be configured');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.update_super_admin_printer_ink_calibration('standard',standard,(SELECT jsonb_agg(x ORDER BY x->>'item_code',x->>'service_code') FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'rules') x WHERE x->>'item_code' IN ('black_ink','cyan_ink','magenta_ink','yellow_ink'))) FROM cal196$$,'active calibration can be maintained without another cutover');
SELECT throws_ok($$SELECT public.update_super_admin_printer_ink_calibration('standard',standard,'[]') FROM cal196$$,'PT409',NULL::text,'stale calibration update rejects');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='black_ink')),100::numeric,'calibration maintenance preserves physical stock');
SELECT is((SELECT reporting_unit::text FROM public.inventory_items WHERE code='black_ink'),'cartridge','Black container is item-specific');
SELECT is((SELECT reporting_unit::text FROM public.inventory_items WHERE code='cyan_ink'),'pack','Cyan can use package');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_toner_yield','colored_toner_yield','tarpaulin_ink_allowance') AND is_active),'legacy ink items retire only after their pool cutover');
SELECT is((SELECT count(*) FROM public.inventory_items WHERE code IN ('black_toner_yield','colored_toner_yield') AND base_unit='page_yield_unit'),2::bigint,'legacy page yield history keeps its unit');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE i.code IN ('black_toner_yield','colored_toner_yield','tarpaulin_ink_allowance')),'cutover never converts legacy balances to channel ink');
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000196003','Future QA 196','QA',true);
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196003' AND quantity_on_hand<>0),'future branch starts at zero');
SELECT is((SELECT count(*) FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196003'),(SELECT count(*) FROM public.inventory_items),'future branch receives every current/history identity');

UPDATE public.branch_inventory SET quantity_on_hand=10,minimum_threshold=10 WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape')),0::bigint,'Hem transfer starts with explicitly zero history');
GRANT swiftpress_physical_stock_correction_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_physical_stock_correction_owner;
SELECT lives_ok('SELECT public.swiftpress_transfer_hem_stock()','legacy feet transfer into untouched meter stock');
RESET ROLE;
REVOKE swiftpress_physical_stock_correction_owner FROM postgres;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter')),3.048::numeric,'10 physical feet become exactly 3.048 meters');
SELECT results_eq($$SELECT metadata->>'operation',quantity_before,quantity_after FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape') ORDER BY created_at,id$$,
 $$VALUES ('existing_stock_baseline',0::numeric,10::numeric),('hem_transfer_out',10::numeric,0::numeric)$$,'legacy Hem baseline sorts first and joins exactly to transfer-out ending at zero');
SELECT ok((SELECT min(created_at) FILTER (WHERE metadata->>'operation'='existing_stock_baseline') < min(created_at) FILTER (WHERE metadata->>'operation'='hem_transfer_out') FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape')),'Hem transfer timestamp is strictly after synthetic baseline');
SELECT results_eq($$SELECT quantity_before,quantity_after FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter') ORDER BY created_at,id$$,
 $$VALUES (0::numeric,3.048::numeric)$$,'new meter transfer ledger starts at zero and ends at exact physical stock');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT results_eq($$SELECT x->>'item_code',(x->>'first_quantity_before')::numeric,(x->>'chain_break_count')::integer,(x->>'latest_quantity_after')::numeric,(x->>'quantity_on_hand')::numeric,x->>'status',x->'issues' FROM jsonb_array_elements(public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000196002')->'items') x WHERE x->>'item_code' IN ('tarpaulin_hem_tape','tarpaulin_hem_tape_meter') ORDER BY x->>'item_code'$$,
 $$VALUES ('tarpaulin_hem_tape',0::numeric,0,0::numeric,0::numeric,'consistent','[]'::jsonb),('tarpaulin_hem_tape_meter',0::numeric,0,3.048::numeric,3.048::numeric,'consistent','[]'::jsonb)$$,'protected strict Hem reconciliation has no nonzero start, chain break or current balance mismatch');
RESET ROLE;

SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter')),4::numeric,'meter alert preserves physical intent with whole Base threshold');
SELECT is((SELECT sum(quantity_delta) FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196002' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape')),0::numeric,'legacy ledger balances to zero in feet');
SELECT ok(EXISTS(SELECT 1 FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE branch_id='00000000-0000-4000-8000-000000196002' AND i.code='tarpaulin_hem_tape' AND i.base_unit='linear_foot' AND quantity_delta=-10),'old transfer-out movement still displays linear feet');
 SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,'00000000-0000-4000-8000-000000196903','QA delivery')$$,'whole Roll input converts to exact decimal meters');
 SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'meter',1,gen_random_uuid(),NULL)$$,'PT409',NULL::text,'configured Roll cannot be bypassed with Base meters');
SELECT throws_ok('UPDATE public.branch_inventory SET quantity_on_hand=5','42501',NULL::text,'browser cannot write stock directly');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter')),2.5::numeric,'exact meter restock recorded');
 SET LOCAL ROLE authenticated;
 SELECT ok((public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,'00000000-0000-4000-8000-000000196903','QA delivery')->>'already_applied')::boolean,'fixed-unit restock replay remains idempotent');
 SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',2,'00000000-0000-4000-8000-000000196903','QA delivery')$$,'23505',NULL::text,'changed package quantity cannot reuse an idempotency key');
 SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_vinyl_10oz'),'square_foot',1,gen_random_uuid(),'Base-unit-only delivery')$$,'NULL Reporting Unit safely uses its existing Base Unit');
 SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_vinyl_10oz'),'roll',1,gen_random_uuid(),'Forged package')$$,'PT409',NULL::text,'NULL Reporting Unit does not create a Roll conversion');
 RESET ROLE;

-- Whole selected Roll magnitudes may produce exact decimal meter adjustments.
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,'00000000-0000-4000-8000-000000196904','QA counted roll','increase')$$,'Super Admin Increase one Roll adds exact 2.5 meters');
SELECT lives_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,'00000000-0000-4000-8000-000000196905','QA counted roll','decrease')$$,'Super Admin Decrease one Roll removes exact 2.5 meters');
SELECT lives_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,'00000000-0000-4000-8000-000000196904','QA counted roll','increase')$$,'decimal adjustment replay remains idempotent');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,gen_random_uuid(),'QA counted roll','invalid')$$,'22023',NULL::text,'invalid adjustment direction denied');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1.5,gen_random_uuid(),'QA counted roll','increase')$$,'22023',NULL::text,'fractional Human-selected adjustment still denied');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'bottle',1,gen_random_uuid(),'QA counted roll','increase')$$,'22023',NULL::text,'unconfigured adjustment unit still denied');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',2,gen_random_uuid(),'QA counted roll','decrease')$$,'22023',NULL::text,'decimal adjustment cannot overdraw stock');
RESET ROLE;
SELECT results_eq($$SELECT transaction_type::text,metadata->>'selected_unit',(metadata->>'selected_quantity')::numeric,(metadata->>'trusted_conversion')::numeric,quantity_before,quantity_delta,quantity_after,quantity_before+quantity_delta=quantity_after FROM public.inventory_transactions WHERE idempotency_key IN ('00000000-0000-4000-8000-000000196904','00000000-0000-4000-8000-000000196905') ORDER BY idempotency_key$$,
 $$VALUES ('manual_adjustment','roll',1::numeric,2.5::numeric,2.5::numeric,2.5::numeric,5::numeric,true),('manual_adjustment','roll',1::numeric,2.5::numeric,5::numeric,-2.5::numeric,2.5::numeric,true)$$,'signed decimal movements preserve selected input, trusted conversion and exact arithmetic without rounding');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter')),2.5::numeric,'Increase and Decrease reconcile to original exact meter stock');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE idempotency_key IN ('00000000-0000-4000-8000-000000196904','00000000-0000-4000-8000-000000196905')),2::bigint,'replay and rejected adjustments append no extra movements');
 SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196012","role":"authenticated"}',true);
 SET LOCAL ROLE authenticated;
 SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'inventory_item_id')::uuid FROM jsonb_array_elements(public.get_branch_inventory()) x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,gen_random_uuid(),'Denied delivery')$$,'42501',NULL::text,'assigned Branch Admin cannot directly restock physical stock');
 SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'inventory_item_id')::uuid FROM jsonb_array_elements(public.get_branch_inventory()) x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,gen_random_uuid(),'Denied correction','increase')$$,'42501',NULL::text,'assigned Branch Admin cannot directly adjust physical stock');
 SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196002',(SELECT (x->>'inventory_item_id')::uuid FROM jsonb_array_elements(public.get_branch_inventory()) x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,gen_random_uuid(),'Denied other branch','increase')$$,'42501',NULL::text,'Branch Admin cannot adjust another branch stock');
 SELECT ok(jsonb_array_length(public.get_branch_inventory())>0,'Branch Admin retains assigned-branch stock read');
 RESET ROLE;
 SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
-- Deliberately inconsistent trusted metadata is isolated inside this rollback.
UPDATE public.inventory_items SET units_per_reporting_unit=2.5 WHERE code='tarpaulin_eyelets';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_eyelets'),'pack',1,gen_random_uuid(),'QA whole-stock control','increase')$$,'22023',NULL::text,'piece stock rejects fractional canonical package adjustment');
RESET ROLE;
UPDATE public.inventory_items SET units_per_reporting_unit=100 WHERE code='tarpaulin_eyelets';
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package((SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',2.5001,'{"reporting_unit":"roll","capacity":2.5}')$$,'four-decimal meter conversion is configurable exactly');
RESET ROLE;
 SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',1,'00000000-0000-4000-8000-000000196906','QA exact precision','increase')$$,'whole Roll adjustment retains all four decimal places');
RESET ROLE;
SELECT is((SELECT quantity_delta FROM public.inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000196906'),2.5001::numeric,'adjustment does not round the trusted four-decimal conversion');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter')),5.0001::numeric,'four-decimal adjustment retains exact final balance');
SELECT is((SELECT sum(quantity_delta) FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter')),5.0001::numeric,'restock and decimal manual adjustments reconcile exactly');
UPDATE public.inventory_items SET units_per_reporting_unit=2.5 WHERE code='tarpaulin_hem_tape_meter';

-- Synthetic locked production facts isolate inventory calculation. Existing
-- Tests 050/075/194 independently exercise complete service lifecycle boundaries.
CREATE FUNCTION pg_temp.ready196(service text,snapshot jsonb,pages integer) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid(); oid uuid:=gen_random_uuid();
BEGIN
 ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
 ALTER TABLE public.orders DISABLE TRIGGER USER;
 ALTER TABLE public.payments DISABLE TRIGGER USER;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,paper_size,total_pages,subtotal_amount,total_amount,branch_locked_at)
 VALUES(sid,'00000000-0000-4000-8000-000000196001','00000000-0000-4000-8000-000000196011',service,'registered','draft',3,'a4',pages,1,1,now());
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
 VALUES(oid,'INV196-'||oid,sid,'00000000-0000-4000-8000-000000196001','00000000-0000-4000-8000-000000196011',service,'registered','ready_for_claiming',CASE WHEN service='tarpaulin_printing' THEN 'tarpaulin' ELSE 'standard' END::public.queue_lane,3,'a4',pages,1,1::text,snapshot,now(),now(),now());
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,'00000000-0000-4000-8000-000000196001','cash','successful',1,'196:'||oid,now());
 INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test',repeat('f',64));
 ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
 ALTER TABLE public.orders ENABLE TRIGGER USER;
 ALTER TABLE public.payments ENABLE TRIGGER USER;
 RETURN oid;
END $f$;
CREATE TEMP TABLE orders196(kind text,order_id uuid);
INSERT INTO orders196 VALUES('book',pg_temp.ready196('book_binding','{"total_pages_per_copy":4}',4));
INSERT INTO orders196 VALUES('photo',pg_temp.ready196('photo_print',jsonb_build_object('photo_configuration',jsonb_build_object('mode','package','sets_or_pieces',3,'option_code','package_2x2','total_physical_pieces',12,'components',jsonb_build_array(jsonb_build_object('size_code','2x2','quantity',4,'total_quantity',12))),
 'inventory_usage',(SELECT jsonb_build_object('inventory_item_id',i.id,'inventory_item_code',i.code,'quantity_per_unit',0.2,'consumption_basis','per_package','is_provisional',true) FROM public.inventory_items i WHERE code='a4_matte_photo_paper')),NULL));
INSERT INTO orders196 VALUES('combination',pg_temp.ready196('photo_print','{"photo_configuration":{"mode":"package","sets_or_pieces":3,"total_physical_pieces":24,"components":[{"size_code":"1x1","total_quantity":18},{"size_code":"2x2","total_quantity":6}]}}',NULL));
INSERT INTO orders196 VALUES('tarp',pg_temp.ready196('tarpaulin_printing','{"tarpaulin_configuration":{"requested_width_ft":3,"requested_height_ft":6}}',NULL));
GRANT SELECT ON orders196 TO authenticated,swiftpress_inventory_finishing_owner;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196012","role":"authenticated"}',true);
GRANT swiftpress_inventory_finishing_owner TO postgres WITH INHERIT FALSE,SET TRUE;
SET LOCAL ROLE swiftpress_inventory_finishing_owner;
SELECT lives_ok('SELECT public.swiftpress_physical_ink_model()','complete Standard model validates all service calibrations');
SELECT results_eq($$SELECT x->>'code',(x->>'required')::numeric FROM jsonb_array_elements(public.swiftpress_service_ink_requirements((SELECT order_id FROM orders196 WHERE kind='book'))) x ORDER BY x->>'code'$$,
 $$VALUES ('black_ink',3.6::numeric),('cyan_ink',1.2::numeric),('magenta_ink',1.2::numeric),('yellow_ink',1.2::numeric)$$,'Book locked pages/copies use half Black and one sixth each C/M/Y');
SELECT results_eq($$SELECT x->>'code',(x->>'required')::numeric FROM jsonb_array_elements(public.swiftpress_service_ink_requirements((SELECT order_id FROM orders196 WHERE kind='combination'))) x ORDER BY x->>'code'$$,
 $$VALUES ('black_ink',3::numeric),('cyan_ink',6::numeric),('magenta_ink',9::numeric),('yellow_ink',12::numeric)$$,'Photo Combination applies size-specific component counts');
SELECT results_eq($$SELECT x->>'code',(x->>'required')::numeric FROM jsonb_array_elements(public.swiftpress_service_ink_requirements((SELECT order_id FROM orders196 WHERE kind='tarp'))) x ORDER BY x->>'code'$$,
 $$VALUES ('tarpaulin_black_ink',5.4::numeric),('tarpaulin_cyan_ink',10.8::numeric),('tarpaulin_magenta_ink',16.2::numeric),('tarpaulin_yellow_ink',21.6::numeric)$$,'Tarpaulin uses independent channel coefficients and authoritative area times quantity');
RESET ROLE;
REVOKE swiftpress_inventory_finishing_owner FROM postgres;
 SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196012","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order((SELECT order_id FROM orders196 WHERE kind='book'),'123456','pin_entry')$$,'protected Book release adds physical ink');
SELECT lives_ok($$SELECT public.release_photo_print_order((SELECT order_id FROM orders196 WHERE kind='photo'),'123456','pin_entry')$$,'protected Photo release adds ink and preserves paper');
RESET ROLE;
SELECT results_eq($$SELECT i.code,-t.quantity_delta FROM public.inventory_transactions t JOIN public.inventory_items i ON i.id=t.inventory_item_id WHERE t.order_id=(SELECT order_id FROM orders196 WHERE kind='photo') ORDER BY i.code$$,
 $$VALUES ('a4_matte_photo_paper',0.6::numeric),('black_ink',2.4::numeric),('cyan_ink',4.8::numeric),('magenta_ink',7.2::numeric),('yellow_ink',9.6::numeric)$$,'Photo release has exact itemized paper and four-channel movements');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000196001' AND inventory_item_id=(SELECT id FROM public.inventory_items WHERE code='a4_matte_photo_paper')),98.8::numeric,'Photo release preserves fractional paper balance');
SELECT ok((SELECT NOT requires_afa FROM public.services WHERE code='photo_print'),'Photo still has no AFA');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.inventory_items WHERE code LIKE 'book_binding%ink%' OR code LIKE 'photo%ink%'),'Book and Photo share the existing Standard pool');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('swiftpress_service_ink_requirements','swiftpress_deduct_service_ink','swiftpress_required_photo_ink_sizes','swiftpress_normalize_document_paper_stock') AND (has_function_privilege('authenticated',oid,'EXECUTE') OR has_function_privilege('anon',oid,'EXECUTE') OR has_function_privilege('service_role',oid,'EXECUTE'))),'internal helpers have no browser/gateway EXECUTE');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('swiftpress_service_ink_requirements','swiftpress_deduct_service_ink','configure_super_admin_printer_ink_cutover','restock_physical_inventory_unit','adjust_physical_inventory_unit','set_super_admin_inventory_package','swiftpress_normalize_document_paper_stock') AND (NOT prosecdef OR proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog']::text[])),'new protected functions retain exact safe search paths');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid=m.roleid WHERE r.rolname IN ('swiftpress_inventory_finishing_owner','swiftpress_physical_stock_correction_owner') AND (m.member IN ('anon'::regrole,'authenticated'::regrole,'service_role'::regrole) OR (m.member='postgres'::regrole AND (m.set_option OR m.inherit_option)))),'temporary owner SET/INHERIT and browser memberships are absent');
SELECT ok(NOT has_schema_privilege('swiftpress_physical_stock_correction_owner','public','CREATE') AND NOT has_schema_privilege('swiftpress_inventory_finishing_owner','public','CREATE'),'temporary schema CREATE revoked');
-- Architecture-approved physical validation coverage.
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000196013","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll','NaN'::numeric,gen_random_uuid(),'QA invalid input','increase')$$,'22023',NULL::text,'Super Admin physical adjustment rejects NaN');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll','Infinity'::numeric,gen_random_uuid(),'QA invalid input','increase')$$,'22023',NULL::text,'Super Admin physical adjustment rejects Infinity');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',0,gen_random_uuid(),'QA invalid input','increase')$$,'22023',NULL::text,'Super Admin physical adjustment rejects zero');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',0.00001,gen_random_uuid(),'QA invalid input','increase')$$,'22023',NULL::text,'Super Admin physical adjustment rejects excess precision');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000196001',(SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.get_super_admin_physical_inventory_configuration()->'items') x WHERE x->>'code'='tarpaulin_hem_tape_meter'),'roll',2,'00000000-0000-4000-8000-000000196904','QA counted roll','increase')$$,'23505',NULL::text,'physical adjustment operation cannot be reused with changed quantity');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
