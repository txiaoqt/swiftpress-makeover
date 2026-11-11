-- Focused seven-correction inventory tests; synthetic local fixtures, always rollback.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
DO $fixture$ BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles) OR EXISTS(SELECT 1 FROM public.branches)
 OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active)
 THEN RAISE EXCEPTION 'Test 250 requires the empty disposable prerequisite fixture'; END IF;
END $fixture$;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025001'||n)::uuid,'authenticated','authenticated','packages-'||n||'@example.invalid','',now(),
 CASE WHEN n IN (2,3) THEN jsonb_build_object('swiftpress_staff_invitation_generation',CASE WHEN n=2 THEN '00000000-0000-4000-8000-000000250112' ELSE '00000000-0000-4000-8000-000000250113' END) ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(0,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
('00000000-0000-4000-8000-000000250010','Package QA Super','super_admin',true),
('00000000-0000-4000-8000-000000250011','Package QA Customer','customer',true);
CREATE FUNCTION pg_temp.signin250(p_profile uuid) RETURNS text LANGUAGE sql AS $f$
 SELECT set_config('request.jwt.claim.sub',p_profile::text,true);
 SELECT set_config('request.jwt.claims',jsonb_build_object('sub',p_profile,'role','authenticated','session_id','00000000-0000-4000-8000-000000250212',
 'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id=p_profile))::text,true)
$f$;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250010');
CREATE TEMP TABLE ctx250(b1 uuid,b2 uuid,paper uuid,tarp uuid);
GRANT SELECT,INSERT ON ctx250 TO authenticated;
GRANT SELECT ON ctx250 TO service_role;
SET LOCAL ROLE authenticated;
INSERT INTO ctx250(b1,b2) SELECT
 public.create_branch_with_invited_admin('Package QA source','Synthetic','00000000-0000-4000-8000-000000250012','Package Source','00000000-0000-4000-8000-000000250112'),
 public.create_branch_with_invited_admin('Package QA destination','Synthetic','00000000-0000-4000-8000-000000250013','Package Destination','00000000-0000-4000-8000-000000250113');
RESET ROLE;
UPDATE ctx250 SET paper=(SELECT id FROM inventory_items WHERE code='a4_bond_paper'),tarp=(SELECT id FROM inventory_items WHERE code='tarpaulin_black_ink');
CREATE FUNCTION pg_temp.onboard250(p_profile uuid,p_branch uuid,p_generation uuid) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000250211','accepted');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000250211','setup');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000250211','signout');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000250212','login');
END $f$;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.onboard250('00000000-0000-4000-8000-000000250012',b1,'00000000-0000-4000-8000-000000250112'),pg_temp.onboard250('00000000-0000-4000-8000-000000250013',b2,'00000000-0000-4000-8000-000000250113') FROM ctx250;
RESET ROLE;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250010');
CREATE TEMP TABLE calibration250 AS SELECT
 (SELECT jsonb_object_agg(code,jsonb_build_object('container_type','bottle','capacity_ml',50,'minimum_threshold_ml',1)) FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'])code)
 ||jsonb_build_object('black_ml_per_coverage_equivalent',0.3,'equal_cmy_ml_per_channel_coverage_equivalent',0.2,'book_binding_medium_ml_per_page',0.26,
 'photo_ml_per_piece',(SELECT jsonb_object_agg(size,jsonb_build_object('black_ink',0.01,'cyan_ink',0.01,'magenta_ink',0.01,'yellow_ink',0.01)) FROM unnest(ARRAY['1x1','2x2','passport','loose_cute','loose_wallet','loose_3r','loose_4r','loose_5r','loose_8r'])size)) standard,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',0,'cyan_ink',0,'magenta_ink',0,'yellow_ink',0)) FROM branches) standard_openings,
 (SELECT jsonb_object_agg(code,jsonb_build_object('container_type','pack','capacity_ml',800,'minimum_threshold_ml',1,'ml_per_square_foot',0.0001)) FROM unnest(ARRAY['tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink'])code) tarpaulin,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'tarpaulin_black_ink',0,'tarpaulin_cyan_ink',0,'tarpaulin_magenta_ink',0,'tarpaulin_yellow_ink',0)) FROM branches) tarpaulin_openings;
GRANT SELECT ON calibration250 TO authenticated;
SET LOCAL ROLE authenticated;
SELECT public.configure_super_admin_printer_ink_cutover('standard',standard,standard_openings,'00000000-0000-4000-8000-000000250100'),
 public.configure_super_admin_printer_ink_cutover('tarpaulin',tarpaulin,tarpaulin_openings,'00000000-0000-4000-8000-000000250101') FROM calibration250;
