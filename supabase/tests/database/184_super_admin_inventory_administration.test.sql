BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(98);

SELECT is((SELECT count(*)::int FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r'),(CASE WHEN to_regclass('public.interbranch_stock_requests') IS NOT NULL AND to_regclass('public.interbranch_stock_events') IS NOT NULL
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_requests') AND relkind='r')
 AND EXISTS(SELECT 1 FROM pg_catalog.pg_class WHERE oid=to_regclass('public.interbranch_stock_events') AND relkind='r') THEN 43
 WHEN to_regclass('public.interbranch_stock_requests') IS NULL AND to_regclass('public.interbranch_stock_events') IS NULL THEN 41
 ELSE -1 END),'SA-4 remains compatible with two MR04 transfer tables');
SELECT ok(EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_super_admin_inventory_owner'),'SA-4 owner exists');
SELECT ok((SELECT NOT (rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls)
  FROM pg_roles WHERE rolname='swiftpress_super_admin_inventory_owner'),'SA-4 owner has all seven safe attributes');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member='swiftpress_super_admin_inventory_owner'::regrole
  OR (m.roleid='swiftpress_super_admin_inventory_owner'::regrole AND
    (m.member<>'postgres'::regrole OR m.inherit_option OR m.set_option))),'SA-4 owner has no unsafe membership');
SELECT ok(has_schema_privilege('swiftpress_super_admin_inventory_owner','public','USAGE') AND
  NOT has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE'),'SA-4 owner lacks persistent schema CREATE');
SELECT is((SELECT count(*)::int FROM pg_proc WHERE oid IN (
  'public.get_super_admin_inventory(uuid)'::regprocedure,
  'public.restock_super_admin_branch_inventory(uuid,uuid,numeric,text,text)'::regprocedure,
  'public.adjust_super_admin_branch_inventory(uuid,uuid,numeric,text,text)'::regprocedure,
  'public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)'::regprocedure,
  'public.set_super_admin_inventory_threshold_unit(uuid,uuid,numeric,public.inventory_unit,numeric,public.inventory_unit,public.inventory_unit,numeric)'::regprocedure,
  'public.get_super_admin_inventory_transactions(uuid,integer)'::regprocedure,
  'public.get_super_admin_inventory_reconciliation(uuid)'::regprocedure)
  AND proowner='swiftpress_super_admin_inventory_owner'::regrole AND prosecdef
  AND proconfig=ARRAY['search_path=pg_catalog']::text[] AND prorettype='jsonb'::regtype),7,
  'all seven original/delegating routines are owned by SA-4 and use safe definer settings');
SELECT is((SELECT count(*)::int FROM pg_proc WHERE proowner='swiftpress_super_admin_inventory_owner'::regrole AND
  proname LIKE '%super_admin_inventory%' AND provolatile='s'),3,'three SA-4 readers are stable');
SELECT is((SELECT count(*)::int FROM pg_proc WHERE proowner='swiftpress_super_admin_inventory_owner'::regrole AND
  provolatile='v'),4,'three existing mutations and selected-unit wrapper are volatile');
SELECT ok((SELECT bool_and((CASE WHEN oid='public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)'::regprocedure THEN NOT has_function_privilege('authenticated',oid,'EXECUTE') ELSE has_function_privilege('authenticated',oid,'EXECUTE') END) AND
  NOT has_function_privilege('anon',oid,'EXECUTE') AND NOT has_function_privilege('service_role',oid,'EXECUTE') AND
  NOT EXISTS(SELECT 1 FROM aclexplode(COALESCE(proacl,acldefault('f',proowner))) a WHERE a.grantee=0 AND a.privilege_type='EXECUTE'))
  FROM pg_proc WHERE proowner='swiftpress_super_admin_inventory_owner'::regrole),'SA-4 public RPCs permit authenticated only; legacy Base threshold is internal');
SELECT ok(NOT has_table_privilege('authenticated','public.branch_inventory','UPDATE') AND
  NOT has_table_privilege('authenticated','public.inventory_transactions','INSERT') AND
  NOT has_table_privilege('authenticated','public.inventory_items','UPDATE'),'browser has no direct stock write');
SELECT ok(has_column_privilege('swiftpress_super_admin_inventory_owner','public.branch_inventory','quantity_on_hand','UPDATE') AND
  has_column_privilege('swiftpress_super_admin_inventory_owner','public.branch_inventory','minimum_threshold','UPDATE') AND
  NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.branch_inventory','INSERT') AND
  NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.branch_inventory','DELETE'),'SA-4 balance permissions are narrow');
SELECT ok(has_column_privilege('swiftpress_super_admin_inventory_owner','public.inventory_transactions','quantity_delta','INSERT') AND
  NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.inventory_transactions','UPDATE') AND
  NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.inventory_transactions','DELETE'),'SA-4 ledger is append only');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.inventory_items','UPDATE') AND
  NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.inventory_items','INSERT') AND
  NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.inventory_usage_rules','UPDATE'),'SA-4 cannot mutate item lifecycle or usage rules');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_configuration_owner','public.branch_inventory','UPDATE') AND
  NOT has_table_privilege('swiftpress_super_admin_configuration_owner','public.inventory_transactions','INSERT'),'SA-3 did not gain SA-4 authority');
