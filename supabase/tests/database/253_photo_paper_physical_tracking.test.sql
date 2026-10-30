-- Photo-paper physical evidence: synthetic fixtures, rollback only.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
DO $fixture$ BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles) OR EXISTS(SELECT 1 FROM public.branches)
 OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active)
 THEN RAISE EXCEPTION 'Test 253 requires the empty disposable prerequisite fixture'; END IF;
END $fixture$;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025301'||n)::uuid,'authenticated','authenticated','packages-'||n||'@example.invalid','',now(),
 CASE WHEN n IN (2,3) THEN jsonb_build_object('swiftpress_staff_invitation_generation',CASE WHEN n=2 THEN '00000000-0000-4000-8000-000000253112' ELSE '00000000-0000-4000-8000-000000253113' END) ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(0,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
('00000000-0000-4000-8000-000000253010','Package QA Super','super_admin',true),
('00000000-0000-4000-8000-000000253011','Package QA Customer','customer',true);
CREATE FUNCTION pg_temp.signin253(p_profile uuid) RETURNS text LANGUAGE sql AS $f$
 SELECT set_config('request.jwt.claim.sub',p_profile::text,true);
 SELECT set_config('request.jwt.claims',jsonb_build_object('sub',p_profile,'role','authenticated','session_id','00000000-0000-4000-8000-000000253212',
 'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id=p_profile))::text,true)
$f$;
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253010');
CREATE TEMP TABLE ctx253(b1 uuid,b2 uuid,paper uuid,tarp uuid);
GRANT SELECT,INSERT ON ctx253 TO authenticated;
GRANT SELECT ON ctx253 TO service_role;
SET LOCAL ROLE authenticated;
INSERT INTO ctx253(b1,b2) SELECT
 public.create_branch_with_invited_admin('Package QA source','Synthetic','00000000-0000-4000-8000-000000253012','Package Source','00000000-0000-4000-8000-000000253112'),
 public.create_branch_with_invited_admin('Package QA destination','Synthetic','00000000-0000-4000-8000-000000253013','Package Destination','00000000-0000-4000-8000-000000253113');
RESET ROLE;
UPDATE ctx253 SET paper=(SELECT id FROM inventory_items WHERE code='a4_bond_paper'),tarp=(SELECT id FROM inventory_items WHERE code='tarpaulin_black_ink');
CREATE FUNCTION pg_temp.onboard253(p_profile uuid,p_branch uuid,p_generation uuid) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000253211','accepted');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000253211','setup');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000253211','signout');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000253212','login');
END $f$;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.onboard253('00000000-0000-4000-8000-000000253012',b1,'00000000-0000-4000-8000-000000253112'),pg_temp.onboard253('00000000-0000-4000-8000-000000253013',b2,'00000000-0000-4000-8000-000000253113') FROM ctx253;
RESET ROLE;
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253010');
CREATE TEMP TABLE photos253 AS SELECT id,code FROM inventory_items WHERE code IN ('a4_glossy_photo_paper','a4_matte_photo_paper');
GRANT SELECT ON photos253 TO authenticated;
SELECT is((SELECT count(*) FROM photos253),2::bigint,'only the two approved photo identities exist');
SELECT is((SELECT count(*) FROM inventory_items WHERE swiftpress_inventory_packages.photo_supports(id)),2::bigint,'photo support does not expand any other identity');
SELECT is((SELECT count(*) FROM inventory_items WHERE swiftpress_inventory_packages.supports(id)),15::bigint,'original fifteen-item eligibility is unchanged');
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b1,p.id,0)->>'whole_sheets','0','existing branches have empty, never fabricated, zero evidence') FROM ctx253 c,photos253 p;
-- Synthetic historical fractional openings: append a System movement under the
-- established provenance contract. This is a fixture, not a new stock workflow.
UPDATE branch_inventory SET quantity_on_hand=99.8332 WHERE branch_id IN (SELECT b1 FROM ctx253 UNION ALL SELECT b2 FROM ctx253) AND inventory_item_id IN (SELECT id FROM photos253);
INSERT INTO inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
 SELECT bi.branch_id,bi.inventory_item_id,'system_adjustment',0,99.8332,99.8332,NULL,'253:opening:'||bi.branch_id||':'||bi.inventory_item_id,'Synthetic historical opening','{"source":"synthetic_photo_opening"}'
 FROM branch_inventory bi WHERE bi.branch_id IN (SELECT b1 FROM ctx253 UNION ALL SELECT b2 FROM ctx253) AND bi.inventory_item_id IN (SELECT id FROM photos253);
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b1,p.id,99.8332)->>'status','unresolved','fractional history is never inferred as physical sheets') FROM ctx253 c,photos253 p;
CREATE TEMP TABLE state253 AS SELECT c.b1 branch,p.id item,s.version,gen_random_uuid() request,
 '[{"unit":"pack","capacity":50,"count":1,"remaining":50,"unopened":true,"whole":50,"partial_count":0},{"unit":"pack","capacity":100,"count":1,"remaining":49.8332,"unopened":false,"whole":49,"partial_count":2}]'::jsonb groups
 FROM ctx253 c,photos253 p JOIN swiftpress_inventory_packages.photo_scopes s ON s.item_id=p.id WHERE s.branch_id=c.b1;