RESET ROLE;
CREATE TEMP TABLE targets250 AS SELECT id,code,reporting_unit,units_per_reporting_unit FROM inventory_items WHERE swiftpress_inventory_packages.supports(id);
GRANT SELECT ON targets250 TO authenticated;
CREATE TEMP TABLE inks250 AS SELECT id FROM inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink');
GRANT SELECT ON inks250 TO authenticated;
SELECT is((SELECT count(*) FROM targets250),15::bigint,'exactly the approved fifteen package identities are supported');
SELECT is(swiftpress_inventory_packages.presentation(b2,paper,0)->>'status','verified','zero without a tracking row is verified empty') FROM ctx250;
SELECT is(swiftpress_inventory_packages.presentation(b2,paper,0)->>'unopened','0','zero without a tracking row has no unopened packages') FROM ctx250;
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit(c.b1,t.id,t.reporting_unit,3,gen_random_uuid(),'Synthetic three original packages') FROM ctx250 c,targets250 t;
SELECT public.restock_physical_inventory_unit(c.b1,i.id,'bottle',10,gen_random_uuid(),'Synthetic Standard ink') FROM ctx250 c,inks250 i;
RESET ROLE;
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.scopes WHERE verified),15::bigint,'three protected packages establish verified sequences for all fifteen items');
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_inventory_packages.batches b JOIN targets250 t ON t.id=b.item_id WHERE b.unopened<>3 OR b.original_capacity<>t.units_per_reporting_unit OR b.original_count<>3),'each batch retains its exact trusted original capacity and count');
SELECT is((SELECT count(*) FROM swiftpress_ink_bottles.scopes),4::bigint,'the existing observer exclusively retains the four Standard inks');
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.scopes s JOIN inventory_items i ON i.id=s.item_id WHERE i.code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink')),0::bigint,'no competing observer for Standard inks');
SELECT is((SELECT sum(quantity_delta) FROM inventory_transactions WHERE inventory_item_id=paper AND branch_id=b1),1500::numeric,'three reams add exactly 1500 sheets through one stock writer') FROM ctx250;
CREATE FUNCTION pg_temp.ready250(p_pages integer,p_branch uuid) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid();oid uuid:=gen_random_uuid();
BEGIN
 ALTER TABLE public.order_submissions DISABLE TRIGGER USER;ALTER TABLE public.orders DISABLE TRIGGER USER;ALTER TABLE public.payments DISABLE TRIGGER USER;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,paper_size,total_pages,subtotal_amount,total_amount,branch_locked_at)
 VALUES(sid,p_branch,'00000000-0000-4000-8000-000000250011','book_binding','registered','draft',1,'a4',p_pages,1,1,now());
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
 VALUES(oid,'PACKAGES-'||oid,sid,p_branch,'00000000-0000-4000-8000-000000250011','book_binding','registered','ready_for_claiming','standard',1,'a4',p_pages,1,'Book',jsonb_build_object('total_pages_per_copy',p_pages),now(),now(),now());
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,p_branch,'cash','successful',1,'250:'||oid,now());
 INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test',repeat('e',64));
 ALTER TABLE public.order_submissions ENABLE TRIGGER USER;ALTER TABLE public.orders ENABLE TRIGGER USER;ALTER TABLE public.payments ENABLE TRIGGER USER;
 RETURN oid;
