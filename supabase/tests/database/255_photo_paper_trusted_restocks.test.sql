-- Photo Paper trusted whole-sheet restocks: disposable synthetic fixture; rollback only.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
DO $fixture$ BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles) OR EXISTS(SELECT 1 FROM public.branches)
 OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active)
 THEN RAISE EXCEPTION 'Test 255 requires the empty disposable prerequisite fixture'; END IF;
END $fixture$;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025501'||n)::uuid,'authenticated','authenticated','packages-'||n||'@example.invalid','',now(),
 CASE WHEN n IN (2,3) THEN jsonb_build_object('swiftpress_staff_invitation_generation',CASE WHEN n=2 THEN '00000000-0000-4000-8000-000000255112' ELSE '00000000-0000-4000-8000-000000255113' END) ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(0,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
('00000000-0000-4000-8000-000000255010','Package QA Super','super_admin',true),
('00000000-0000-4000-8000-000000255011','Package QA Customer','customer',true);
CREATE FUNCTION pg_temp.signin255(p_profile uuid) RETURNS text LANGUAGE sql AS $f$
 SELECT set_config('request.jwt.claim.sub',p_profile::text,true);
 SELECT set_config('request.jwt.claims',jsonb_build_object('sub',p_profile,'role','authenticated','session_id','00000000-0000-4000-8000-000000255212',
 'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id=p_profile))::text,true)
$f$;
SELECT pg_temp.signin255('00000000-0000-4000-8000-000000255010');
CREATE TEMP TABLE ctx255(b1 uuid,b2 uuid,paper uuid,tarp uuid);
GRANT SELECT,INSERT ON ctx255 TO authenticated;
GRANT SELECT ON ctx255 TO service_role;
SET LOCAL ROLE authenticated;
INSERT INTO ctx255(b1,b2) SELECT
 public.create_branch_with_invited_admin('Package QA source','Synthetic','00000000-0000-4000-8000-000000255012','Package Source','00000000-0000-4000-8000-000000255112'),
 public.create_branch_with_invited_admin('Package QA destination','Synthetic','00000000-0000-4000-8000-000000255013','Package Destination','00000000-0000-4000-8000-000000255113');
RESET ROLE;
UPDATE ctx255 SET paper=(SELECT id FROM inventory_items WHERE code='a4_bond_paper'),tarp=(SELECT id FROM inventory_items WHERE code='tarpaulin_black_ink');
CREATE FUNCTION pg_temp.onboard255(p_profile uuid,p_branch uuid,p_generation uuid) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000255211','accepted');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000255211','setup');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000255211','signout');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000255212','login');
END $f$;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.onboard255('00000000-0000-4000-8000-000000255012',b1,'00000000-0000-4000-8000-000000255112'),pg_temp.onboard255('00000000-0000-4000-8000-000000255013',b2,'00000000-0000-4000-8000-000000255113') FROM ctx255;
RESET ROLE;
SELECT pg_temp.signin255('00000000-0000-4000-8000-000000255010');
CREATE TEMP TABLE photos255 AS SELECT id,code FROM inventory_items WHERE code IN ('a4_glossy_photo_paper','a4_matte_photo_paper');
GRANT SELECT ON photos255 TO authenticated;
SELECT is((SELECT count(*) FROM photos255),2::bigint,'only the two approved photo identities exist');
SELECT is((SELECT count(*) FROM inventory_items WHERE swiftpress_inventory_packages.photo_supports(id)),2::bigint,'photo support does not expand any other identity');
SELECT is((SELECT count(*) FROM inventory_items WHERE swiftpress_inventory_packages.supports(id)),15::bigint,'original fifteen-item eligibility is unchanged');
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b1,p.id,0)->>'whole_sheets','0','existing branches have empty, never fabricated, zero evidence') FROM ctx255 c,photos255 p;

-- All initial Photo Paper balances are zero. Ordinary protected restocks,
-- not fabricated inventory ledger writes, provide the trusted receipt.
CREATE TEMP TABLE receipts255 AS SELECT c.b1 AS branch,p.id AS item,p.code,
 gen_random_uuid() AS first_request,gen_random_uuid() AS second_request,
 gen_random_uuid() AS third_request FROM ctx255 c CROSS JOIN photos255 p;
GRANT SELECT ON receipts255 TO authenticated;
CREATE TEMP TABLE other_balances255 AS SELECT bi.branch_id,bi.inventory_item_id,bi.quantity_on_hand
 FROM public.branch_inventory bi WHERE bi.inventory_item_id NOT IN (SELECT id FROM photos255);
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.restock_physical_inventory_unit(%L,%L,''sheet'',100,%L,''QA whole photo receipt'')',
 branch,item,first_request),'zero to 100 whole sheets uses existing authorized restock') FROM receipts255;
