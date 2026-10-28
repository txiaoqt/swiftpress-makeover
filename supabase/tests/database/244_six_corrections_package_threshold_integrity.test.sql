BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
-- Synthetic, rollback-only fixtures. No production package sizes are seeded.
INSERT INTO public.branches(id,name,address,is_active)
SELECT ('00000000-0000-4000-8000-00000024400'||n)::uuid,'Capacity QA '||n,'Isolated QA',false FROM generate_series(1,3) n;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000024401'||n)::uuid,'authenticated','authenticated','capacity-qa-'||n||'@example.invalid','',now(),'{}','{}',now(),now() FROM generate_series(0,4) n;
UPDATE public.profiles SET is_active=false WHERE role='super_admin' AND is_active;
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
VALUES('00000000-0000-4000-8000-000000244010','Capacity QA Super','super_admin',NULL,true),
('00000000-0000-4000-8000-000000244011','Capacity QA Branch 1','branch_admin','00000000-0000-4000-8000-000000244001',true),
('00000000-0000-4000-8000-000000244012','Capacity QA Branch 2','branch_admin','00000000-0000-4000-8000-000000244002',true),
('00000000-0000-4000-8000-000000244013','Capacity QA Branch 3','branch_admin','00000000-0000-4000-8000-000000244003',true),
('00000000-0000-4000-8000-000000244014','Capacity QA Customer','customer',NULL,true);
UPDATE public.branches SET is_active=true WHERE id IN ('00000000-0000-4000-8000-000000244001','00000000-0000-4000-8000-000000244002','00000000-0000-4000-8000-000000244003');
CREATE TEMP TABLE input244 AS SELECT
 (SELECT id FROM public.inventory_items WHERE code='black_ink') ink,
 (SELECT id FROM public.inventory_items WHERE code='a4_bond_paper') paper,
 (SELECT id FROM public.inventory_items WHERE code='tarpaulin_hem_tape_meter') hem,
 (SELECT jsonb_object_agg(code,jsonb_build_object('container_type','bottle','capacity_ml',65,'minimum_threshold_ml',65))
  FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink']) code) configuration,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',0,'cyan_ink',0,'magenta_ink',0,'yellow_ink',0)) FROM public.branches) openings;
GRANT SELECT ON input244 TO authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000244010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000244010","role":"authenticated"}',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000244010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.configure_super_admin_printer_ink_cutover('standard',configuration,openings,'00000000-0000-4000-8000-000000244100') FROM input244$$,'synthetic complete ink configuration uses existing protected cutover');
RESET ROLE;
UPDATE public.inventory_items SET default_threshold_intent=public.swiftpress_make_threshold_intent('package',1,'bottle',65,65,'isolated explicit threshold fixture') WHERE id=(SELECT ink FROM input244);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000244001',ink,65,'bottle',1,'milliliter','bottle',65) FROM input244$$,'branch 1 explicitly confirms one bottle, without divisibility inference');
SELECT lives_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000244002',ink,65,'bottle',2,'milliliter','bottle',65) FROM input244$$,'branch 2 explicitly configures two bottles');
SELECT lives_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000244003',ink,65,'bottle',0,'milliliter','bottle',65) FROM input244$$,'branch 3 explicitly configures zero bottles');
SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000244001',ink,'bottle',4,'00000000-0000-4000-8000-000000244101','Four original synthetic bottles') FROM input244$$,'four 65 mL acquisitions add 260 physical mL');
SELECT lives_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000244001',ink,'milliliter',3,'00000000-0000-4000-8000-000000244102','Synthetic partial stock','decrease') FROM input244$$,'existing base-unit adjustment leaves partial stock');
RESET ROLE;
-- SNAPSHOT SETUP END: concurrency harness may reuse only the fixture prefix.
CREATE TEMP TABLE snapshot244(label text PRIMARY KEY,stock jsonb,ledger jsonb,rules jsonb);
CREATE FUNCTION pg_temp.save244(label text) RETURNS void LANGUAGE sql AS $q$
 INSERT INTO snapshot244 SELECT label,
 (SELECT jsonb_agg(jsonb_build_array(branch_id,inventory_item_id,quantity_on_hand) ORDER BY branch_id,inventory_item_id) FROM public.branch_inventory),
 (SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY id),'[]') FROM public.inventory_transactions t),
 (SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM public.inventory_usage_rules r)