GRANT SELECT ON state253 TO authenticated;
CREATE TEMP TABLE balances253 AS SELECT branch_id,inventory_item_id,quantity_on_hand FROM branch_inventory;
CREATE TEMP TABLE ledger253 AS TABLE inventory_transactions;
CREATE TEMP TABLE identities253 AS SELECT id,to_jsonb(u) value FROM auth.users u;
CREATE TEMP TABLE assignments253 AS SELECT id,branch_id,role,is_active,staff_replaced_at FROM profiles;
CREATE TEMP TABLE events253 AS SELECT count(*) n FROM realtime.messages;
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,99.8332,%s,%L,''Synthetic physically counted photo paper'',%L)',branch,item,version,groups,request),'Super Admin verifies original fifty/hundred-sheet packs and two separately counted partial sheets') FROM state253;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->>'whole_sheets','99','whole sheets come from physical evidence, not floor(balance)') FROM state253;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->>'partial_sheets','2','two partial sheets are not the single decimal remainder') FROM state253;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->'groups',groups,'different original pack capacities are retained exactly') FROM state253;
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),2::bigint,'one immutable reconciliation per actual new request');
SELECT is((SELECT count(*) FROM realtime.messages)-(SELECT n FROM events253),4::bigint,'two successful counts each invalidate only branch and Super channels');
SELECT is((SELECT count(*) FROM realtime.messages m,state253 s WHERE m.payload->>'event_id'=s.request::text AND m.topic='swiftpress:branch:'||s.branch),2::bigint,'each affected branch receives its own private invalidation');
SELECT ok(NOT EXISTS(SELECT 1 FROM realtime.messages m,state253 s,ctx253 c WHERE m.payload->>'event_id'=s.request::text AND m.topic='swiftpress:branch:'||c.b2),'no invalidation leaks into the other branch');
SET LOCAL ROLE authenticated;
SELECT is(public.reconcile_inventory_packages(branch,item,99.8332,version,groups,'Synthetic physically counted photo paper',request)->>'already_applied','true','exact immutable retry is acknowledged') FROM state253;
SELECT throws_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,99.8332,%s,%L,''Changed evidence'',%L)',branch,item,version,groups,request),'23505',NULL,'conflicting evidence cannot reuse the historical request') FROM state253;
SELECT throws_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,99.8332,%s,%L,''Stale evidence'',%L)',branch,item,version,groups,gen_random_uuid()),'PT409',NULL,'stale expected version cannot verify stock') FROM state253;
RESET ROLE;
SELECT is((SELECT count(*) FROM realtime.messages)-(SELECT n FROM events253),4::bigint,'idempotent and rejected requests cause no duplicate broadcasts');
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),2::bigint,'retries create no duplicate immutable records');
SELECT ok(NOT EXISTS((SELECT * FROM balances253 EXCEPT SELECT branch_id,inventory_item_id,quantity_on_hand FROM branch_inventory) UNION ALL (SELECT branch_id,inventory_item_id,quantity_on_hand FROM branch_inventory EXCEPT SELECT * FROM balances253)),'physical verification never changes Base stock');
SELECT is((SELECT count(*) FROM inventory_transactions),(SELECT count(*) FROM ledger253),'physical verification never appends ledger deductions');
SELECT ok(NOT EXISTS(SELECT 1 FROM ledger253 old JOIN inventory_transactions t ON t.id=old.id WHERE to_jsonb(old)<>to_jsonb(t)),'original ledger rows remain byte-for-byte intact');
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b2,p.id,99.8332)->>'status','unresolved','the other branch cannot inherit verified evidence') FROM ctx253 c,photos253 p;
-- Invalid evidence is rejected atomically; no version, count or event advances.
SELECT throws_ok($$SELECT swiftpress_inventory_packages.photo_count('[{"unit":"pack","capacity":100,"count":1,"remaining":99.8332,"unopened":false,"whole":99.8332,"partial_count":0}]',99.8332)$$,'22023',NULL,'fractional whole-sheet evidence is rejected');
SELECT throws_ok($$SELECT swiftpress_inventory_packages.photo_count('[{"unit":"sheet","capacity":1,"count":1,"remaining":0.8332,"unopened":false,"whole":0,"partial_count":0}]',0.8332)$$,'22023',NULL,'fractional contents without a counted partial sheet are rejected');
SELECT throws_ok($$SELECT swiftpress_inventory_packages.photo_count('[{"unit":"ream","capacity":100,"count":1,"remaining":100,"unopened":true,"whole":100,"partial_count":0}]',100)$$,'22023',NULL,'photo paper does not acquire an invented ream conversion');
SELECT is(swiftpress_inventory_packages.photo_count('[{"unit":"sheet","capacity":1,"count":4,"remaining":1,"unopened":true,"whole":1,"partial_count":0},{"unit":"sheet","capacity":1,"count":3,"remaining":1.5954,"unopened":false,"whole":0,"partial_count":3}]',5.5954)->>'partial','3','loose whole and actual counted partial sheets conserve exact accounting contents');
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,97.5954)->>'status','unresolved','a balance inconsistent with evidence fails closed') FROM state253;
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,99.8332,%s,%L,''Invalid new count'',%L)',branch,item,version+1,
 jsonb_set(groups,'{1,partial_count}','0'),gen_random_uuid()),'22023',NULL,'protected RPC rejects missing actual partial-sheet evidence atomically') FROM state253;