SELECT ok((SELECT relrowsecurity FROM pg_class WHERE oid='public.branch_inventory'::regclass) AND
  (SELECT relrowsecurity FROM pg_class WHERE oid='public.inventory_transactions'::regclass) AND
  (SELECT count(*)=4 FROM pg_policies WHERE schemaname='public' AND policyname IN
    ('branch_inventory_sa4_owner_select','branch_inventory_sa4_owner_update',
     'inventory_transactions_sa4_owner_select','inventory_transactions_sa4_owner_insert')),
  'inventory RLS and four SA-4 policies remain present');
SELECT ok(EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.inventory_transactions'::regclass
  AND tgname='prevent_append_only_mutation' AND tgenabled<>'D'),'append-only ledger trigger remains enabled');

-- Fixtures and deliberately inconsistent states remain inside this rollback.
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin'::public.user_role AND is_active;
INSERT INTO public.branches(id,name,address,is_active) VALUES
  ('00000000-0000-4000-8000-000000184010','SA4 Branch A','SA4 Address A',true),
  ('00000000-0000-4000-8000-000000184011','SA4 Branch B','SA4 Address B',false);
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
  ('00000000-0000-4000-8000-000000184001','authenticated','authenticated','sa4-super@swiftpress.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-4000-8000-000000184002','authenticated','authenticated','sa4-branch@swiftpress.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-4000-8000-000000184003','authenticated','authenticated','sa4-customer@swiftpress.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-4000-8000-000000184004','authenticated','authenticated','sa4-inactive@swiftpress.invalid','',now(),'{}','{}',now(),now()),
  ('00000000-0000-4000-8000-000000184005','authenticated','authenticated','sa4-missing@swiftpress.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
  ('00000000-0000-4000-8000-000000184001','SA4 Super','super_admin',NULL,true),
  ('00000000-0000-4000-8000-000000184002','SA4 Branch Admin','branch_admin','00000000-0000-4000-8000-000000184010',true),
  ('00000000-0000-4000-8000-000000184003','SA4 Customer','customer',NULL,true),
  ('00000000-0000-4000-8000-000000184004','SA4 Inactive','super_admin',NULL,false);
ALTER TABLE public.profiles ENABLE TRIGGER USER;
INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional) VALUES
  ('00000000-0000-4000-8000-000000184101','SA4_A','SA4 Main','paper','sheet',NULL,1,1,true,false),
  ('00000000-0000-4000-8000-000000184102','SA4_B','SA4 Inactive','paper','sheet',NULL,1,0,false,true),
  ('00000000-0000-4000-8000-000000184103','SA4_C','SA4 Chain Start','paper','sheet',NULL,1,0,true,false),
  ('00000000-0000-4000-8000-000000184104','SA4_D','SA4 Chain Break','paper','sheet',NULL,1,0,true,false),
  ('00000000-0000-4000-8000-000000184105','SA4_E','SA4 Current Mismatch','paper','sheet',NULL,1,0,true,false);
