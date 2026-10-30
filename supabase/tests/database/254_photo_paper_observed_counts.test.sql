-- Photo-paper physical evidence: synthetic fixtures, rollback only.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT no_plan();
DO $fixture$ BEGIN
 IF EXISTS(SELECT 1 FROM public.profiles) OR EXISTS(SELECT 1 FROM public.branches)
 OR EXISTS(SELECT 1 FROM public.inventory_items WHERE code IN ('black_ink','cyan_ink','magenta_ink','yellow_ink','tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink') AND is_active)
 THEN RAISE EXCEPTION 'Test 254 requires the empty disposable prerequisite fixture'; END IF;
END $fixture$;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('00000000-0000-4000-8000-00000025401'||n)::uuid,'authenticated','authenticated','packages-'||n||'@example.invalid','',now(),
 CASE WHEN n IN (2,3) THEN jsonb_build_object('swiftpress_staff_invitation_generation',CASE WHEN n=2 THEN '00000000-0000-4000-8000-000000254112' ELSE '00000000-0000-4000-8000-000000254113' END) ELSE '{}'::jsonb END,'{}',now(),now() FROM generate_series(0,3)n;
INSERT INTO public.profiles(id,full_name,role,is_active) VALUES
('00000000-0000-4000-8000-000000254010','Package QA Super','super_admin',true),
('00000000-0000-4000-8000-000000254011','Package QA Customer','customer',true);
CREATE FUNCTION pg_temp.signin254(p_profile uuid) RETURNS text LANGUAGE sql AS $f$
 SELECT set_config('request.jwt.claim.sub',p_profile::text,true);
 SELECT set_config('request.jwt.claims',jsonb_build_object('sub',p_profile,'role','authenticated','session_id','00000000-0000-4000-8000-000000254212',
 'app_metadata',(SELECT raw_app_meta_data FROM auth.users WHERE id=p_profile))::text,true)
$f$;
SELECT pg_temp.signin254('00000000-0000-4000-8000-000000254010');
CREATE TEMP TABLE ctx254(b1 uuid,b2 uuid,paper uuid,tarp uuid);
GRANT SELECT,INSERT ON ctx254 TO authenticated;
GRANT SELECT ON ctx254 TO service_role;
SET LOCAL ROLE authenticated;
INSERT INTO ctx254(b1,b2) SELECT
 public.create_branch_with_invited_admin('Package QA source','Synthetic','00000000-0000-4000-8000-000000254012','Package Source','00000000-0000-4000-8000-000000254112'),
 public.create_branch_with_invited_admin('Package QA destination','Synthetic','00000000-0000-4000-8000-000000254013','Package Destination','00000000-0000-4000-8000-000000254113');
RESET ROLE;
UPDATE ctx254 SET paper=(SELECT id FROM inventory_items WHERE code='a4_bond_paper'),tarp=(SELECT id FROM inventory_items WHERE code='tarpaulin_black_ink');
CREATE FUNCTION pg_temp.onboard254(p_profile uuid,p_branch uuid,p_generation uuid) RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000254211','accepted');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000254211','setup');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000254211','signout');
 PERFORM public.swiftpress_record_staff_onboarding(p_profile,p_branch,p_generation,'00000000-0000-4000-8000-000000254212','login');
END $f$;
SELECT set_config('request.jwt.claims','{"role":"service_role"}',true);
SET LOCAL ROLE service_role;
SELECT pg_temp.onboard254('00000000-0000-4000-8000-000000254012',b1,'00000000-0000-4000-8000-000000254112'),pg_temp.onboard254('00000000-0000-4000-8000-000000254013',b2,'00000000-0000-4000-8000-000000254113') FROM ctx254;
RESET ROLE;
SELECT pg_temp.signin254('00000000-0000-4000-8000-000000254010');
CREATE TEMP TABLE photos254 AS SELECT id,code FROM inventory_items WHERE code IN ('a4_glossy_photo_paper','a4_matte_photo_paper');
GRANT SELECT ON photos254 TO authenticated;
SELECT is((SELECT count(*) FROM photos254),2::bigint,'only the two approved photo identities exist');
SELECT is((SELECT count(*) FROM inventory_items WHERE swiftpress_inventory_packages.photo_supports(id)),2::bigint,'photo support does not expand any other identity');
SELECT is((SELECT count(*) FROM inventory_items WHERE swiftpress_inventory_packages.supports(id)),15::bigint,'original fifteen-item eligibility is unchanged');
SELECT is(swiftpress_inventory_packages.photo_presentation(c.b1,p.id,0)->>'whole_sheets','0','existing branches have empty, never fabricated, zero evidence') FROM ctx254 c,photos254 p;
-- Synthetic historical fractional openings: append a System movement under the
-- established provenance contract. This is a fixture, not a new stock workflow.
UPDATE branch_inventory SET quantity_on_hand=99.8332 WHERE branch_id IN (SELECT b1 FROM ctx254 UNION ALL SELECT b2 FROM ctx254) AND inventory_item_id IN (SELECT id FROM photos254);
INSERT INTO inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
 SELECT bi.branch_id,bi.inventory_item_id,'system_adjustment',0,99.8332,99.8332,NULL,'254:opening:'||bi.branch_id||':'||bi.inventory_item_id,'Synthetic historical opening','{"source":"synthetic_photo_opening"}'
 FROM branch_inventory bi WHERE bi.branch_id IN (SELECT b1 FROM ctx254 UNION ALL SELECT b2 FROM ctx254) AND bi.inventory_item_id IN (SELECT id FROM photos254);