RESET ROLE;
SELECT is((SELECT s.version FROM swiftpress_inventory_packages.photo_scopes s WHERE s.branch_id=x.branch AND s.item_id=x.item),version+1,'rejected count cannot advance the tracking version') FROM state253 x;
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),2::bigint,'invalid new counts leave immutable history unchanged');
SELECT is((SELECT count(*) FROM realtime.messages)-(SELECT n FROM events253),4::bigint,'invalid new counts emit no private invalidations');
-- Existing stock operations carry no actual sheet-allocation evidence.
SET LOCAL ROLE authenticated;
SELECT public.adjust_physical_inventory_unit(branch,item,'sheet',1,gen_random_uuid(),'Synthetic physical count invalidation','decrease') FROM state253;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,98.8332)->>'status','unresolved','manual adjustment invalidates instead of fabricating a sheet allocation') FROM state253;
SELECT is((SELECT s.version FROM swiftpress_inventory_packages.photo_scopes s WHERE s.branch_id=x.branch AND s.item_id=x.item),version+2,'one legitimate movement advances physical tracking once') FROM state253 x;
SET LOCAL ROLE authenticated;
SELECT is(public.reconcile_inventory_packages(branch,item,99.8332,version,groups,'Synthetic physically counted photo paper',request)->>'already_applied','true','historical replay after stock changes acknowledges only immutable history') FROM state253;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,98.8332)->>'status','unresolved','historical acknowledgment never re-verifies changed stock') FROM state253;
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253012');
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,98.8332,%s,%L,''Unauthorized count'',%L)',branch,item,version+2,groups,gen_random_uuid()),'42501',NULL,'Branch Admin has no physical verification authority') FROM state253;
SELECT throws_ok(format('SELECT public.restock_physical_inventory_unit(%L,%L,''sheet'',1,%L,''Unauthorized stock'')',branch,item,gen_random_uuid()),'42501',NULL,'Branch Admin cannot restock photo paper') FROM state253;
SELECT ok(public.get_branch_inventory() IS NOT NULL,'Branch Admin retains its authenticated protected inventory read');
RESET ROLE;
SELECT ok(NOT has_schema_privilege('authenticated','swiftpress_inventory_packages','USAGE') AND NOT has_schema_privilege('service_role','swiftpress_inventory_packages','USAGE'),'new physical evidence stays private');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_proc p WHERE pronamespace='swiftpress_inventory_packages'::regnamespace AND proname LIKE 'photo_%' AND (pg_get_userbyid(proowner)<>'swiftpress_super_admin_inventory_owner' OR proconfig IS DISTINCT FROM ARRAY['search_path=pg_catalog'] OR has_function_privilege('authenticated',p.oid,'EXECUTE') OR has_function_privilege('service_role',p.oid,'EXECUTE'))),'photo helpers preserve NOLOGIN owner, fixed search path and narrow grants');
SELECT ok((SELECT relrowsecurity AND pg_get_userbyid(relowner)='swiftpress_super_admin_inventory_owner' FROM pg_class WHERE oid='swiftpress_inventory_packages.photo_scopes'::regclass),'private photo scope is owner-protected with RLS');
SELECT ok(NOT EXISTS(SELECT 1 FROM identities253 old JOIN auth.users u ON old.id=u.id WHERE old.value<>to_jsonb(u)),'Auth identities remain unchanged');
SELECT ok(NOT EXISTS((SELECT * FROM assignments253 EXCEPT SELECT id,branch_id,role,is_active,staff_replaced_at FROM profiles) UNION ALL (SELECT id,branch_id,role,is_active,staff_replaced_at FROM profiles EXCEPT SELECT * FROM assignments253)),'branch assignments and staff roles remain unchanged');
SELECT is((SELECT count(*) FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),43::bigint,'no new public application tables');
-- Exercise the actual unchanged protected Photo release with a synthetic Ready
-- order. Only fixture construction bypasses draft lifecycle triggers.
CREATE FUNCTION pg_temp.ready_photo253(p_branch uuid,p_item uuid,p_coefficient numeric DEFAULT 0.2) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid();oid uuid:=gen_random_uuid();code text;
BEGIN
 SELECT i.code INTO code FROM inventory_items i WHERE i.id=p_item;
 ALTER TABLE public.order_submissions DISABLE TRIGGER USER;ALTER TABLE public.orders DISABLE TRIGGER USER;ALTER TABLE public.payments DISABLE TRIGGER USER;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,subtotal_amount,total_amount,branch_locked_at)
 VALUES(sid,p_branch,'00000000-0000-4000-8000-000000253011','photo_print','registered','draft',1,1,1,now());
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
 VALUES(oid,'PHOTO253-'||oid,sid,p_branch,'00000000-0000-4000-8000-000000253011','photo_print','registered','ready_for_claiming','standard',1,1,'Photo Print',
 jsonb_build_object('photo_configuration',jsonb_build_object('sets_or_pieces',1),'inventory_usage',jsonb_build_object('is_provisional',true,'consumption_basis','per_package','inventory_item_id',p_item,'inventory_item_code',code,'quantity_per_unit',p_coefficient)),now(),now(),now());
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,p_branch,'cash','successful',1,'253:'||oid,now());
 INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test',repeat('e',64));
 ALTER TABLE public.order_submissions ENABLE TRIGGER USER;ALTER TABLE public.orders ENABLE TRIGGER USER;ALTER TABLE public.payments ENABLE TRIGGER USER;
 RETURN oid;