-- Balance initializer may already have inserted these rows.
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
  SELECT b.id,i.id,0,i.default_minimum_threshold FROM public.branches b CROSS JOIN public.inventory_items i
  WHERE b.id IN ('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184011')
    AND i.code LIKE 'SA4_%' ON CONFLICT(branch_id,inventory_item_id) DO NOTHING;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184002',true);
SELECT throws_ok($$SELECT public.get_super_admin_inventory(NULL)$$,'42501','Active Super Admin required','Branch Admin cannot read SA-4');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1,'00000000-0000-4000-8000-000000184201',NULL)$$,'42501','Active Super Admin required','Branch Admin cannot mutate SA-4');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184003',true);
SELECT throws_ok($$SELECT public.get_super_admin_inventory(NULL)$$,'42501','Active Super Admin required','customer denied');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101','sheet',1,gen_random_uuid(),NULL)$$,'42501',NULL::text,'customer cannot use physical restock RPC');
SELECT throws_ok($$SELECT public.adjust_physical_inventory_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101','sheet',1,gen_random_uuid(),'Denied','increase')$$,'42501',NULL::text,'customer cannot use physical adjustment RPC');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184004',true);
SELECT throws_ok($$SELECT public.get_super_admin_inventory(NULL)$$,'42501','Active Super Admin required','inactive Super Admin denied');
SELECT throws_ok($$SELECT public.restock_physical_inventory_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101','sheet',1,gen_random_uuid(),NULL)$$,'42501',NULL::text,'inactive Super Admin cannot restock');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184005',true);
SELECT throws_ok($$SELECT public.get_super_admin_inventory(NULL)$$,'42501','Active Super Admin required','missing profile denied');
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184001',true);

SELECT ok((SELECT p.prosecdef AND p.proowner='swiftpress_mr03_item_lock_owner'::regrole
  AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
  FROM pg_proc p WHERE p.oid='public.swiftpress_mr03_lock_restock_item_unit(uuid)'::regprocedure),
  'MR-03 item lock helper has isolated definer ownership and fixed search path');
SELECT ok((SELECT NOT (rolcanlogin OR rolinherit OR rolbypassrls OR rolsuper) FROM pg_roles
  WHERE rolname='swiftpress_mr03_item_lock_owner'),'item lock owner is isolated NOLOGIN');
SELECT ok(has_column_privilege('swiftpress_mr03_item_lock_owner','public.inventory_items','reporting_unit','UPDATE')
  AND NOT has_table_privilege('swiftpress_mr03_item_lock_owner','public.inventory_items','UPDATE')
  AND NOT has_column_privilege('swiftpress_super_admin_inventory_owner','public.inventory_items','reporting_unit','UPDATE'),
  'row-lock privilege stays on the narrow helper owner');
SELECT ok(has_function_privilege('swiftpress_super_admin_inventory_owner','public.swiftpress_mr03_lock_restock_item_unit(uuid)','EXECUTE')
  AND NOT has_function_privilege('anon','public.swiftpress_mr03_lock_restock_item_unit(uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.swiftpress_mr03_lock_restock_item_unit(uuid)','EXECUTE')
  AND NOT has_function_privilege('service_role','public.swiftpress_mr03_lock_restock_item_unit(uuid)','EXECUTE')
  AND NOT EXISTS(SELECT 1 FROM aclexplode((SELECT proacl FROM pg_proc
    WHERE oid='public.swiftpress_mr03_lock_restock_item_unit(uuid)'::regprocedure))
    WHERE grantee=0 AND privilege_type='EXECUTE'),'only the SA-4 function owner may execute the helper');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.swiftpress_mr03_lock_restock_item_unit('00000000-0000-4000-8000-000000184101')$$,
  '42501',NULL::text,'browser role cannot invoke the item lock helper directly');