END $f$;
CREATE TEMP TABLE orders250(kind text,id uuid);
INSERT INTO orders250 SELECT 'partial',pg_temp.ready250(25,b1) FROM ctx250;
INSERT INTO orders250 SELECT 'span',pg_temp.ready250(600,b1) FROM ctx250;
INSERT INTO orders250 SELECT 'mixed',pg_temp.ready250(1000,b1) FROM ctx250;
INSERT INTO orders250 SELECT 'empty',pg_temp.ready250(675,b1) FROM ctx250;
GRANT SELECT ON orders250 TO authenticated;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250012');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders250 WHERE kind='partial'$$,'actual protected release consumes part of an opened ream');
RESET ROLE;
SELECT is((swiftpress_inventory_packages.presentation(b1,paper,1475)->>'unopened')::bigint,2::bigint,'partial release opens one ream') FROM ctx250;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,1475)->>'opened_base','475.0000','opened ream retains 475 sheets') FROM ctx250;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders250 WHERE kind='span'$$,'actual release spans multiple packages');
SELECT throws_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders250 WHERE kind='span'$$,'55000',NULL::text,'repeat release is rejected without consuming stock twice');
RESET ROLE;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,875)->>'opened_base','375.0000','active contents consumed before opening the next ream') FROM ctx250;
SELECT is((SELECT count(*) FROM inventory_transactions t JOIN orders250 o ON o.id=t.order_id WHERE o.kind='span' AND t.inventory_item_id=paper),1::bigint,'retry never duplicates the paper deduction') FROM ctx250;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250010');
-- Explicit synthetic Base threshold evidence, as in permanent Test 248. Numeric
-- thresholds and balances remain unchanged; no production defaults are inferred.
UPDATE inventory_items SET default_threshold_intent=public.swiftpress_make_threshold_intent('base',default_minimum_threshold,'sheet',1,default_minimum_threshold,'synthetic verified default') WHERE id=(SELECT paper FROM ctx250);
UPDATE branch_inventory SET threshold_intent=public.swiftpress_make_threshold_intent('base',minimum_threshold,'sheet',1,minimum_threshold,'synthetic verified branch') WHERE inventory_item_id=(SELECT paper FROM ctx250);
SET LOCAL ROLE authenticated;
SELECT public.set_super_admin_inventory_package(paper,'ream',400,'{"reporting_unit":"ream","capacity":500}') FROM ctx250;
SELECT public.restock_physical_inventory_unit(b1,paper,'ream',2,'00000000-0000-4000-8000-000000250102','Synthetic newer 400 sheet reams') FROM ctx250;
SELECT public.restock_physical_inventory_unit(b1,paper,'ream',2,'00000000-0000-4000-8000-000000250102','Synthetic newer 400 sheet reams') FROM ctx250;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=b1 AND inventory_item_id=paper),1675::numeric,'new capacity restock adds exactly 800 once') FROM ctx250;
SELECT results_eq($$SELECT original_capacity,original_count FROM swiftpress_inventory_packages.batches WHERE item_id=(SELECT paper FROM ctx250) ORDER BY id$$,$$SELECT * FROM (VALUES(500::numeric,3::bigint),(400::numeric,2::bigint)) expected$$,'old and new original capacities remain distinguishable');
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250012');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders250 WHERE kind='mixed'$$,'actual release spans old and newer capacity batches');
RESET ROLE;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,675)->>'opened_base','275.0000','deduction carries exactly into the newer 400 sheet batch') FROM ctx250;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,675)->>'unopened','1','one newer ream remains unopened') FROM ctx250;
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders250 WHERE kind='empty'$$,'actual release exhausts the complete logical stock pool');
RESET ROLE;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,0)->>'opened_base','0.0000','zero has no stale opened contents') FROM ctx250;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=b1 AND inventory_item_id=paper),0::numeric,'package bookkeeping never adds or removes Base stock') FROM ctx250;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250010');
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit(b1,paper,'ream',1,gen_random_uuid(),'Synthetic acquisition from zero') FROM ctx250;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,400)->>'unopened','1','restock after proven zero establishes a new verified sequence') FROM ctx250;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit(b1,paper,'sheet',1,gen_random_uuid(),'Synthetic loss','decrease') FROM ctx250$$,
 'PT409',NULL::text,'C02 rejects bare tracked-package loss without physical evidence');
RESET ROLE;
-- Preserve the historical observer regression with an explicitly synthetic
-- pre-C02 ledger fixture, not a live caller bypass of the new evidence gate.
UPDATE branch_inventory SET quantity_on_hand=399 WHERE branch_id=(SELECT b1 FROM ctx250) AND inventory_item_id=(SELECT paper FROM ctx250);
INSERT INTO inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
 SELECT b1,paper,'manual_adjustment',400,-1,399,'00000000-0000-4000-8000-000000250010','250:historical-loss','Synthetic pre-C02 loss','{"source":"physical_inventory_adjustment"}'::jsonb FROM ctx250;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,399)->>'status','unresolved','manual Base adjustment invalidates physical attribution') FROM ctx250;