END $f$;
CREATE TEMP TABLE orders253 AS SELECT branch,item,pg_temp.ready_photo253(branch,item) id FROM state253;
GRANT SELECT ON orders253 TO authenticated;
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253010');
SET LOCAL ROLE authenticated;
SELECT public.reconcile_inventory_packages(branch,item,98.8332,version+2,
 '[{"unit":"pack","capacity":50,"count":1,"remaining":50,"unopened":true,"whole":50,"partial_count":0},{"unit":"pack","capacity":100,"count":1,"remaining":48.8332,"unopened":false,"whole":48,"partial_count":1}]',
 'Synthetic physical recount before protected release',gen_random_uuid()) FROM state253;
RESET ROLE;
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253012');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.release_photo_print_order(%L,''123456'',''pin_entry'')',id),'unchanged Photo release consumes its locked provisional coefficient') FROM orders253;
SELECT throws_ok(format('SELECT public.release_photo_print_order(%L,''123456'',''pin_entry'')',id),'55000',NULL,'repeat release cannot consume stock twice') FROM orders253;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=o.branch AND inventory_item_id=o.item),98.6332::numeric,'actual Photo release preserves exact four-decimal accounting') FROM orders253 o;
SELECT is((SELECT count(*) FROM inventory_transactions WHERE order_id=o.id),1::bigint,'one release produces one original ledger deduction') FROM orders253 o;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,98.6332)->>'status','verified','approved partial-first model maintains determinate current counts') FROM orders253;
SELECT is((SELECT s.last_transaction_id FROM swiftpress_inventory_packages.photo_scopes s WHERE s.branch_id=o.branch AND s.item_id=o.item),(SELECT id FROM inventory_transactions WHERE order_id=o.id),'modeled tracking retains its exact movement association') FROM orders253 o;
-- Existing MR-04 transfer remains atomic and invalidates both physical scopes.
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253013');
SET LOCAL ROLE authenticated;
SELECT public.request_interbranch_stock(c.b1,p.id,'sheet',1,'00000000-0000-4000-8000-000000253104','Synthetic photo transfer') FROM ctx253 c,photos253 p WHERE p.code='a4_glossy_photo_paper';
RESET ROLE;
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253012');
SET LOCAL ROLE authenticated;
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000253104','approve',1,'00000000-0000-4000-8000-000000253105',NULL);
SELECT public.decide_interbranch_stock('00000000-0000-4000-8000-000000253104','approve',1,'00000000-0000-4000-8000-000000253105',NULL);
RESET ROLE;
SELECT is((SELECT count(*) FROM inventory_transactions WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000253104'),2::bigint,'transfer replay preserves exactly one dispatch and one receipt');
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b2,p.id,100.8332)->>'status','unresolved','transfer receipt without allocation evidence stays unverified') FROM ctx253 c,photos253 p WHERE p.code='a4_glossy_photo_paper';
-- Future branch initialization is the existing protected workflow, not a new
-- package-specific branch hook. No physical packages are manufactured at zero.
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-4000-8000-000000253014','authenticated','authenticated','future253@example.invalid','','{}','{}',now(),now());
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253010');
CREATE TEMP TABLE future253(branch uuid);GRANT SELECT,INSERT ON future253 TO authenticated;
SET LOCAL ROLE authenticated;
INSERT INTO future253 SELECT public.create_branch_with_invited_admin('Photo future branch','Synthetic','00000000-0000-4000-8000-000000253014','Photo Future','00000000-0000-4000-8000-000000253114');
RESET ROLE;
SELECT is((SELECT count(*) FROM branch_inventory WHERE branch_id=f.branch AND inventory_item_id IN (SELECT id FROM photos253)),2::bigint,'future branch inherits both photo identities independently') FROM future253 f;
SELECT is(swiftpress_inventory_packages.photo_presentation(f.branch,p.id,0)->>'whole_sheets','0','future branch starts with empty photo evidence') FROM future253 f,photos253 p;
-- Continuation: real protected consecutive orders, with explicit model results.
CREATE FUNCTION pg_temp.model253(p_groups jsonb,p_balance numeric,p_steps numeric[],p_results jsonb) RETURNS SETOF text LANGUAGE plpgsql AS $f$
DECLARE branch uuid;item uuid;request uuid:=gen_random_uuid();initial_version bigint;initial_evidence jsonb;
 before_quantity numeric;model_order uuid;result jsonb;step integer:=0;amount numeric;ledger_count bigint;event_count bigint;