RESET ROLE;
GRANT USAGE ON SCHEMA extensions TO swiftpress_super_admin_inventory_owner;
CREATE TEMP TABLE sa184_membership ON COMMIT DROP AS
 SELECT m.set_option FROM pg_auth_members m WHERE m.roleid='swiftpress_super_admin_inventory_owner'::regrole
 AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole;
GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
SELECT ok(public.swiftpress_mr03_lock_restock_item_unit('00000000-0000-4000-8000-000000184101') IS NULL,
  'helper locks an item whose reporting unit is NULL');
SELECT throws_ok($$SELECT public.swiftpress_mr03_lock_restock_item_unit('00000000-0000-4000-8000-000000184999')$$,
  'P0002','Branch or active item unavailable','missing item retains unavailable contract');
RESET ROLE;
DO $restore_sa184$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_temp.sa184_membership) THEN
  REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;
 ELSIF EXISTS(SELECT 1 FROM pg_temp.sa184_membership WHERE NOT set_option) THEN
  GRANT swiftpress_super_admin_inventory_owner TO postgres WITH SET FALSE GRANTED BY postgres;
 END IF;
END $restore_sa184$;

SELECT ok((public.get_super_admin_inventory(NULL)->'summary'->>'branch_count')::int>=2,'all-branch read succeeds');
SELECT ok((SELECT count(*)=5 FROM jsonb_array_elements(public.get_super_admin_inventory('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'branch_id'='00000000-0000-4000-8000-000000184010' AND x->>'code' LIKE 'SA4_%'),'selected branch filters exact five test items');
SELECT ok((SELECT (x->>'item_is_active')::boolean=false AND (x->>'item_is_provisional')::boolean=true
  FROM jsonb_array_elements(public.get_super_admin_inventory('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'code'='SA4_B'),'inactive provisional item remains visible');
SELECT ok((SELECT (x->>'is_low_stock')::boolean AND x->>'stock_status'='out_of_stock'
  FROM jsonb_array_elements(public.get_super_admin_inventory('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'code'='SA4_A'),'zero stock is canonically low and displayed out of stock');
SELECT throws_ok($$SELECT public.get_super_admin_inventory('00000000-0000-4000-8000-000000184099')$$,'P0002','Selected branch unavailable','unknown branch fails closed');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory(NULL,'00000000-0000-4000-8000-000000184101',1,'00000000-0000-4000-8000-000000184201',NULL)$$,'22023','Explicit branch and item required','restock requires explicit branch');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184102',1,'00000000-0000-4000-8000-000000184202',NULL)$$,'P0002','Branch or active item unavailable','inactive item cannot be restocked');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',0,'00000000-0000-4000-8000-000000184203',NULL)$$,'22023','Invalid restock quantity','zero restock rejected');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',-1,'00000000-0000-4000-8000-000000184204',NULL)$$,'22023','Invalid restock quantity','negative restock rejected');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',0.00001,'00000000-0000-4000-8000-000000184205',NULL)$$,'22023','Invalid restock quantity','restock excess precision rejected');


SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',0.5,'00000000-0000-4000-8000-000000184290',NULL)$$,'22023','Invalid restock quantity','fractional Human restock rejects');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',0.5,'00000000-0000-4000-8000-000000184291','reason')$$,'22023','Invalid adjustment quantity','fractional Human adjustment rejects');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1,'sheet',0.5,'sheet',NULL,1)$$,'22023','Invalid selected threshold','fractional Human threshold rejects');
RESET ROLE;
SELECT ok((public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'00000000-0000-4000-8000-000000184206',' new stock ')->>'already_applied')::boolean=false,'restock creates movement');
SELECT ok((SELECT quantity_on_hand=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000184010' AND inventory_item_id='00000000-0000-4000-8000-000000184101'),'restock updates exact balance');
SELECT ok((SELECT count(*)=1 AND min(quantity_before)=0 AND min(quantity_delta)=3 AND min(quantity_after)=3
  AND bool_and(performed_by='00000000-0000-4000-8000-000000184001'::uuid)
  FROM public.inventory_transactions WHERE idempotency_key='00000000-0000-4000-8000-000000184206'),
  'restock appends one correct actor and arithmetic row');
SELECT ok((public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'00000000-0000-4000-8000-000000184206','new stock')->>'already_applied')::boolean,'identical restock replay reported');
SELECT ok((SELECT quantity_on_hand=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000184010' AND inventory_item_id='00000000-0000-4000-8000-000000184101'),'restock replay does not double stock');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',4,'00000000-0000-4000-8000-000000184206','new stock')$$,'23505','Request identifier already used','conflicting restock replay rejected');
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',9999999999,'00000000-0000-4000-8000-000000184207',NULL)$$,'22003','Balance exceeds supported range','restock overflow rejected');

SELECT ok((public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1,'00000000-0000-4000-8000-000000184208','count correction')->>'already_applied')::boolean=false,'positive adjustment succeeds');
SELECT ok((public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',-1,'00000000-0000-4000-8000-000000184209','count correction')->>'already_applied')::boolean=false,'negative adjustment succeeds');
SELECT ok((SELECT quantity_on_hand=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000184010' AND inventory_item_id='00000000-0000-4000-8000-000000184101'),'adjustments leave correct balance');
SELECT ok((SELECT count(*)=2 AND sum(quantity_delta)=0 AND bool_and(transaction_type='manual_adjustment'::public.inventory_transaction_type)
  FROM public.inventory_transactions WHERE idempotency_key IN ('00000000-0000-4000-8000-000000184208','00000000-0000-4000-8000-000000184209')),'two exact adjustment ledger rows');
SELECT ok((public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',-1,'00000000-0000-4000-8000-000000184209','count correction')->>'already_applied')::boolean,'adjustment replay safe');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1,'00000000-0000-4000-8000-000000184209','count correction')$$,'23505','Request identifier already used','conflicting adjustment replay denied');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',0,'00000000-0000-4000-8000-000000184210','reason')$$,'22023','Invalid adjustment quantity','zero adjustment rejected');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',0.00001,'00000000-0000-4000-8000-000000184211','reason')$$,'22023','Invalid adjustment quantity','adjustment excess precision rejected');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1,'00000000-0000-4000-8000-000000184212',' ')$$,'22023','Adjustment reason required','adjustment reason required');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',-4,'00000000-0000-4000-8000-000000184213','reason')$$,'22003','Balance outside supported range','below-zero adjustment blocked');
SELECT throws_ok($$SELECT public.adjust_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',9999999999,'00000000-0000-4000-8000-000000184214','reason')$$,'22003','Balance outside supported range','adjustment overflow blocked');
UPDATE public.inventory_items SET reporting_unit='ream',units_per_reporting_unit=500 WHERE id='00000000-0000-4000-8000-000000184101';
GRANT swiftpress_super_admin_inventory_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_super_admin_inventory_owner;
SELECT is(public.swiftpress_mr03_lock_restock_item_unit('00000000-0000-4000-8000-000000184101'),
  'ream'::public.inventory_unit,'helper reports configured unit under lock');
RESET ROLE;
DO $restore_sa184$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_temp.sa184_membership) THEN
  REVOKE swiftpress_super_admin_inventory_owner FROM postgres GRANTED BY postgres;
 ELSIF EXISTS(SELECT 1 FROM pg_temp.sa184_membership WHERE NOT set_option) THEN
  GRANT swiftpress_super_admin_inventory_owner TO postgres WITH SET FALSE GRANTED BY postgres;
 END IF;
END $restore_sa184$;
SELECT throws_ok($$SELECT public.restock_super_admin_branch_inventory('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',500,'00000000-0000-4000-8000-000000184215',NULL)$$,'PT409','Inventory unit configuration changed; refresh and retry','legacy base-quantity RPC cannot bypass configured package unit');
UPDATE public.inventory_items SET reporting_unit=NULL,units_per_reporting_unit=1 WHERE id='00000000-0000-4000-8000-000000184101';

SET LOCAL ROLE authenticated;
SELECT ok((public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1,'sheet',3,'sheet',NULL,1)->>'is_low_stock')::boolean,'threshold changes derived low-stock state');
RESET ROLE;
SELECT ok((SELECT quantity_on_hand=3 AND minimum_threshold=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000184010' AND inventory_item_id='00000000-0000-4000-8000-000000184101'),'threshold leaves quantity unchanged');
SELECT ok((SELECT count(*)=3 FROM public.inventory_transactions WHERE branch_id='00000000-0000-4000-8000-000000184010' AND inventory_item_id='00000000-0000-4000-8000-000000184101'),'threshold creates no ledger movement');
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1,'sheet',4,'sheet',NULL,1)$$,'PT409','Inventory threshold changed; refresh and retry','stale threshold rejected');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'sheet',-1,'sheet',NULL,1)$$,'22023','Invalid selected threshold','negative threshold rejected');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'sheet',0.00001,'sheet',NULL,1)$$,'22023','Invalid selected threshold','threshold excess precision rejected');
RESET ROLE;