CREATE TEMP TABLE state254 AS SELECT c.b1 branch,p.id item,s.version,gen_random_uuid() legacy_request,gen_random_uuid() request,
 '[{"unit":"sheet","capacity":1,"count":99,"remaining":1,"unopened":true,"whole":1,"partial_count":0},{"unit":"sheet","capacity":1,"count":1,"remaining":0.8332,"unopened":false,"whole":0,"partial_count":1}]'::jsonb exact_groups,
 '[{"unit":"sheet","capacity":1,"count":99,"unopened":true,"whole":1,"partial_count":0},{"unit":"sheet","capacity":1,"count":1,"unopened":false,"whole":0,"partial_count":1}]'::jsonb counts
 FROM ctx254 c,photos254 p JOIN swiftpress_inventory_packages.photo_scopes s ON s.item_id=p.id WHERE s.branch_id=c.b1;
GRANT SELECT ON state254 TO authenticated;
CREATE TEMP TABLE balances254 AS TABLE branch_inventory;
CREATE TEMP TABLE ledger254 AS TABLE inventory_transactions;
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.reconcile_inventory_packages(%L,%L,99.8332,%s,%L,''Historical exact evidence'',%L)',branch,item,version,exact_groups,legacy_request),'legacy measured evidence still verifies') FROM state254;
RESET ROLE;
CREATE TEMP TABLE history254 AS TABLE swiftpress_inventory_packages.reconciliations;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->>'status','verified','existing exact evidence remains valid') FROM state254;
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.record_photo_paper_count(%L,%L,99.8332,%s,%L,''Observed counts without area measurement'',%L)',branch,item,version+1,counts,request),'99 whole plus one partial is saved without 0.8332 input') FROM state254;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->>'status','unresolved','unknown area is never promoted to verified') FROM state254;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->'observation'->'groups',counts,'actual counts persist without a remaining field') FROM state254;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->'groups','null'::jsonb,'no exact remaining area is fabricated') FROM state254;
SELECT is((SELECT count(*) FROM inventory_transactions),(SELECT count(*) FROM ledger254),'recording counts never appends stock movements');
SELECT ok(NOT EXISTS((SELECT * FROM balances254 EXCEPT SELECT * FROM branch_inventory) UNION ALL (SELECT * FROM branch_inventory EXCEPT SELECT * FROM balances254)),'recorded stock stays unchanged');
SELECT ok(NOT EXISTS(SELECT 1 FROM history254 h JOIN swiftpress_inventory_packages.reconciliations r ON r.id=h.id WHERE to_jsonb(h)<>to_jsonb(r)),'historical exact records remain byte-for-byte unchanged');
CREATE TEMP TABLE events254 AS SELECT count(*) n FROM realtime.messages;
SET LOCAL ROLE authenticated;
SELECT is(public.record_photo_paper_count(branch,item,99.8332,version+1,counts,'Observed counts without area measurement',request)->>'already_applied','true','identical observation retry is acknowledged') FROM state254;
SELECT is(public.reconcile_inventory_packages(branch,item,99.8332,version,exact_groups,'Historical exact evidence',legacy_request)->>'already_applied','true','legacy historical retry still works') FROM state254;
SELECT throws_ok(format('SELECT public.record_photo_paper_count(%L,%L,99.8332,%s,%L,''Changed evidence'',%L)',branch,item,version+1,counts,request),'23505',NULL,'changed count cannot reuse request') FROM state254;
SELECT throws_ok(format('SELECT public.record_photo_paper_count(%L,%L,99.8332,%s,%L,''Stale version'',%L)',branch,item,version+1,counts,gen_random_uuid()),'PT409',NULL,'concurrent stale count cannot overwrite observation') FROM state254;
SELECT throws_ok(format('SELECT public.record_photo_paper_count(%L,%L,99,%s,%L,''Stale balance'',%L)',branch,item,version+2,counts,gen_random_uuid()),'PT409',NULL,'changed inventory balance fails atomically') FROM state254;
RESET ROLE;
SELECT is((SELECT count(*) FROM realtime.messages),(SELECT n FROM events254),'retries/rejections do not broadcast again');
SELECT throws_ok($$SELECT swiftpress_inventory_packages.photo_observed_count('[{"unit":"sheet","capacity":1,"count":1.5,"whole":1,"partial_count":0,"unopened":true}]')$$,'22023',NULL,'fractional physical counts rejected');
SELECT throws_ok($$SELECT swiftpress_inventory_packages.photo_observed_count('[{"unit":"pack","capacity":10,"count":1,"whole":9,"partial_count":2,"unopened":false}]')$$,'22023',NULL,'pack count cannot exceed actual capacity');
SELECT throws_ok($$SELECT swiftpress_inventory_packages.photo_observed_count('[{"unit":"sheet","capacity":1,"count":1,"whole":0,"partial_count":1,"unopened":false,"remaining":0.8332}]')$$,'22023',NULL,'count-only contract refuses fabricated area evidence');
SELECT is(swiftpress_inventory_packages.photo_observed_count('[{"unit":"sheet","capacity":1,"count":3,"whole":0,"partial_count":3,"unopened":false}]')->>'partial','3','multiple partial sheets require no precise contents');
-- Inconsistent whole counts are still legitimate saved observations, never adjustments.
SET LOCAL ROLE authenticated;
SELECT public.record_photo_paper_count(branch,item,99.8332,version+2,'[{"unit":"sheet","capacity":1,"count":98,"whole":1,"partial_count":0,"unopened":true}]','Observed different whole count',gen_random_uuid()) FROM state254;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->'observation'->>'whole_sheets','98','nonmatching count is not silently discarded') FROM state254;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8332)->>'status','unresolved','integer count does not force a fractional balance match') FROM state254;
-- Record whole sheets, full packs and opened packs against an exact integer balance.
UPDATE branch_inventory SET quantity_on_hand=100 WHERE branch_id IN(SELECT branch FROM state254) AND inventory_item_id IN(SELECT item FROM state254);
INSERT INTO inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_before,quantity_delta,quantity_after,performed_by,idempotency_key,reason,metadata)
 SELECT branch,item,'system_adjustment',99.8332,0.1668,100,NULL,'254:integer:'||item,'Synthetic integer fixture','{"source":"synthetic_integer_fixture"}' FROM state254;