BEGIN
 SELECT c.b1,p.id INTO branch,item FROM ctx253 c,photos253 p WHERE p.code='a4_glossy_photo_paper';
 SELECT quantity_on_hand INTO before_quantity FROM branch_inventory WHERE branch_id=branch AND inventory_item_id=item;
 IF before_quantity<>p_balance THEN
  UPDATE branch_inventory SET quantity_on_hand=p_balance WHERE branch_id=branch AND inventory_item_id=item;
  INSERT INTO inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
  VALUES(branch,item,'system_adjustment',before_quantity,p_balance-before_quantity,p_balance,NULL,'253:model:'||request,'Synthetic model opening','{"source":"synthetic_model_fixture"}');
 END IF;
 SELECT version INTO initial_version FROM swiftpress_inventory_packages.photo_scopes WHERE branch_id=branch AND item_id=item;
 PERFORM pg_temp.signin253('00000000-0000-4000-8000-000000253010');
 SELECT count(*) INTO ledger_count FROM inventory_transactions;
 PERFORM public.reconcile_inventory_packages(branch,item,p_balance,initial_version,p_groups,'Synthetic partial-first initial evidence',request);
 SELECT to_jsonb(r) INTO initial_evidence FROM swiftpress_inventory_packages.reconciliations r WHERE id=request;
 RETURN NEXT is((SELECT count(*) FROM inventory_transactions),ledger_count,'initial count creates no stock movement');
 FOREACH amount IN ARRAY p_steps LOOP
  model_order:=pg_temp.ready_photo253(branch,item,amount);
  PERFORM pg_temp.signin253('00000000-0000-4000-8000-000000253012');
  SET LOCAL ROLE authenticated;
  PERFORM public.release_photo_print_order(model_order,'123456','pin_entry');
  RESET ROLE;
  result:=swiftpress_inventory_packages.photo_presentation(branch,item,(SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=branch AND inventory_item_id=item));
  RETURN NEXT is(jsonb_build_array(result->'whole_sheets',result->'partial_sheets',result->'status'),p_results->step,'partial-first current whole/partial/status matches the approved model');
  p_balance:=p_balance-amount;
  RETURN NEXT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=branch AND inventory_item_id=item),p_balance,'exact four-decimal Base balance is conserved');
  RETURN NEXT is((SELECT count(*) FROM inventory_transactions WHERE inventory_transactions.order_id=model_order),1::bigint,'one actual order release creates one deduction');
  RETURN NEXT is((result->>'version')::bigint,initial_version+step+2,'one release advances current tracking exactly once');
  SELECT count(*) INTO event_count FROM realtime.messages;
  SET LOCAL ROLE authenticated;
  RETURN NEXT throws_ok(format('SELECT public.release_photo_print_order(%L,''123456'',''pin_entry'')',model_order),'55000',NULL,'replayed release cannot deduct twice');
  RESET ROLE;
  RETURN NEXT is((SELECT count(*) FROM realtime.messages),event_count,'replayed release creates no duplicate broadcasts');
  PERFORM pg_temp.signin253('00000000-0000-4000-8000-000000253010');
  RETURN NEXT is(public.reconcile_inventory_packages(branch,item,(initial_evidence->'payload'->>'balance')::numeric,initial_version,p_groups,'Synthetic partial-first initial evidence',request)->>'already_applied','true','historical initial count is acknowledged without resetting derived state');
  RETURN NEXT is((SELECT to_jsonb(r) FROM swiftpress_inventory_packages.reconciliations r WHERE id=request),initial_evidence,'immutable initial evidence and original capacities remain unchanged');
  RETURN NEXT throws_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,%s,%s,%L,''Stale competing count'',%L)',branch,item,p_balance,initial_version,p_groups,gen_random_uuid()),'PT409',NULL,'stale competing reconciliation cannot overwrite current modeled state');
  step:=step+1;
 END LOOP;