-- Architecture-approved selected-unit threshold API and non-bypass regression coverage.
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_minimum_threshold('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,4)$$,'42501',NULL::text,'direct legacy Base threshold mutation is denied');
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184102',1,'sheet',2,'sheet',NULL,1)$$,'P0002',NULL::text,'inactive item remains unavailable through threshold successor');
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'sheet',4,'sheet',NULL,2)$$,'PT409',NULL::text,'stale conversion metadata is rejected');
SELECT throws_ok($$SELECT public.swiftpress_mr03_lock_threshold_item('00000000-0000-4000-8000-000000184101')$$,'42501',NULL::text,'browser cannot invoke protected metadata-lock helper');
RESET ROLE;
UPDATE public.inventory_items SET reporting_unit='ream',units_per_reporting_unit=500 WHERE id='00000000-0000-4000-8000-000000184101';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'sheet',4,'sheet','ream',500)$$,'22023',NULL::text,'configured Reporting/Package unit cannot be bypassed');
SELECT is((public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'ream',2,'sheet','ream',500)->>'minimum_threshold')::numeric,1000::numeric,'two selected reams convert exactly to 1000 Base sheets');
RESET ROLE;
SELECT ok((SELECT quantity_on_hand=3 FROM public.branch_inventory WHERE branch_id='00000000-0000-4000-8000-000000184010' AND inventory_item_id='00000000-0000-4000-8000-000000184101'),'selected-unit threshold conversion preserves stock');
SELECT is((SELECT count(*) FROM public.inventory_transactions WHERE inventory_item_id='00000000-0000-4000-8000-000000184101'),3::bigint,'selected-unit threshold changes append no stock movement');
UPDATE public.inventory_items SET reporting_unit=NULL,units_per_reporting_unit=1 WHERE id='00000000-0000-4000-8000-000000184101';
SET LOCAL ROLE authenticated;
SELECT is((public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',1000,'sheet',3,'sheet',NULL,1)->>'minimum_threshold')::numeric,3::numeric,'legitimate absent-package Base fallback preserves final test threshold');
RESET ROLE;

SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184002',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'sheet',4,'sheet',NULL,1)$$,'42501',NULL::text,'Branch Admin cannot update selected-unit thresholds');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184003',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'sheet',4,'sheet',NULL,1)$$,'42501',NULL::text,'customer cannot update selected-unit thresholds');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184004',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.set_super_admin_inventory_threshold_unit('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184101',3,'sheet',4,'sheet',NULL,1)$$,'42501',NULL::text,'inactive Super Admin cannot update selected-unit thresholds');
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000184001',true);

