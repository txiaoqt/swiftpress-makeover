-- Permanent post-migration Test 249. All runtime identities/data are created here and rolled back.
-- Requires a disposable fully migrated schema with inactive Standard physical ink and no active Super Admin.
-- No legacy row is assumed or fabricated: those three assertions live in
-- ../replay/249_staff_onboarding_legacy.mjs, which seeds its own pre-migration state.
-- Run with psql -X -v ON_ERROR_STOP=1 or the normal pgTAP runner; never target hosted data.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(29);
DO $fixture$ BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles WHERE role='super_admin' AND is_active)
 OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink') AND is_active) THEN
  RAISE EXCEPTION 'Test 249 requires a disposable fresh migration fixture: no active Super Admin; Standard physical ink inactive' USING ERRCODE='55000';
 END IF;
END $fixture$;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000024901'||n)::uuid,'authenticated','authenticated','combined-'||n||'@example.invalid','',NULL,
 jsonb_build_object('swiftpress_staff_invitation_generation','00000000-0000-4000-8000-000000249111'),'{}',now(),now() FROM generate_series(0,2)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
 ('00000000-0000-4000-8000-000000249010','Combined Super','super_admin',true),
 ('00000000-0000-4000-8000-000000249012','Combined Customer','customer',true);
CREATE TEMP TABLE ctx249(id uuid);
GRANT SELECT,INSERT ON ctx249 TO authenticated,service_role;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000249010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000249010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
INSERT INTO ctx249 SELECT public.create_branch_with_invited_admin('Combined runtime','Synthetic','00000000-0000-4000-8000-000000249011','Combined Branch Admin','00000000-0000-4000-8000-000000249111');
RESET ROLE;
SELECT ok((SELECT NOT b.is_active AND b.staff_onboarding->>'state'='pending' FROM branches b JOIN ctx249 c ON c.id=b.id),'new branch is inactive and pending');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.activate_branch(id) FROM ctx249$$,'55000',NULL::text,'Super Admin cannot bypass onboarding');
RESET ROLE;
CREATE FUNCTION pg_temp.event249(event text,session uuid DEFAULT '00000000-0000-4000-8000-000000249211') RETURNS boolean LANGUAGE sql AS $f$
 SELECT public.swiftpress_record_staff_onboarding('00000000-0000-4000-8000-000000249011',id,'00000000-0000-4000-8000-000000249111',session,event) FROM ctx249
$f$;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.event249('accepted');
RESET ROLE;
SELECT ok((SELECT NOT b.is_active FROM branches b JOIN ctx249 c ON c.id=b.id),'accepted invitation alone does not activate');
SET LOCAL ROLE service_role;
SELECT pg_temp.event249('setup');
SELECT throws_ok($$SELECT pg_temp.event249('login','00000000-0000-4000-8000-000000249212')$$,'42501',NULL::text,'password setup without sign-out cannot activate');
RESET ROLE;
SELECT ok((SELECT NOT b.is_active FROM branches b JOIN ctx249 c ON c.id=b.id),'completed setup alone remains inactive');
SET LOCAL ROLE service_role;
SELECT pg_temp.event249('signout');
SELECT is(pg_temp.event249('login','00000000-0000-4000-8000-000000249212'),true,'subsequent normal session activates once');
SELECT is(pg_temp.event249('login','00000000-0000-4000-8000-000000249213'),false,'subsequent login is idempotent');
RESET ROLE;
CREATE TEMP TABLE input249 AS SELECT
 (SELECT id FROM inventory_items WHERE code='black_ink') ink,
 (SELECT id FROM inventory_items WHERE code='a4_bond_paper') paper,
 (SELECT jsonb_object_agg(code,jsonb_build_object('container_type','bottle','capacity_ml',50,'minimum_threshold_ml',50)) FROM unnest(ARRAY['black_ink','cyan_ink','magenta_ink','yellow_ink'])code)
 ||jsonb_build_object('black_ml_per_coverage_equivalent',0.3,'equal_cmy_ml_per_channel_coverage_equivalent',0.2,'book_binding_medium_ml_per_page',0.26,
 'photo_ml_per_piece',(SELECT jsonb_object_agg(size,jsonb_build_object('black_ink',0.01,'cyan_ink',0.01,'magenta_ink',0.01,'yellow_ink',0.01)) FROM unnest(ARRAY['1x1','2x2','passport','loose_cute','loose_wallet','loose_3r','loose_4r','loose_5r','loose_8r'])size)) configuration,
 (SELECT jsonb_agg(jsonb_build_object('branch_id',id,'black_ink',0,'cyan_ink',0,'magenta_ink',0,'yellow_ink',0)) FROM branches) openings;