CREATE TEMP TABLE reconciliation250 AS SELECT c.*,s.version,(SELECT count(*) FROM inventory_transactions) ledger_count FROM ctx250 c JOIN swiftpress_inventory_packages.scopes s ON s.branch_id=c.b1 AND s.item_id=c.paper;
GRANT SELECT ON reconciliation250 TO authenticated;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,paper,399,0,'[]','Synthetic count','00000000-0000-4000-8000-000000250103') FROM reconciliation250$$,'PT409',NULL::text,'stale tracking version rejected');
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,paper,398,version,'[]','Synthetic count','00000000-0000-4000-8000-000000250103') FROM reconciliation250$$,'PT409',NULL::text,'stale Base balance rejected');
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,paper,399,version,'[]','Synthetic count','00000000-0000-4000-8000-000000250103') FROM reconciliation250$$,'22023',NULL::text,'incorrect physical total rejected');
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,paper,399,version,'[{"unit":"ream","capacity":400,"remaining":399,"count":1,"unopened":false,"extra":true}]','Synthetic count','00000000-0000-4000-8000-000000250103') FROM reconciliation250$$,'22023',NULL::text,'malformed package data rejected');
SELECT public.reconcile_inventory_packages(b1,paper,399,version,'[{"unit":"ream","capacity":400,"remaining":399,"count":1,"unopened":false}]','Synthetic physically checked original label and remaining sheets','00000000-0000-4000-8000-000000250103') FROM reconciliation250;
SELECT public.reconcile_inventory_packages(b1,paper,399,version,'[{"unit":"ream","capacity":400,"remaining":399,"count":1,"unopened":false}]','Synthetic physically checked original label and remaining sheets','00000000-0000-4000-8000-000000250103') FROM reconciliation250;
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,paper,399,version,'[{"unit":"ream","capacity":400,"remaining":399,"count":1,"unopened":false}]','Different evidence','00000000-0000-4000-8000-000000250103') FROM reconciliation250$$,'23505',NULL::text,'conflicting replay rejected');
RESET ROLE;
SELECT is((SELECT count(*) FROM inventory_transactions),(SELECT ledger_count FROM reconciliation250),'count-only reconciliation never creates a stock transaction');
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),1::bigint,'matching reconciliation retry records one immutable audit entry');
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,399)->>'status','verified','validated count restores verified physical evidence') FROM ctx250;
SELECT throws_ok('UPDATE swiftpress_inventory_packages.batches SET original_capacity=999','55000',NULL::text,'original package capacities are immutable');
SELECT throws_ok('DELETE FROM swiftpress_inventory_packages.reconciliations','55000',NULL::text,'physical audit evidence cannot be erased');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit(b2,paper,'sheet',800,gen_random_uuid(),'Synthetic unverified loose opening','increase') FROM ctx250$$,
 'PT409',NULL::text,'C02 rejects bare tracked-package opening without physical evidence');
RESET ROLE;
-- Historical unknown opening remains unknown after a later trusted restock.
UPDATE branch_inventory SET quantity_on_hand=800 WHERE branch_id=(SELECT b2 FROM ctx250) AND inventory_item_id=(SELECT paper FROM ctx250);
INSERT INTO inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
 SELECT b2,paper,'manual_adjustment',0,800,800,'00000000-0000-4000-8000-000000250010','250:historical-opening','Synthetic pre-C02 unknown opening','{"source":"physical_inventory_adjustment"}'::jsonb FROM ctx250;
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit(b2,paper,'ream',1,gen_random_uuid(),'Synthetic known restock on unverified opening') FROM ctx250;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.presentation(b2,paper,1200)->>'status','unresolved','divisible nonzero loose opening and later packages never fabricate verification') FROM ctx250;
SELECT is(swiftpress_inventory_packages.presentation(b2,paper,1200)->'unopened','null'::jsonb,'unverified physical counts are not exposed') FROM ctx250;
CREATE TEMP TABLE projections250(kind text,evidence jsonb);
GRANT SELECT,INSERT ON projections250 TO authenticated;
SET LOCAL ROLE authenticated;
INSERT INTO projections250 SELECT 'super',j->'logical_packages' FROM ctx250 c,LATERAL jsonb_array_elements(public.get_super_admin_inventory(c.b1)->'items')j WHERE j->>'code'='a4_bond_paper';
RESET ROLE;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250012');
SET LOCAL ROLE authenticated;
INSERT INTO projections250 SELECT 'branch',j->'logical_packages' FROM jsonb_array_elements(public.get_branch_inventory())j WHERE j->>'code'='a4_bond_paper';
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,paper,399,0,'[]','Not authorized',gen_random_uuid()) FROM ctx250$$,'42501',NULL::text,'Branch Admin cannot perform physical reconciliation');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit(b2,paper,'ream',1,gen_random_uuid(),'Wrong branch') FROM ctx250$$,'42501',NULL::text,'wrong-branch stock mutation remains denied');
SELECT throws_ok('SELECT * FROM swiftpress_inventory_packages.batches','42501',NULL::text,'browser roles cannot read private package evidence directly');
RESET ROLE;
SELECT is((SELECT evidence FROM projections250 WHERE kind='branch'),(SELECT evidence FROM projections250 WHERE kind='super'),'Branch and Super Admin receive identical authoritative package evidence');
-- The current authoritative safe-source rule (migration 20261201181000)
-- requires a source to retain its branch threshold PLUS one full selected
-- reporting unit AFTER the dispatch. The older Test 250 once transferred
-- a 400-sheet ream out of only 799 source sheets, which is now correctly
-- rejected. Establish the additional stock using the protected real restock
-- RPC, not direct ledger/package writes or relaxed safety checks.
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250010');
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit(b1,paper,'ream',1,gen_random_uuid(),'Synthetic verified source package before transfer') FROM ctx250;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.presentation(b1,paper,799)->>'status','verified','source package breakdown is verified before safe transfer fixture top-up') FROM ctx250;
CREATE TEMP TABLE safe_transfer250 AS
 SELECT c.b1,c.b2,c.paper,
        bi.quantity_on_hand AS initial_base,
        bi.minimum_threshold AS source_threshold,
        i.units_per_reporting_unit AS ream_capacity,
        greatest(0,ceil((bi.minimum_threshold+2*i.units_per_reporting_unit-bi.quantity_on_hand)/
          i.units_per_reporting_unit))::numeric AS extra_reams
 FROM ctx250 c
 JOIN public.branch_inventory bi ON bi.branch_id=c.b1 AND bi.inventory_item_id=c.paper
 JOIN public.inventory_items i ON i.id=c.paper;