-- Representative historical sources in the append-only ledger.
ALTER TABLE public.order_submissions DISABLE TRIGGER USER;
ALTER TABLE public.orders DISABLE TRIGGER USER;
ALTER TABLE public.release_records DISABLE TRIGGER USER;
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,quantity,subtotal_amount,total_amount)
  VALUES('00000000-0000-4000-8000-000000184301','00000000-0000-4000-8000-000000184011',
    '00000000-0000-4000-8000-000000184003','bw_print','registered','payment_pending',1,1,1);
INSERT INTO public.orders(id,order_reference,submission_id,branch_id,customer_id,service_code,order_type,status,
  queue_lane,quantity,total_amount,service_display_name_snapshot,confirmed_at)
  VALUES('00000000-0000-4000-8000-000000184302','SA4-ORDER-184',
    '00000000-0000-4000-8000-000000184301','00000000-0000-4000-8000-000000184011',
    '00000000-0000-4000-8000-000000184003','bw_print','registered','confirmed','standard',1,1,'B&W Print',now());
INSERT INTO public.release_records(order_id,branch_id,action_type,verification_method,performed_by,
  order_reference_snapshot,customer_display_name_snapshot,order_type_snapshot,token_fingerprint)
  VALUES('00000000-0000-4000-8000-000000184302','00000000-0000-4000-8000-000000184011',
    'order_released','pin_entry','00000000-0000-4000-8000-000000184002','SA4-ORDER-184','SA4 Customer',
    'registered','sa4-test-token');