GRANT SELECT ON input249 TO authenticated;
CREATE TEMP TABLE inks249 AS SELECT id FROM inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink');
GRANT SELECT ON inks249 TO authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000249010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000249010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.configure_super_admin_printer_ink_cutover('standard',configuration,openings,'00000000-0000-4000-8000-000000249100') FROM input249;
SELECT public.restock_physical_inventory_unit(c.id,i.id,'bottle',4,gen_random_uuid(),'Synthetic 50 mL restock') FROM ctx249 c,inks249 i;
SELECT public.restock_physical_inventory_unit(c.id,paper,'ream',1,'00000000-0000-4000-8000-000000249101','Synthetic paper') FROM ctx249 c,input249;
SELECT public.set_super_admin_inventory_threshold_unit(c.id,ink,50,'bottle',1,'milliliter','bottle',50) FROM ctx249 c,input249;
RESET ROLE;
-- Same minimal valid ready-order fixture pattern as accepted Test 196.
-- Only synthetic fixture construction disables these unrelated row producers; every trigger is re-enabled before release.
CREATE FUNCTION pg_temp.ready249(p_pages integer,p_branch uuid) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid(); oid uuid:=gen_random_uuid();
BEGIN
 ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
 ALTER TABLE public.orders DISABLE TRIGGER USER;
 ALTER TABLE public.payments DISABLE TRIGGER USER;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,paper_size,total_pages,subtotal_amount,total_amount,branch_locked_at)
 VALUES(sid,p_branch,'00000000-0000-4000-8000-000000249012','book_binding','registered','draft',1,'a4',p_pages,1,1,now());
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,paper_size,total_pages,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
 VALUES(oid,'COMBINED-'||oid,sid,p_branch,'00000000-0000-4000-8000-000000249012','book_binding','registered','ready_for_claiming','standard',1,'a4',p_pages,1,'Book',jsonb_build_object('total_pages_per_copy',p_pages),now(),now(),now());
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,p_branch,'cash','successful',1,'249:'||oid,now());
 INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test',repeat('f',64));
 ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
 ALTER TABLE public.orders ENABLE TRIGGER USER;
 ALTER TABLE public.payments ENABLE TRIGGER USER;
 RETURN oid;