CREATE TEMP TABLE current254 AS SELECT x.branch,x.item,s.version FROM state254 x JOIN swiftpress_inventory_packages.photo_scopes s ON s.branch_id=x.branch AND s.item_id=x.item;
GRANT SELECT ON current254 TO authenticated;
SET LOCAL ROLE authenticated;
SELECT public.record_photo_paper_count(branch,item,100,version,'[{"unit":"pack","capacity":50,"count":1,"whole":50,"partial_count":0,"unopened":true},{"unit":"pack","capacity":100,"count":1,"whole":49,"partial_count":0,"unopened":false},{"unit":"sheet","capacity":1,"count":1,"whole":1,"partial_count":0,"unopened":true}]','Exact whole-sheet evidence',gen_random_uuid()) FROM current254;
RESET ROLE;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,100)->>'status','verified','counts with no partial content can independently establish exact stock') FROM state254;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,100)->>'whole_sheets','100','full/opened packs and loose sheets conserve exact whole stock') FROM state254;
CREATE FUNCTION pg_temp.ready_photo254(p_branch uuid,p_item uuid,p_coefficient numeric DEFAULT 0.2) RETURNS uuid LANGUAGE plpgsql AS $f$
DECLARE sid uuid:=gen_random_uuid();oid uuid:=gen_random_uuid();code text;
BEGIN
 SELECT i.code INTO code FROM inventory_items i WHERE i.id=p_item;
 ALTER TABLE public.order_submissions DISABLE TRIGGER USER;ALTER TABLE public.orders DISABLE TRIGGER USER;ALTER TABLE public.payments DISABLE TRIGGER USER;
 INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,subtotal_amount,total_amount,branch_locked_at)
 VALUES(sid,p_branch,'00000000-0000-4000-8000-000000254011','photo_print','registered','draft',1,1,1,now());
 INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,queue_lane,quantity,total_amount,service_display_name_snapshot,pricing_snapshot,confirmed_at,processing_started_at,ready_at)
 VALUES(oid,'PHOTO254-'||oid,sid,p_branch,'00000000-0000-4000-8000-000000254011','photo_print','registered','ready_for_claiming','standard',1,1,'Photo Print',
 jsonb_build_object('photo_configuration',jsonb_build_object('sets_or_pieces',1),'inventory_usage',jsonb_build_object('is_provisional',true,'consumption_basis','per_package','inventory_item_id',p_item,'inventory_item_code',code,'quantity_per_unit',p_coefficient)),now(),now(),now());
 INSERT INTO public.payments(submission_id,order_id,branch_id,method,status,amount,idempotency_key,paid_at) VALUES(sid,oid,p_branch,'cash','successful',1,'254:'||oid,now());
 INSERT INTO public.claim_tokens(order_id,generation_number,status,token_hash,encrypted_token,token_fingerprint) VALUES(oid,1,'active',extensions.crypt('123456',extensions.gen_salt('bf',4)),'isolated-test',repeat('e',64));
 ALTER TABLE public.order_submissions ENABLE TRIGGER USER;ALTER TABLE public.orders ENABLE TRIGGER USER;ALTER TABLE public.payments ENABLE TRIGGER USER;
 RETURN oid;