ALTER TABLE public.order_submissions ENABLE TRIGGER USER;
ALTER TABLE public.orders ENABLE TRIGGER USER;
ALTER TABLE public.release_records ENABLE TRIGGER USER;
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,
  performed_by,idempotency_key,reason,order_id,release_record_id,created_at) VALUES
  ('00000000-0000-4000-8000-000000184011','00000000-0000-4000-8000-000000184101','manual_adjustment',1,0,1,
   '00000000-0000-4000-8000-000000184002','sa4-branch-historical','historical branch',NULL,NULL,now()-interval '2 hours'),
  ('00000000-0000-4000-8000-000000184011','00000000-0000-4000-8000-000000184101','automatic_deduction',-1,1,0,
   NULL,'sa4-release-historical','historical release','00000000-0000-4000-8000-000000184302',
   (SELECT id FROM public.release_records WHERE order_id='00000000-0000-4000-8000-000000184302'),now()-interval '1 hour');
SELECT ok((public.get_super_admin_inventory_transactions(NULL,1)->>'page_size')::int=25,'ledger page size is fixed at 25');
SELECT ok((public.get_super_admin_inventory_transactions(NULL,0)->>'current_page')::int=1,'page below one normalizes to one');
SELECT ok((SELECT count(*)=2 FROM jsonb_array_elements(public.get_super_admin_inventory_transactions('00000000-0000-4000-8000-000000184011',1)->'items') x
  WHERE x->>'item_code'='SA4_A'),'branch ledger filters exact branch');
SELECT ok((SELECT count(*)>=5 FROM jsonb_array_elements(public.get_super_admin_inventory_transactions(NULL,1)->'items') x
  WHERE x->>'item_code'='SA4_A'),'all-branch ledger includes both branches');
SELECT ok((SELECT bool_and(NOT (x ? 'idempotency_key') AND NOT (x ? 'metadata'))
  FROM jsonb_array_elements(public.get_super_admin_inventory_transactions(NULL,1)->'items') x),'ledger projection hides internal key and metadata');
SELECT ok((SELECT bool_and((x->>'created_at')::timestamptz >= (y->>'created_at')::timestamptz)
  FROM jsonb_array_elements(public.get_super_admin_inventory_transactions(NULL,1)->'items') WITH ORDINALITY a(x,n)
  JOIN jsonb_array_elements(public.get_super_admin_inventory_transactions(NULL,1)->'items') WITH ORDINALITY b(y,m) ON m=n+1),
  'ledger is newest first');
