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
SELECT is((SELECT count(*) FROM information_schema.tables WHERE table_schema='public' AND table_type='BASE TABLE'),43::bigint,'MR04 adds two transfer tables to the MR03 contract');
SELECT * FROM finish();
ROLLBACK;