GRANT SELECT ON safe_transfer250 TO authenticated;
SELECT ok((SELECT extra_reams>=1 AND extra_reams<=100 AND ream_capacity=400
 AND initial_base=799 AND source_threshold>=0 FROM safe_transfer250),
 'fixture computes the exact verified restock required by current source safety threshold');
SET LOCAL ROLE authenticated;
SELECT public.restock_physical_inventory_unit(b1,paper,'ream',extra_reams,
 '00000000-0000-4000-8000-000000250109',
 'Synthetic top-up for branch-aware transfer safety reserve')
 FROM safe_transfer250;
RESET ROLE;
SELECT is((SELECT bi.quantity_on_hand FROM public.branch_inventory bi
 JOIN safe_transfer250 s ON s.b1=bi.branch_id AND s.paper=bi.inventory_item_id),
 (SELECT initial_base+extra_reams*ream_capacity FROM safe_transfer250),
 'protected restock adds only calculated extra verified physical reams');
SELECT ok((SELECT bi.quantity_on_hand>=s.source_threshold+2*s.ream_capacity
 FROM safe_transfer250 s
 JOIN public.branch_inventory bi ON bi.branch_id=s.b1 AND bi.inventory_item_id=s.paper),
 'source now has threshold plus transfer plus one full ream reserve');
SELECT is((SELECT swiftpress_inventory_packages.presentation(
 s.b1,s.paper,s.initial_base+s.extra_reams*s.ream_capacity)->>'status'
 FROM safe_transfer250 s),'verified','safe-source top-up preserves verified physical composition');

-- Exercise the same authoritative atomic writer through C02's source-evidence
-- wrapper. Retain the historical unknown destination, which cannot be certified.
CREATE TEMP TABLE manifest250 AS
 SELECT s.version,jsonb_build_array(jsonb_build_object('batch_id',b.id::text,
 'unopened','1','opened_base','0')) selection
 FROM swiftpress_inventory_packages.scopes s
 JOIN swiftpress_inventory_packages.batches b USING(branch_id,item_id,epoch)
 JOIN ctx250 c ON c.b1=s.branch_id AND c.paper=s.item_id
 WHERE b.original_capacity=400 AND b.unopened>0 ORDER BY b.id LIMIT 1;