END $f$;
CREATE TEMP TABLE orders249(kind text,id uuid);
INSERT INTO orders249 SELECT 'first',pg_temp.ready249(2,id) FROM ctx249;
INSERT INTO orders249 SELECT 'second',pg_temp.ready249(3,id) FROM ctx249;
INSERT INTO orders249 SELECT 'cross',pg_temp.ready249(380,id) FROM ctx249;
GRANT SELECT ON orders249 TO authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000249011',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000249011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders249 WHERE kind='first'$$,'actual protected release computes and deducts configured service ink');
RESET ROLE;
SELECT is((SELECT -t.quantity_delta FROM inventory_transactions t,orders249 o,input249 i WHERE o.kind='first' AND t.order_id=o.id AND t.inventory_item_id=i.ink),0.26::numeric,'existing coefficient and locked pages calculate 0.26 mL');
SELECT is((SELECT quantity_on_hand FROM branch_inventory b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.inventory_item_id=i.ink),199.74::numeric,'four 50 mL bottles retain exact Base balance after real release');
SELECT is((SELECT active_remaining FROM swiftpress_ink_bottles.batches b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.item_id=i.ink),49.74::numeric,'real release advances active bottle to 49.74 mL');
SELECT is((SELECT sum(unopened) FROM swiftpress_ink_bottles.batches b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.item_id=i.ink),3::numeric,'three unopened bottles remain');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders249 WHERE kind='first'$$,'55000',NULL::text,'retry cannot release or consume the order twice');
RESET ROLE;
SELECT is((SELECT count(*) FROM inventory_transactions t,orders249 o,input249 i WHERE o.kind='first' AND t.order_id=o.id AND t.inventory_item_id=i.ink),1::bigint,'one ink ledger entry per successful release');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000249010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000249010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT item#>>'{logical_bottles,unopened}' FROM jsonb_array_elements(public.get_super_admin_inventory(c.id)->'items') item WHERE item->>'code'='black_ink'),'3','runtime projection exposes three unopened bottles') FROM ctx249 c;
SELECT public.set_super_admin_inventory_package(ink,'bottle',83,'{"reporting_unit":"bottle","capacity":50}') FROM input249;
SELECT public.restock_physical_inventory_unit(c.id,ink,'bottle',5,'00000000-0000-4000-8000-000000249102','Synthetic 83 mL bottles') FROM ctx249 c,input249;
RESET ROLE;
SELECT is((SELECT sum(unopened) FROM swiftpress_ink_bottles.batches b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.item_id=i.ink),8::numeric,'new restock count is dynamic: three old plus five new');
SELECT is((SELECT quantity_on_hand FROM branch_inventory b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.inventory_item_id=i.ink),614.74::numeric,'new configured 83 mL capacity adds exactly 415 mL');
SELECT is((SELECT minimum_threshold FROM branch_inventory b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.inventory_item_id=i.ink),83::numeric,'one-Bottle threshold follows configured capacity independently');
SELECT is((SELECT threshold_intent->>'basis' FROM branch_inventory b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.inventory_item_id=i.ink),'package','selected threshold intent retained');
SELECT results_eq($$SELECT b.original_capacity,b.original_count FROM swiftpress_ink_bottles.batches b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.item_id=i.ink ORDER BY b.id$$,$$SELECT * FROM (VALUES(50::numeric,4::bigint),(83::numeric,5::bigint)) expected$$,'old and future acquired capacities remain distinct and immutable');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000249011',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000249011","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders249 WHERE kind='second'$$,'different locked production pages calculate different consumption');
SELECT lives_ok($$SELECT public.release_book_binding_order(id,'123456','pin_entry') FROM orders249 WHERE kind='cross'$$,'actual release consumption crosses an old bottle boundary');
RESET ROLE;
SELECT is((SELECT -t.quantity_delta FROM inventory_transactions t,orders249 o,input249 i WHERE o.kind='second' AND t.order_id=o.id AND t.inventory_item_id=i.ink),0.39::numeric,'three pages dynamically consume 0.39 mL');
SELECT is((SELECT -t.quantity_delta FROM inventory_transactions t,orders249 o,input249 i WHERE o.kind='cross' AND t.order_id=o.id AND t.inventory_item_id=i.ink),49.4::numeric,'380 pages dynamically consume 49.4 mL');
SELECT is((SELECT quantity_on_hand FROM branch_inventory b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.inventory_item_id=i.ink),564.95::numeric,'Base quantity reflects only existing release deductions');
SELECT is((SELECT active_remaining FROM swiftpress_ink_bottles.batches b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.item_id=i.ink AND b.original_capacity=50),49.95::numeric,'boundary excess advances the next older 50 mL bottle');
SELECT is((SELECT sum(unopened) FROM swiftpress_ink_bottles.batches b,ctx249 c,input249 i WHERE b.branch_id=c.id AND b.item_id=i.ink),7::numeric,'older unopened bottles precede newer 83 mL bottles');
SELECT is((SELECT sum(t.quantity_delta) FROM inventory_transactions t,ctx249 c,input249 i WHERE t.branch_id=c.id AND t.inventory_item_id=i.ink),564.95::numeric,'ledger and Base balance reconcile without bookkeeping deductions');
SAVEPOINT deliberate_deactivation;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000249010',true);
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000249010","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT public.deactivate_branch(id) FROM ctx249;
RESET ROLE;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
DO $verify$ BEGIN
 IF pg_temp.event249('login','00000000-0000-4000-8000-000000249215') IS DISTINCT FROM false THEN
 RAISE EXCEPTION 'Normal login reactivated deliberate deactivation'; END IF;
END $verify$;
RESET ROLE;
DO $verify$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM branches b JOIN ctx249 c ON c.id=b.id WHERE NOT b.is_active) THEN
 RAISE EXCEPTION 'Deliberate deactivation did not remain inactive'; END IF;
END $verify$;
ROLLBACK TO deliberate_deactivation;
SELECT pass('deliberately deactivated branch remained inactive after normal login');
SELECT * FROM finish();
ROLLBACK;