END $f$;

CREATE TEMP TABLE orders254 AS SELECT branch,item,pg_temp.ready_photo254(branch,item) id FROM state254;
GRANT SELECT ON orders254 TO authenticated;
SELECT pg_temp.signin254('00000000-0000-4000-8000-000000254012');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.release_photo_print_order(%L,''123456'',''pin_entry'')',id),'existing protected Photo release remains usable') FROM orders254;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=o.branch AND inventory_item_id=o.item),99.8::numeric,'automatic fractional consumption coefficient is unchanged') FROM orders254 o;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.8)->>'status','verified','exact whole evidence retains the approved partial-first model') FROM state254;
-- Observed partial packs remain unresolved through subsequent real consumption.
SELECT pg_temp.signin254('00000000-0000-4000-8000-000000254010');
SET LOCAL ROLE authenticated;
SELECT public.record_photo_paper_count(branch,item,99.8,version+2,'[{"unit":"pack","capacity":100,"count":1,"whole":99,"partial_count":1,"unopened":false}]','Observed opened pack without measuring its partial sheet',gen_random_uuid()) FROM current254;
RESET ROLE;
CREATE TEMP TABLE next_orders254 AS SELECT branch,item,pg_temp.ready_photo254(branch,item) id FROM state254;
GRANT SELECT ON next_orders254 TO authenticated;
SELECT pg_temp.signin254('00000000-0000-4000-8000-000000254012');
SET LOCAL ROLE authenticated;
SELECT lives_ok(format('SELECT public.release_photo_print_order(%L,''123456'',''pin_entry'')',id),'unknown physical area never blocks authoritative production consumption') FROM next_orders254;
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM branch_inventory WHERE branch_id=o.branch AND inventory_item_id=o.item),99.6::numeric,'unknown physical area cannot change accounting deduction') FROM next_orders254 o;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.6)->>'status','unresolved','unknown observations cannot become verified after consumption') FROM state254;
SELECT is(swiftpress_inventory_packages.photo_presentation(branch,item,99.6)->'observation'->>'partial_sheets','1','last actual count survives invalidation as historical evidence') FROM state254;
SET LOCAL ROLE authenticated;
SELECT throws_ok(format('SELECT public.record_photo_paper_count(%L,%L,99.6,0,''[]'',''Denied'',%L)',branch,item,gen_random_uuid()),'42501',NULL,'Branch Admin cannot record physical counts') FROM state254;
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon','public.record_photo_paper_count(uuid,uuid,numeric,bigint,jsonb,text,uuid)','EXECUTE') AND NOT has_function_privilege('service_role','public.record_photo_paper_count(uuid,uuid,numeric,bigint,jsonb,text,uuid)','EXECUTE'),'new RPC keeps narrow grants');
SELECT ok(NOT has_function_privilege('authenticated','swiftpress_inventory_packages.photo_observed_count(jsonb)','EXECUTE'),'private validation is not exposed');
SELECT ok((SELECT prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner' FROM pg_proc WHERE oid='public.record_photo_paper_count(uuid,uuid,numeric,bigint,jsonb,text,uuid)'::regprocedure),'new entry point preserves protected owner and search path');
SELECT * FROM finish();
ROLLBACK;