END $f$;
SELECT * FROM pg_temp.model253('[{"unit":"pack","capacity":100,"count":1,"remaining":99.8332,"unopened":false,"whole":99,"partial_count":1}]',99.8332,
 ARRAY[0.4448,0.5000,0.8884], '[[99,1,"verified"],[98,1,"verified"],[98,0,"verified"]]');
SELECT * FROM pg_temp.model253('[{"unit":"pack","capacity":100,"count":1,"remaining":99.3884,"unopened":false,"whole":99,"partial_count":1}]',99.3884,
 ARRAY[0.3884], '[[99,0,"verified"]]');
SELECT * FROM pg_temp.model253('[{"unit":"pack","capacity":50,"count":2,"remaining":50,"unopened":true,"whole":50,"partial_count":0}]',100,
 ARRAY[0.2,2.25,3.55], '[[99,1,"verified"],[97,1,"verified"],[94,0,"verified"]]');
SELECT * FROM pg_temp.model253('[{"unit":"sheet","capacity":1,"count":4,"remaining":1,"unopened":true,"whole":1,"partial_count":0},{"unit":"sheet","capacity":1,"count":3,"remaining":1.5954,"unopened":false,"whole":0,"partial_count":3}]',5.5954,
 ARRAY[1.5954,2.25], '[[4,0,"verified"],[1,1,"verified"]]');
SELECT * FROM pg_temp.model253('[{"unit":"sheet","capacity":1,"count":4,"remaining":1,"unopened":true,"whole":1,"partial_count":0},{"unit":"sheet","capacity":1,"count":3,"remaining":1.5954,"unopened":false,"whole":0,"partial_count":3}]',5.5954,
 ARRAY[0.2,0.3], '[[null,null,"unresolved"],[null,null,"unresolved"]]');