$q$;
CREATE FUNCTION pg_temp.unchanged244(label text) RETURNS boolean LANGUAGE sql AS $q$
 SELECT s.stock IS NOT DISTINCT FROM (SELECT jsonb_agg(jsonb_build_array(branch_id,inventory_item_id,quantity_on_hand) ORDER BY branch_id,inventory_item_id) FROM public.branch_inventory)
 AND s.ledger IS NOT DISTINCT FROM (SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY id),'[]') FROM public.inventory_transactions t)
 AND s.rules IS NOT DISTINCT FROM (SELECT jsonb_agg(to_jsonb(r) ORDER BY id) FROM public.inventory_usage_rules r) FROM snapshot244 s WHERE s.label=$1
$q$;
SELECT pg_temp.save244('65to75');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'65 to 75 mL conversion succeeds');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('65to75'),'capacity change preserves every physical balance, ledger row and usage rule exactly');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT ink FROM input244)),75::numeric,'one-bottle threshold remains one bottle');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244)),150::numeric,'independent two-bottle threshold remains two bottles');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244003' AND inventory_item_id=(SELECT ink FROM input244)),0::numeric,'zero threshold remains zero');
SELECT is((SELECT default_minimum_threshold FROM public.inventory_items WHERE id=(SELECT ink FROM input244)),75::numeric,'future initialization default follows its exact package count');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT ink FROM input244)),257::numeric,'partial original stock remains exactly 257 mL');
SELECT is((SELECT (metadata->>'trusted_conversion')::numeric FROM public.inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000244101'),65::numeric,'original purchase conversion remains 65');
INSERT INTO public.branches(id,name,address,is_active) VALUES('00000000-0000-4000-8000-000000244004','Capacity QA future','QA',false);
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244004' AND inventory_item_id=(SELECT ink FROM input244)),75::numeric,'future branch inherits 75 mL default without opening stock');
SELECT ok((SELECT bi.threshold_intent=i.default_threshold_intent FROM public.branch_inventory bi JOIN public.inventory_items i ON i.id=bi.inventory_item_id WHERE bi.branch_id='00000000-0000-4000-8000-000000244004' AND i.id=(SELECT ink FROM input244)),'future branch inherits exact verified default evidence');
SELECT pg_temp.save244('75to65');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',65,'{"reporting_unit":"bottle","capacity":75}') FROM input244$$,'75 to 65 mL conversion succeeds');
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',80,'{"reporting_unit":"bottle","capacity":75}') FROM input244$$,'PT409',NULL::text,'stale conversion rejects without retry hazard');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('75to65'),'reverse and stale edits preserve all stock/history/calibration');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244)),130::numeric,'two-bottle threshold reverses exactly');
-- Ambiguous legacy values require explicit reconciliation, never guessed counts.
UPDATE public.branch_inventory SET minimum_threshold=66 WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244);
SELECT pg_temp.save244('ambiguous');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'22023',NULL::text,'non-whole legacy branch threshold rejects');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('ambiguous'),'ambiguous threshold rejection changes no physical stock, ledger or rules');
SELECT is((SELECT units_per_reporting_unit FROM public.inventory_items WHERE id=(SELECT ink FROM input244)),65::numeric,'failed conversion is atomic');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244)),66::numeric,'ambiguous original threshold is not rounded');
UPDATE public.branch_inventory SET minimum_threshold=130 WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244);
SET LOCAL ROLE authenticated;
SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000244002',ink,130,'bottle',2,'milliliter','bottle',65) FROM input244;
RESET ROLE;
UPDATE public.inventory_items SET default_minimum_threshold=66 WHERE id=(SELECT ink FROM input244);
SELECT pg_temp.save244('ambiguous-default');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'22023',NULL::text,'ambiguous initialization default also rejects');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('ambiguous-default'),'ambiguous default rejection preserves the full physical ledger');
UPDATE public.inventory_items SET default_minimum_threshold=65,default_threshold_intent=public.swiftpress_make_threshold_intent('package',1,'bottle',65,65,'isolated explicit threshold fixture') WHERE id=(SELECT ink FROM input244);

