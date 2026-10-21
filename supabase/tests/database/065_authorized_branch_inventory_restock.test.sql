BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT * FROM no_plan();

-- The legacy signature is retained for application compatibility, but no
-- authenticated profile can use it to create a manual stock movement.
SELECT has_function('public','restock_branch_inventory',ARRAY['uuid','numeric','text','text'],'legacy restock signature remains');
SELECT is((SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
  WHERE oid='public.restock_branch_inventory(uuid,numeric,text,text)'::regprocedure),
  'swiftpress_function_owner','legacy restock retains its dedicated owner');
SELECT ok((SELECT prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  FROM pg_catalog.pg_proc WHERE oid='public.restock_branch_inventory(uuid,numeric,text,text)'::regprocedure),
  'legacy restock retains SECURITY DEFINER and a safe search path');
SELECT ok(has_function_privilege('authenticated','public.restock_branch_inventory(uuid,numeric,text,text)','EXECUTE')
  AND NOT has_function_privilege('anon','public.restock_branch_inventory(uuid,numeric,text,text)','EXECUTE'),
  'authenticated callers receive a protected denial; anonymous callers cannot execute');

ALTER TABLE public.branches DISABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER;
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-0000-0000-000000650001','MR03 Branch A','MR03 A',true),
 ('00000000-0000-0000-0000-000000650002','MR03 Branch B','MR03 B',true);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
 VALUES('00000000-0000-0000-0000-000000650102','authenticated','authenticated','mr03-ba-065@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}',now(),now()),
 ('00000000-0000-0000-0000-000000650103','authenticated','authenticated','mr03-customer-065@example.invalid','',now(),'{"provider":"email","providers":["email"]}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-0000-0000-000000650102','MR03 Branch Admin','branch_admin','00000000-0000-0000-0000-000000650001',true),
 ('00000000-0000-0000-0000-000000650103','MR03 Customer','customer',NULL,true);
-- Reuse an existing active Super Admin; synthesize one only when none exists.
CREATE TEMP TABLE mr03_sa065(id uuid PRIMARY KEY) ON COMMIT DROP;
DO $sa_fixture$
DECLARE actor uuid;
BEGIN
 SELECT id INTO actor FROM public.profiles WHERE role='super_admin' AND is_active ORDER BY id LIMIT 1;
 IF actor IS NULL THEN
  actor:='00000000-0000-0000-0000-000000065199';
  INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
   VALUES(actor,'authenticated','authenticated','mr03-sa-065@example.invalid','',now(),'{}','{}',now(),now());
  INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES(actor,'MR03 Super Admin 065','super_admin',NULL,true);
 END IF;
 INSERT INTO mr03_sa065 VALUES(actor);
END $sa_fixture$;

ALTER TABLE public.branches ENABLE TRIGGER USER;
ALTER TABLE public.profiles ENABLE TRIGGER USER;
INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional)
 VALUES('00000000-0000-0000-0000-000000650201','mr03_restock_065','MR03 Restock Item','paper','sheet','ream',500,2,true,false);
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold) VALUES
 ('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201',10,2),
 ('00000000-0000-0000-0000-000000650002','00000000-0000-0000-0000-000000650201',20,2)
 ON CONFLICT(branch_id,inventory_item_id) DO UPDATE
 SET quantity_on_hand=EXCLUDED.quantity_on_hand,minimum_threshold=EXCLUDED.minimum_threshold;

SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000650102","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.restock_branch_inventory('00000000-0000-0000-0000-000000650201',5,'65000000-0000-4000-8000-000000000005','Delivery')$$,
  '42501','Direct inventory restocking requires an active Super Admin','assigned Branch Admin cannot restock through legacy RPC');
SELECT ok(pg_catalog.jsonb_array_length(public.get_branch_inventory())>0,'assigned Branch Admin can still read inventory');
RESET ROLE;
SELECT pg_catalog.set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-000000650103","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.restock_branch_inventory('00000000-0000-0000-0000-000000650201',5,'65000000-0000-4000-8000-000000000006',NULL)$$,
  '42501',NULL::text,'customer cannot restock through legacy RPC');
RESET ROLE;
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.restock_branch_inventory('00000000-0000-0000-0000-000000650201',5,'65000000-0000-4000-8000-000000000007',NULL)$$,
  '42501',NULL::text,'anonymous caller cannot execute legacy restock');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-0000-0000-000000650001' AND inventory_item_id='00000000-0000-0000-0000-000000650201'),10::numeric,'denied calls preserve stock');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE inventory_item_id='00000000-0000-0000-0000-000000650201'),0::bigint,'denied calls create no ledger entry');