GRANT SELECT ON manifest250 TO authenticated;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250013');
SET LOCAL ROLE authenticated;
SELECT public.request_interbranch_stock(b1,paper,'ream',1,'00000000-0000-4000-8000-000000250104','Synthetic transfer request') FROM ctx250;
RESET ROLE;
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250012');
SET LOCAL ROLE authenticated;
SELECT public.approve_interbranch_stock_with_packages('00000000-0000-4000-8000-000000250104',1,'00000000-0000-4000-8000-000000250105',NULL,selection,version) FROM manifest250;
SELECT public.approve_interbranch_stock_with_packages('00000000-0000-4000-8000-000000250104',1,'00000000-0000-4000-8000-000000250105',NULL,selection,version) FROM manifest250;
RESET ROLE;
SELECT is((SELECT bi.quantity_on_hand FROM public.branch_inventory bi
 JOIN safe_transfer250 s ON s.b1=bi.branch_id AND s.paper=bi.inventory_item_id),
 (SELECT initial_base+(extra_reams-1)*ream_capacity FROM safe_transfer250),
 'atomic transfer deducts exactly one 400-sheet ream, preserving protected source reserve');
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=b2 AND inventory_item_id=paper),1600::numeric,'existing atomic transfer receives exactly 400 sheets at destination') FROM ctx250;
SELECT is((SELECT count(*) FROM inventory_transactions WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000250104'),2::bigint,'transfer replay creates no duplicate source or receipt ledger movements');
SELECT is((SELECT swiftpress_inventory_packages.presentation(
 s.b1,s.paper,s.initial_base+(s.extra_reams-1)*s.ream_capacity)->>'status'
 FROM safe_transfer250 s),'verified','C02 actual source manifest preserves verified remaining physical evidence');
SELECT is(swiftpress_inventory_packages.presentation(b2,paper,1600)->>'status','unresolved','legacy transfer receipt without physical confirmation preserves unresolved destination') FROM ctx250;
-- Observer precision fixture tied to the actual release record above. This tests
-- ledger observation, not a substitute Tarpaulin production workflow.
CREATE FUNCTION pg_temp.deduct250(p_item uuid,p_amount numeric,p_request text) RETURNS void LANGUAGE plpgsql AS $f$
DECLARE before_quantity numeric;branch uuid;release_id bigint;order_id uuid;
BEGIN
 SELECT b1 INTO branch FROM ctx250;
 IF EXISTS(SELECT 1 FROM inventory_transactions WHERE idempotency_key=p_request) THEN RETURN; END IF;
 SELECT quantity_on_hand INTO before_quantity FROM branch_inventory WHERE branch_id=branch AND inventory_item_id=p_item FOR UPDATE;
 SELECT o.id,r.id INTO order_id,release_id FROM orders250 o JOIN release_records r ON r.order_id=o.id WHERE o.kind='partial';
 UPDATE branch_inventory SET quantity_on_hand=before_quantity-p_amount WHERE branch_id=branch AND inventory_item_id=p_item;
 INSERT INTO inventory_transactions(branch_id,inventory_item_id,order_id,release_record_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key)
 VALUES(branch,p_item,order_id,release_id,'automatic_deduction',before_quantity,-p_amount,before_quantity-p_amount,'00000000-0000-4000-8000-000000250012',p_request);
END $f$;
SELECT pg_temp.deduct250(tarp,0.0001,'250:precision'),pg_temp.deduct250(tarp,0.0001,'250:precision') FROM ctx250;
SELECT is(swiftpress_inventory_packages.presentation(b1,tarp,2399.9999)->>'opened_base','799.9999','Tarpaulin opened contents preserve four-decimal mL exactly') FROM ctx250;
SELECT is((SELECT count(*) FROM inventory_transactions WHERE idempotency_key='250:precision'),1::bigint,'idempotent precision deduction is observed once');
-- The Standard read derives aggregate contents from the existing epoch; multiple
-- physically opened bottles remain multiple records, never one fabricated bottle.
SELECT pg_temp.signin250('00000000-0000-4000-8000-000000250010');
CREATE TEMP TABLE standard_reconciliation250 AS SELECT c.b1,i.id,
 (SELECT version FROM swiftpress_ink_bottles.scopes s WHERE s.branch_id=c.b1 AND s.item_id=i.id) version FROM ctx250 c,inventory_items i WHERE i.code='black_ink';
GRANT SELECT ON standard_reconciliation250 TO authenticated;
SET LOCAL ROLE authenticated;
SELECT public.reconcile_ink_bottles(b1,id,201,version,'[{"capacity":50,"remaining":50,"count":3,"unopened":true},{"capacity":50,"remaining":25,"count":1,"unopened":false},{"capacity":50,"remaining":26,"count":1,"unopened":false}]','Synthetic verified original capacities and two separately measured opened bottles','00000000-0000-4000-8000-000000250106') FROM standard_reconciliation250;
RESET ROLE;
SELECT is(swiftpress_ink_bottles.presentation(b1,id,201)->>'opened_base','51.0000','Standard read exposes exact aggregate opened mL') FROM standard_reconciliation250;
SELECT is(swiftpress_ink_bottles.presentation(b1,id,201)->>'opened_count','2','Standard read preserves the actual multiple-opened-bottle count') FROM standard_reconciliation250;
SELECT is(swiftpress_ink_bottles.presentation(b1,id,201)->>'unopened_base','150.0000','Standard read exposes exact unopened contents independently of current capacity') FROM standard_reconciliation250;
SELECT is(swiftpress_ink_bottles.presentation(b1,id,201)->>'status','verified','existing Standard reconciliation remains functional') FROM standard_reconciliation250;
SAVEPOINT deliberate_tracking_mismatch250;
UPDATE swiftpress_inventory_packages.batches SET unopened=0,active_remaining=0 WHERE item_id=(SELECT id FROM inventory_items WHERE code='short_bond_paper');
SELECT is(swiftpress_inventory_packages.presentation(b1,(SELECT id FROM inventory_items WHERE code='short_bond_paper'),1500)->>'status','unresolved','inconsistent tracking never produces a false verified read') FROM ctx250;
ROLLBACK TO deliberate_tracking_mismatch250;
-- A synthetic System movement follows the established NULL-actor provenance
-- contract. Its physical package attribution must still become unresolved.
UPDATE branch_inventory SET quantity_on_hand=1501 WHERE branch_id=(SELECT b1 FROM ctx250) AND inventory_item_id=(SELECT id FROM inventory_items WHERE code='short_bond_paper');
INSERT INTO inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
SELECT b1,(SELECT id FROM inventory_items WHERE code='short_bond_paper'),'system_adjustment',1500,1,1501,NULL,'250:system','Synthetic package provenance check','{"source":"synthetic_package_system_adjustment"}'::jsonb FROM ctx250;
SELECT is(swiftpress_inventory_packages.presentation(b1,(SELECT id FROM inventory_items WHERE code='short_bond_paper'),1501)->>'status','unresolved','System adjustment preserves stock movement while invalidating physical attribution') FROM ctx250;
SELECT ok(NOT EXISTS(SELECT 1 FROM swiftpress_inventory_packages.scopes s WHERE s.verified AND s.base_balance IS DISTINCT FROM
 (SELECT coalesce(sum(coalesce(b.unopened*b.original_capacity,0)+b.active_remaining),0) FROM swiftpress_inventory_packages.batches b WHERE b.branch_id=s.branch_id AND b.item_id=s.item_id AND b.epoch=s.epoch)),
 'every verified scope equals its exact current-epoch physical contents');
SELECT ok(NOT EXISTS(SELECT 1 FROM branch_inventory bi WHERE bi.quantity_on_hand IS DISTINCT FROM
 (SELECT coalesce(sum(t.quantity_delta),0) FROM inventory_transactions t WHERE t.branch_id=bi.branch_id AND t.inventory_item_id=bi.inventory_item_id)),
 'Base balances equal original ledger movements with no bookkeeping deductions');
SELECT ok(NOT has_schema_privilege('authenticated','swiftpress_inventory_packages','USAGE') AND NOT has_schema_privilege('service_role','swiftpress_inventory_packages','USAGE'),'private package schema has no browser or service-role access');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),43::bigint,'all 43 existing public base tables are preserved');
-- Configured-unit regression: preserve existing verified evidence on rejected counts.
CREATE TEMP TABLE configured_unit250 AS SELECT c.b1,c.tarp,s.version,
 (SELECT jsonb_agg(to_jsonb(x) ORDER BY x.branch_id,x.item_id) FROM swiftpress_inventory_packages.scopes x) scopes,
 (SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM swiftpress_inventory_packages.batches x) batches,
 (SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM swiftpress_inventory_packages.reconciliations x) reconciliations,
 (SELECT jsonb_agg(to_jsonb(x) ORDER BY x.branch_id,x.inventory_item_id) FROM branch_inventory x) balances,
 (SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM inventory_transactions x) ledger
 FROM ctx250 c JOIN swiftpress_inventory_packages.scopes s ON s.branch_id=c.b1 AND s.item_id=c.tarp;