SELECT pg_temp.save244('overflow');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',9999999999,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'22023',NULL::text,'unrepresentable two-package threshold rejects without rounding');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('overflow'),'overflow rolls back all attempted writes');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT ink FROM input244)),65::numeric,'earlier branch threshold rolls back when a later branch overflows');
-- Synthetic explicit whole-package paper thresholds, distinct from legacy defaults.
UPDATE public.inventory_items SET reporting_unit='ream',units_per_reporting_unit=500,default_minimum_threshold=500,default_threshold_intent=public.swiftpress_make_threshold_intent('package',1,'ream',500,500,'isolated explicit threshold fixture') WHERE id=(SELECT paper FROM input244);
UPDATE public.branch_inventory SET minimum_threshold=500,threshold_intent=public.swiftpress_make_threshold_intent('package',1,'ream',500,500,'isolated explicit threshold fixture') WHERE inventory_item_id=(SELECT paper FROM input244);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000244001',paper,'ream',1,'00000000-0000-4000-8000-000000244103','Old 500 sheet ream') FROM input244$$,'original ream adds exactly 500 sheets');
RESET ROLE;
SELECT pg_temp.save244('500to450');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package(paper,'ream',450,'{"reporting_unit":"ream","capacity":500}') FROM input244$$,'paper package change preserves explicit threshold count');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('500to450'),'500-sheet acquisition remains untouched by 450-sheet setting');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000244001',paper,'ream',1,'00000000-0000-4000-8000-000000244104','New 450 sheet ream') FROM input244$$,'future restock uses new conversion');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT paper FROM input244)),950::numeric,'mixed purchases total exactly 950 sheets');
SELECT is((SELECT (metadata->>'trusted_conversion')::numeric FROM public.inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000244103'),500::numeric,'first ream provenance is 500');
SELECT is((SELECT (metadata->>'trusted_conversion')::numeric FROM public.inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000244104'),450::numeric,'second ream provenance is 450');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000244001',paper,'sheet',1,'00000000-0000-4000-8000-000000244105','Synthetic manual correction','decrease') FROM input244$$,'manual base-unit adjustment keeps its existing meaning');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT paper FROM input244)),949::numeric,'manual adjustment deducts one sheet, not one ream');

SELECT ok((WITH chain AS (SELECT quantity_before,lag(quantity_after) OVER(ORDER BY id) previous FROM public.inventory_transactions
 WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT paper FROM input244))
 SELECT bool_and(previous IS NULL OR quantity_before=previous) FROM chain),'mixed-size paper ledger remains continuous');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000244002',ink,'bottle',1,'00000000-0000-4000-8000-000000244106','Synthetic low stock') FROM input244$$,'ordinary new bottle restock uses current 65 mL conversion');
SELECT is((SELECT x->>'stock_status' FROM jsonb_array_elements(public.get_super_admin_inventory('00000000-0000-4000-8000-000000244002')->'items') x WHERE x->>'code'='black_ink'),'low_stock','authoritative low stock follows independent two-package threshold');
RESET ROLE;
UPDATE public.inventory_items SET default_minimum_threshold=0,default_threshold_intent=public.swiftpress_make_threshold_intent('package',0,'bottle',65,0,'isolated explicit threshold fixture') WHERE id=(SELECT ink FROM input244);
UPDATE public.branch_inventory SET minimum_threshold=0,threshold_intent=public.swiftpress_make_threshold_intent('package',0,'bottle',65,0,'isolated explicit threshold fixture') WHERE inventory_item_id=(SELECT ink FROM input244);
SELECT pg_temp.save244('zero-default');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'zero default and branch thresholds permit a capacity change');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('zero-default'),'zero-threshold conversion preserves all stock, rules and ledger rows');
SELECT is((SELECT default_minimum_threshold FROM public.inventory_items WHERE id=(SELECT ink FROM input244)),0::numeric,'zero initialization default remains zero');
SELECT ok(NOT EXISTS(SELECT 1 FROM public.branch_inventory WHERE inventory_item_id=(SELECT ink FROM input244) AND minimum_threshold<>0),'every zero branch threshold remains zero');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',65,'{"reporting_unit":"bottle","capacity":75}') FROM input244$$,'zero-threshold capacity change reverses safely');
RESET ROLE;
UPDATE public.inventory_items SET reporting_unit='roll',units_per_reporting_unit=2,default_minimum_threshold=2,default_threshold_intent=public.swiftpress_make_threshold_intent('package',1,'roll',2,2,'isolated explicit threshold fixture') WHERE id=(SELECT hem FROM input244);
UPDATE public.branch_inventory SET minimum_threshold=2,threshold_intent=public.swiftpress_make_threshold_intent('package',1,'roll',2,2,'isolated explicit threshold fixture') WHERE inventory_item_id=(SELECT hem FROM input244);
SELECT pg_temp.save244('fractional-threshold');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(hem,'roll',2.5,'{"reporting_unit":"roll","capacity":2}') FROM input244$$,'22023',NULL::text,'fractional new Base threshold rejects without rounding');
RESET ROLE;
SELECT ok(pg_temp.unchanged244('fractional-threshold'),'unrepresentable meter threshold preserves all stock and ledger history');