SELECT ok(NOT has_table_privilege('authenticated','public.branch_inventory','UPDATE') AND NOT has_table_privilege('authenticated','public.inventory_transactions','INSERT'),'browser roles have no direct stock table writes');
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN CASE WHEN to_regclass('public.staff_notifications') IS NULL THEN 40 ELSE 41 END
 ELSE -1 END)::bigint,'MR04 adds two transfer tables to the MR03 contract');
-- Explicit synthetic opening preserves a continuous zero-start ledger for the positive fixture.
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','system_adjustment',10,0,10,NULL,'650-history-baseline','Isolated restock opening','{"source":"mr03_test065_opening"}');
-- Positive and invalid-input coverage moves to the authorized selected-unit RPC.
SELECT set_config('request.jwt.claims',(SELECT jsonb_build_object('sub',id,'role','authenticated')::text FROM mr03_sa065),true);
SET LOCAL ROLE authenticated;
SELECT ok((SELECT prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[] FROM pg_proc WHERE oid='public.restock_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text)'::regprocedure),'authorized restock retains safe definer metadata');
SELECT ok(pg_get_functiondef('public.restock_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text)'::regprocedure) LIKE '%FOR UPDATE%','authorized restock locks stock before mutation');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',0,'65000000-0000-4000-8000-000000000020',NULL)$$,'22023',NULL::text,'Super Admin restock rejects zero');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',-1,'65000000-0000-4000-8000-000000000021',NULL)$$,'22023',NULL::text,'Super Admin restock rejects negative');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',0.5,'65000000-0000-4000-8000-000000000022',NULL)$$,'22023',NULL::text,'Super Admin restock rejects fractional selected quantity');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',0.00001,'65000000-0000-4000-8000-000000000023',NULL)$$,'22023',NULL::text,'Super Admin restock rejects excess precision');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream','NaN'::numeric,'65000000-0000-4000-8000-000000000024',NULL)$$,'22023',NULL::text,'Super Admin restock rejects NaN');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream','Infinity'::numeric,'65000000-0000-4000-8000-000000000025',NULL)$$,'22023',NULL::text,'Super Admin restock rejects Infinity');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','sheet',1,gen_random_uuid(),NULL)$$,'PT409',NULL::text,'Base selection cannot bypass configured Reporting/Package');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',1,NULL,NULL)$$,'22023',NULL::text,'missing operation identity rejected');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',1,gen_random_uuid(),repeat('x',201))$$,'22023',NULL::text,'overlong restock reason rejected');
SELECT lives_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',1,'65000000-0000-4000-8000-000000000030','Supplier delivery')$$,'Super Admin restocks one configured ream');
SELECT ok((public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',1,'65000000-0000-4000-8000-000000000030','Supplier delivery')->>'already_applied')::boolean,'identical selected-unit replay returns prior result');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650001','00000000-0000-0000-0000-000000650201','ream',2,'65000000-0000-4000-8000-000000000030','Supplier delivery')$$,'23505',NULL::text,'changed quantity cannot reuse operation identity');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-0000-0000-000000650002','00000000-0000-0000-0000-000000650201','ream',1,'65000000-0000-4000-8000-000000000030','Supplier delivery')$$,'23505',NULL::text,'cross-branch operation-key reuse rejected');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-0000-0000-000000650001' AND inventory_item_id='00000000-0000-0000-0000-000000650201'),510::numeric,'one ream adds exactly 500 Base sheets once');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory WHERE branch_id='00000000-0000-0000-0000-000000650002' AND inventory_item_id='00000000-0000-0000-0000-000000650201'),20::numeric,'other branch remains unchanged');
SELECT results_eq($$SELECT transaction_type::text,quantity_before,quantity_delta,quantity_after,performed_by,reason FROM public.inventory_transactions WHERE idempotency_key='65000000-0000-4000-8000-000000000030'$$,
 $$SELECT 'manual_restock'::text,10::numeric,500::numeric,510::numeric,id,'Supplier delivery'::text FROM mr03_sa065$$,'exact ledger type, arithmetic, authorized actor and reason');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE idempotency_key='65000000-0000-4000-8000-000000000030'),1::bigint,'replay and failed operations add no duplicate ledger rows');
SELECT ok(NOT has_function_privilege('service_role','public.restock_physical_inventory_unit(uuid,uuid,public.inventory_unit,numeric,uuid,text)','EXECUTE'),'service-role API cannot directly restock through protected Human RPC');

SELECT * FROM finish();
ROLLBACK;