RESET ROLE;
SELECT is((SELECT bi.quantity_on_hand FROM branch_inventory bi WHERE bi.branch_id=r.branch AND bi.inventory_item_id=r.item),
 100::numeric,'initial restock records exactly 100 Base sheets') FROM receipts255 r;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,100)->>'status','verified',
 'trusted whole-sheet zero-opening automatically becomes Verified') FROM receipts255;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,100)->>'whole_sheets','100',
 'all 100 received sheets are whole') FROM receipts255;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,100)->>'partial_sheets','0',
 'restocking invents no partial sheets') FROM receipts255;
SELECT ok(swiftpress_inventory_packages.photo_presentation(branch,item,100)->>'verified_at' IS NOT NULL,
 'trusted restock evidence provides a valid verification timestamp') FROM receipts255;
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),0::bigint,
 'automatic restock does not invent a physical recount or mutate count history');
SET LOCAL ROLE authenticated;
SELECT is(public.restock_physical_inventory_unit(branch,item,'sheet',100,first_request,'QA whole photo receipt')->>'already_applied','true',
 'repeating the original request does not duplicate stock') FROM receipts255;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=r.branch AND inventory_item_id=r.item),100::numeric,
 'idempotent restock replay cannot double count') FROM receipts255 r;
SELECT is((SELECT count(*) FROM inventory_transactions t WHERE t.idempotency_key=r.first_request::text),1::bigint,
 'idempotent replay retains exactly one audit transaction') FROM receipts255 r;
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.restock_physical_inventory_unit(%L,%L,''sheet'',50,%L,''Second QA whole receipt'')',
 branch,item,second_request),'verified inventory accepts 50 additional whole sheets') FROM receipts255;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=r.branch AND inventory_item_id=r.item),150::numeric,
 'second valid restock preserves exact 150-sheet Base balance') FROM receipts255 r;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,150)->>'status','verified',
 'additional trusted whole-sheet receipt remains Verified') FROM receipts255;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,150)->>'whole_sheets','150',
 'all whole receipts are tracked without manual recount') FROM receipts255;
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),0::bigint,
 'second verified restock still requires no artificial count records');
SELECT ok(NOT EXISTS(
  (SELECT * FROM other_balances255 EXCEPT SELECT bi.branch_id,bi.inventory_item_id,bi.quantity_on_hand FROM public.branch_inventory bi
   WHERE bi.inventory_item_id NOT IN (SELECT id FROM photos255))
  UNION ALL
  (SELECT bi.branch_id,bi.inventory_item_id,bi.quantity_on_hand FROM public.branch_inventory bi
   WHERE bi.inventory_item_id NOT IN (SELECT id FROM photos255) EXCEPT SELECT * FROM other_balances255)),
 'restocking Photo Paper never changes other item balances');

-- The existing protected customer release and its partial-first algorithm
-- are not replaced by this migration.
CREATE FUNCTION pg_temp.ready_photo255(p_branch uuid,p_item uuid,p_coefficient numeric DEFAULT 0.1682) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid();oid uuid:=gen_random_uuid();code text;
BEGIN
 SELECT i.code INTO code FROM inventory_items i WHERE i.id=p_item;
 ALTER TABLE public.order_submissions DISABLE TRIGGER USER;ALTER TABLE public.orders DISABLE TRIGGER USER;ALTER TABLE public.payments DISABLE TRIGGER USER;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,subtotal_amount,total_amount,branch_locked_at)
 VALUES(sid,p_branch,'00000000-0000-4000-8000-000000255011','photo_print','registered','draft',1,1,1,now());
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
 VALUES(oid,'PHOTO255-'||oid,sid,p_branch,'00000000-0000-4000-8000-000000255011','photo_print','registered','ready_for_claiming','standard',1,1,'Photo Print',
 jsonb_build_object('photo_configuration',jsonb_build_object('sets_or_pieces',1),'inventory_usage',jsonb_build_object('is_provisional',true,'consumption_basis','per_package','inventory_item_id',p_item,'inventory_item_code',code,'quantity_per_unit',p_coefficient)),now(),now(),now());
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,p_branch,'cash','successful',1,'255:'||oid,now());
 INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test',repeat('e',64));
 ALTER TABLE public.order_submissions ENABLE TRIGGER USER;ALTER TABLE public.orders ENABLE TRIGGER USER;ALTER TABLE public.payments ENABLE TRIGGER USER;
 RETURN oid;
END $f$;