SELECT * FROM pg_temp.model253('[{"unit":"sheet","capacity":1,"count":4,"remaining":1,"unopened":true,"whole":1,"partial_count":0},{"unit":"sheet","capacity":1,"count":1,"remaining":0.4,"unopened":false,"whole":0,"partial_count":1},{"unit":"sheet","capacity":1,"count":1,"remaining":0.6,"unopened":false,"whole":0,"partial_count":1}]',5,
 ARRAY[0.5,0.5,4], '[[4,1,"verified"],[4,0,"verified"],[0,0,"verified"]]');
SELECT * FROM pg_temp.model253((SELECT jsonb_agg('{"unit":"pack","capacity":50,"count":2,"remaining":50,"unopened":true,"whole":50,"partial_count":0}'::jsonb) FROM generate_series(1,100)),10000,
 ARRAY[0.2], '[[9999,1,"verified"]]');
SELECT is(jsonb_array_length(s.current_groups),101,'current derived pack split fits without losing any original capacity') FROM swiftpress_inventory_packages.photo_scopes s,ctx253 c,photos253 p WHERE s.branch_id=c.b1 AND s.item_id=p.id AND p.code='a4_glossy_photo_paper';
SELECT throws_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,9999.8,%s,%L,''Oversized new submission'',%L)',c.b1,p.id,s.version,
 (SELECT jsonb_agg('{"unit":"sheet","capacity":1,"count":1,"remaining":1,"unopened":true,"whole":1,"partial_count":0}'::jsonb) FROM generate_series(1,101)),gen_random_uuid()),'22023','At most 100 package groups are supported','new submissions retain the original strict 100-group limit')
 FROM ctx253 c,photos253 p,swiftpress_inventory_packages.photo_scopes s WHERE s.branch_id=c.b1 AND s.item_id=p.id AND p.code='a4_glossy_photo_paper';
-- A failure after ledger observation must roll back current state together with
-- the one existing stock deduction, events and order-release business effects.
CREATE TEMP TABLE rollback253 AS SELECT c.b1 branch,p.id item,pg_temp.ready_photo253(c.b1,p.id) order_id,
 to_jsonb(s) scope,bi.quantity_on_hand balance,(SELECT count(*) FROM inventory_transactions) ledger_count,
 (SELECT count(*) FROM realtime.messages) event_count,(SELECT count(*) FROM swiftpress_inventory_packages.reconciliations) evidence_count
 FROM ctx253 c,photos253 p,swiftpress_inventory_packages.photo_scopes s,branch_inventory bi
 WHERE s.branch_id=c.b1 AND s.item_id=p.id AND p.code='a4_glossy_photo_paper' AND bi.branch_id=c.b1 AND bi.inventory_item_id=p.id;
CREATE FUNCTION pg_temp.fail_after_photo253() RETURNS trigger LANGUAGE plpgsql AS $f$
BEGIN RAISE EXCEPTION 'Synthetic failure after photo observation' USING ERRCODE='PT409'; END $f$;
CREATE TRIGGER synthetic_photo_failure253 BEFORE UPDATE ON public.orders FOR EACH ROW WHEN (NEW.status='completed') EXECUTE FUNCTION pg_temp.fail_after_photo253();
SELECT pg_temp.signin253('00000000-0000-4000-8000-000000253012');
SELECT throws_ok(format('SELECT public.release_photo_print_order(%L,''123456'',''pin_entry'')',order_id),'PT409','Synthetic failure after photo observation','late release failure rolls back the observer transaction') FROM rollback253;
DROP TRIGGER synthetic_photo_failure253 ON public.orders;
SELECT is((SELECT to_jsonb(s) FROM swiftpress_inventory_packages.photo_scopes s WHERE s.branch_id=r.branch AND s.item_id=r.item),r.scope,'failed release preserves the complete prior derived state and version') FROM rollback253 r;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=r.branch AND inventory_item_id=r.item),r.balance,'failed release preserves exact Base balance') FROM rollback253 r;
SELECT is((SELECT count(*) FROM inventory_transactions),ledger_count,'failed release retains no ledger movement') FROM rollback253;
SELECT is((SELECT count(*) FROM realtime.messages),event_count,'failed release retains no broadcast effect') FROM rollback253;
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations),evidence_count,'failed release cannot change immutable initial evidence') FROM rollback253;
SELECT * FROM finish();
ROLLBACK;