-- A divisible legacy number is still unresolved. No package count is inferred.
UPDATE public.branch_inventory SET minimum_threshold=130,threshold_intent=NULL
 WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'22023',NULL::text,'divisible but unresolved branch threshold also rejects');
RESET ROLE;
-- Mixed verified Base and Package intent, with an independent Base default.
UPDATE public.inventory_items SET default_minimum_threshold=65,
 default_threshold_intent=public.swiftpress_make_threshold_intent('base',65,'milliliter',1,65,'isolated verified Base default') WHERE id=(SELECT ink FROM input244);
UPDATE public.branch_inventory SET minimum_threshold=65,
 threshold_intent=public.swiftpress_make_threshold_intent('base',65,'milliliter',1,65,'isolated verified Base branch')
 WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT ink FROM input244);
SET LOCAL ROLE authenticated;
SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000244002',ink,130,'bottle',2,'milliliter','bottle',65) FROM input244;
RESET ROLE;
SELECT pg_temp.save244('mixed-intent');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'mixed Base and Package intent converts atomically');
RESET ROLE;
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244001' AND inventory_item_id=(SELECT ink FROM input244)),65::numeric,'verified Base threshold stays 65, although divisible by the old capacity');
SELECT is((SELECT minimum_threshold FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244)),150::numeric,'verified two-package threshold becomes 150');
SELECT is((SELECT default_minimum_threshold FROM public.inventory_items WHERE id=(SELECT ink FROM input244)),65::numeric,'verified Base initialization default stays 65');
SELECT is((SELECT (threshold_intent->>'original_conversion')::numeric FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244002' AND inventory_item_id=(SELECT ink FROM input244)),65::numeric,'package edit retains original selected conversion evidence');
SELECT ok(pg_temp.unchanged244('mixed-intent'),'mixed intent conversion changes no stock, ledger or rules');
SELECT is((SELECT threshold_intent->>'basis' FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000244004' AND inventory_item_id=(SELECT ink FROM input244)),'package','explicit zero package branch keeps its package basis');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',65,'{"reporting_unit":"bottle","capacity":75}') FROM input244$$,'mixed intent safely reverses');
RESET ROLE;
SELECT ok(NOT has_column_privilege('authenticated','public.branch_inventory','threshold_intent','UPDATE'),'browser cannot annotate intent directly');
SELECT ok(NOT has_function_privilege('authenticated','public.swiftpress_make_threshold_intent(text,numeric,public.inventory_unit,numeric,numeric,text)','EXECUTE'),'evidence constructor is not a browser RPC');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000244014',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000244014","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'42501',NULL::text,'customer cannot change package');
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000244001',ink,65,'bottle',1,'milliliter','bottle',65) FROM input244$$,'42501',NULL::text,'customer cannot change threshold');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000244011',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000244011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_package(ink,'bottle',75,'{"reporting_unit":"bottle","capacity":65}') FROM input244$$,'42501',NULL::text,'Branch Admin cannot change package');
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon','public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb)','EXECUTE') AND NOT has_function_privilege('service_role','public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb)','EXECUTE'),'gateway package grants remain narrow');
SELECT ok(NOT has_column_privilege('authenticated','public.branch_inventory','minimum_threshold','UPDATE'),'no direct browser threshold writes');
SELECT * FROM finish();
ROLLBACK;