CREATE TEMP TABLE orders255 AS SELECT branch,item,pg_temp.ready_photo255(branch,item) id FROM receipts255;
GRANT SELECT ON orders255 TO authenticated;
SELECT pg_temp.signin255('00000000-0000-4000-8000-000000255012');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.release_photo_print_order(%L,''123456'',''pin_entry'')',id),
 'existing protected Photo release still succeeds after automatic restock verification') FROM orders255;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=o.branch AND inventory_item_id=o.item),149.8318::numeric,
 'unchanged fractional order deduction consumes exactly 0.1682 A4 sheet') FROM orders255 o;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,149.8318)->>'status','verified',
 'valid fractional automatic deduction retains Verified') FROM receipts255;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,149.8318)->>'whole_sheets','149',
 'fractional deduction opens exactly one whole sheet') FROM receipts255;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,149.8318)->>'partial_sheets','1',
 'existing partial-sheet mechanism reports one sheet in use') FROM receipts255;
SELECT is((swiftpress_inventory_packages.photo_presentation(branch,item,149.8318)->'groups'->1->>'remaining')::numeric,
 0.8318::numeric,'exact partial remainder is preserved internally') FROM receipts255;

SELECT pg_temp.signin255('00000000-0000-4000-8000-000000255010');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.restock_physical_inventory_unit(%L,%L,''sheet'',50,%L,''Restock after partial consumption'')',
 branch,item,third_request),'a further receipt leaves previously opened paper intact') FROM receipts255;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=r.branch AND inventory_item_id=r.item),199.8318::numeric,
 'new whole-sheet stock adds to fractional Base balance without rounding') FROM receipts255 r;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,199.8318)->>'status','verified',
 'a subsequent restock retains Verified with partial sheets in use') FROM receipts255;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,199.8318)->>'whole_sheets','199',
 '149 intact sheets plus 50 newly received intact sheets') FROM receipts255;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,199.8318)->>'partial_sheets','1',
 'the prior partial sheet is neither discarded nor converted into whole') FROM receipts255;
SELECT ok(swiftpress_inventory_packages.photo_count(
 swiftpress_inventory_packages.photo_presentation(branch,item,199.8318)->'groups',199.8318)->>'partial'='1',
 'all saved physical groups continue reconciling exactly to recorded stock') FROM receipts255;

-- No origin evidence: adding whole sheets to an already unverified, nonzero
-- fractional balance must never promote its unknown physical history.
UPDATE public.branch_inventory SET quantity_on_hand=7.5 WHERE branch_id IN (SELECT b2 FROM ctx255)
 AND inventory_item_id IN (SELECT id FROM photos255);
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,
 performed_by,idempotency_key,reason,metadata)
 SELECT c.b2,p.id,'system_adjustment',0,7.5,7.5,NULL,gen_random_uuid()::text,'Synthetic unresolved historical stock',
 '{"source":"synthetic_historical_photo_fixture"}'::jsonb FROM ctx255 c CROSS JOIN photos255 p;
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b2,p.id,7.5)->>'status','unresolved',
 'synthetic nonzero fractional opening has no physical evidence') FROM ctx255 c,photos255 p;
SELECT pg_temp.signin255('00000000-0000-4000-8000-000000255010');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.restock_physical_inventory_unit(%L,%L,''sheet'',20,%L,''Unknown existing stock plus 20 sheets'')',
 c.b2,p.id,gen_random_uuid()),'receipt still succeeds against unresolved nonzero stock') FROM ctx255 c,photos255 p;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b2,p.id,27.5)->>'status','unresolved',
 'valid receipt cannot automatically verify an unknown preexisting physical balance') FROM ctx255 c,photos255 p;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=c.b2 AND inventory_item_id=p.id),27.5::numeric,
 'unresolved stock still reflects the honest exact accounting balance') FROM ctx255 c,photos255 p;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=c.b1 AND inventory_item_id=p.id),199.8318::numeric,
 'the second branch has no effect on the first branch stock') FROM ctx255 c,photos255 p;

-- Unsupported adjustment remains unverified; only trusted restocks preserve status.
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.adjust_physical_inventory_unit(%L,%L,''sheet'',1,%L,''Existing manual adjustment safety'',''decrease'')',
 branch,item,gen_random_uuid()),'preexisting manual adjustment RPC remains available') FROM receipts255;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,198.8318)->>'status','unresolved',
 'manual adjustments still invalidate physical verification') FROM receipts255;
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),0::bigint,
 'no automatic restock or manual adjustment fabricates a physical count');
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_inventory_packages.photo_observe_ledger()','EXECUTE')
 AND NOT has_function_privilege('service_role','swiftpress_inventory_packages.photo_observe_ledger()','EXECUTE')
 AND NOT has_function_privilege('authenticated','swiftpress_inventory_packages.photo_presentation(uuid,uuid,numeric)','EXECUTE'),
 'private Photo functions retain their protected function permissions');
SELECT * FROM finish();
ROLLBACK;