GRANT SELECT ON configured_unit250 TO authenticated;
SELECT is((SELECT reporting_unit::text FROM inventory_items WHERE id=(SELECT tarp FROM ctx250)),'pack','Tarpaulin reconciliation uses the authoritative configured pack unit');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,tarp,2399.9999,version,'[{"unit":"bottle","capacity":2399.9999,"remaining":2399.9999,"count":1,"unopened":true}]','Synthetic invalid bottle count',gen_random_uuid()) FROM configured_unit250$$,'22023',NULL::text,'pack item rejects bottle evidence even at the exact Base total');
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,tarp,2399.9999,version,'[{"unit":"cartridge","capacity":2399.9999,"remaining":2399.9999,"count":1,"unopened":true}]','Synthetic invalid cartridge count',gen_random_uuid()) FROM configured_unit250$$,'22023',NULL::text,'pack item rejects cartridge evidence even at the exact Base total');
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,tarp,2399.9999,version,'[{"capacity":2399.9999,"remaining":2399.9999,"count":1,"unopened":true}]','Synthetic missing unit count',gen_random_uuid()) FROM configured_unit250$$,'22023',NULL::text,'missing physical package unit is rejected');
RESET ROLE;
SELECT is((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.branch_id,x.item_id) FROM swiftpress_inventory_packages.scopes x),(SELECT scopes FROM configured_unit250),'rejected units preserve every tracking version and verified scope');
SELECT is((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM swiftpress_inventory_packages.batches x),(SELECT batches FROM configured_unit250),'rejected units create no batch and preserve existing verified evidence');
SELECT is((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM swiftpress_inventory_packages.reconciliations x),(SELECT reconciliations FROM configured_unit250),'rejected units create no reconciliation record');
SELECT is((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.branch_id,x.inventory_item_id) FROM branch_inventory x),(SELECT balances FROM configured_unit250),'rejected units leave all authoritative Base balances unchanged');
SELECT is((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM inventory_transactions x),(SELECT ledger FROM configured_unit250),'rejected units leave the complete inventory ledger unchanged');
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.reconcile_inventory_packages(b1,tarp,2399.9999,version,'[{"unit":"pack","capacity":1000,"remaining":1000,"count":2,"unopened":true},{"unit":"pack","capacity":1000,"remaining":399.9999,"count":1,"unopened":false}]','Synthetic original 1000 mL packages physically checked','00000000-0000-4000-8000-000000250107') FROM configured_unit250$$,'correct pack evidence succeeds with historical original capacity');
SELECT is((public.reconcile_inventory_packages(b1,tarp,2399.9999,version,'[{"unit":"pack","capacity":1000,"remaining":1000,"count":2,"unopened":true},{"unit":"pack","capacity":1000,"remaining":399.9999,"count":1,"unopened":false}]','Synthetic original 1000 mL packages physically checked','00000000-0000-4000-8000-000000250107')->>'already_applied')::boolean,true,'configured-unit reconciliation replay acknowledges the original request') FROM configured_unit250;
RESET ROLE;
SELECT ok((SELECT units_per_reporting_unit=800 FROM inventory_items WHERE id=(SELECT tarp FROM ctx250)) AND
 (SELECT count(*)=2 AND bool_and(original_capacity=1000 AND package_unit='pack') FROM swiftpress_inventory_packages.batches WHERE reconciliation_id='00000000-0000-4000-8000-000000250107'),'historical 1000 mL original capacities remain separate from current 800 mL configuration');