SELECT ok((SELECT
  count(*) FILTER (WHERE x->>'actor_source'='Release engine') > 0 AND
  count(*) FILTER (WHERE x->>'actor_source'='Branch Admin') > 0 AND
  count(*) FILTER (WHERE x->>'actor_source'='Super Admin') > 0
  FROM jsonb_array_elements(public.get_super_admin_inventory_transactions(NULL,1)->'items') x
  WHERE x->>'item_code'='SA4_A'),'Release engine, Branch Admin, and Super Admin attribution each visible');
SELECT throws_ok($$SELECT public.get_super_admin_inventory_transactions('00000000-0000-4000-8000-000000184099',1)$$,
  'P0002','Selected branch unavailable','ledger unknown branch fails closed');

-- Reconciliation states are test-only. Direct updates are rolled back below.
UPDATE public.branch_inventory SET quantity_on_hand=4 WHERE branch_id='00000000-0000-4000-8000-000000184010'
  AND inventory_item_id='00000000-0000-4000-8000-000000184102';
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,quantity_after,
  performed_by,idempotency_key,reason,created_at) VALUES
  ('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184103','manual_adjustment',1,2,3,
   '00000000-0000-4000-8000-000000184001','sa4-nonzero-start','test only',now()),
  ('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184104','manual_adjustment',1,0,1,
   '00000000-0000-4000-8000-000000184001','sa4-chain-first','test only',now()-interval '2 minutes'),
  ('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184104','manual_adjustment',1,2,3,
   '00000000-0000-4000-8000-000000184001','sa4-chain-second','test only',now()-interval '1 minute'),
  ('00000000-0000-4000-8000-000000184010','00000000-0000-4000-8000-000000184105','manual_adjustment',1,0,1,
   '00000000-0000-4000-8000-000000184001','sa4-latest-mismatch','test only',now());
SELECT ok((SELECT x->>'status'='consistent' AND x->'issues'='[]'::jsonb FROM jsonb_array_elements(
  public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000184011')->'items') x
  WHERE x->>'inventory_item_id'='00000000-0000-4000-8000-000000184102'),'zero balance without ledger is consistent');
SELECT ok((SELECT x->'issues' ? 'nonzero_balance_without_ledger' FROM jsonb_array_elements(
  public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'inventory_item_id'='00000000-0000-4000-8000-000000184102'),'nonzero balance without ledger detected');
SELECT ok((SELECT x->'issues' ? 'nonzero_ledger_start' FROM jsonb_array_elements(
  public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'inventory_item_id'='00000000-0000-4000-8000-000000184103'),'nonzero ledger start detected');
SELECT ok((SELECT x->'issues' ? 'ledger_chain_break' AND (x->>'chain_break_count')::int=1 FROM jsonb_array_elements(
  public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'inventory_item_id'='00000000-0000-4000-8000-000000184104'),'broken ledger chain detected');
SELECT ok((SELECT x->'issues' ? 'current_balance_mismatch' FROM jsonb_array_elements(
  public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'inventory_item_id'='00000000-0000-4000-8000-000000184105'),'latest ledger/current balance mismatch detected');
SELECT ok((SELECT x->>'status'='consistent' FROM jsonb_array_elements(
  public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000184010')->'items') x
  WHERE x->>'inventory_item_id'='00000000-0000-4000-8000-000000184101'),'valid stock ledger chain is consistent');
CREATE TEMP TABLE sa4_counts_before ON COMMIT DROP AS SELECT
  (SELECT count(*) FROM public.inventory_transactions) ledger_count,
  (SELECT sum(quantity_on_hand) FROM public.branch_inventory) balance_total;
SELECT public.get_super_admin_inventory_reconciliation(NULL);
SELECT ok((SELECT b.ledger_count=(SELECT count(*) FROM public.inventory_transactions) AND
  b.balance_total=(SELECT sum(quantity_on_hand) FROM public.branch_inventory) FROM sa4_counts_before b),
  'reconciliation performs no writes');
SELECT throws_ok($$SELECT public.get_super_admin_inventory_reconciliation('00000000-0000-4000-8000-000000184099')$$,
  'P0002','Selected branch unavailable','reconciliation unknown branch fails closed');

SELECT * FROM finish();
ROLLBACK;