SELECT ok((SELECT s.version=c.version+1 AND s.verified FROM swiftpress_inventory_packages.scopes s JOIN configured_unit250 c ON s.branch_id=c.b1 AND s.item_id=c.tarp),'correct count advances the tracking version once and establishes verified evidence');
SELECT is((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.branch_id,x.inventory_item_id) FROM branch_inventory x),(SELECT balances FROM configured_unit250),'successful count and replay leave all Base balances unchanged');
SELECT is((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.id) FROM inventory_transactions x),(SELECT ledger FROM configured_unit250),'successful count and replay create no stock ledger movement');
-- Synthetic configuration change only; historical replay must not rewrite evidence.
-- This final fixture change is restored by the test's outer ROLLBACK.
UPDATE inventory_items SET reporting_unit='bottle' WHERE id=(SELECT tarp FROM ctx250);
SET LOCAL ROLE authenticated;
SELECT is((public.reconcile_inventory_packages(b1,tarp,2399.9999,version,'[{"unit":"pack","capacity":1000,"remaining":1000,"count":2,"unopened":true},{"unit":"pack","capacity":1000,"remaining":399.9999,"count":1,"unopened":false}]','Synthetic original 1000 mL packages physically checked','00000000-0000-4000-8000-000000250107')->>'already_applied')::boolean,true,'historical request is acknowledged after a later configured-unit change') FROM configured_unit250;
SELECT throws_ok($$SELECT public.reconcile_inventory_packages(b1,tarp,2399.9999,version+1,'[{"unit":"pack","capacity":2399.9999,"remaining":2399.9999,"count":1,"unopened":true}]','Synthetic stale rendered unit',gen_random_uuid()) FROM configured_unit250$$,'22023',NULL::text,'new request cannot reuse an old unit after the authoritative configuration changes');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
