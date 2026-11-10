-- Permanent disposable regression for controlled Corrections #1 and #3.
-- All fixture writes are rolled back. Do not run against hosted production.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

SELECT is((SELECT count(*)::int FROM information_schema.tables
  WHERE table_schema='public' AND table_type='BASE TABLE'),43,
  'controlled corrections do not change the 43-table public application contract');
SELECT ok((SELECT relrowsecurity FROM pg_class
  WHERE oid='swiftpress_transfer_batches.requests'::regclass),
  'private batch identity table enables RLS');
SELECT ok(NOT has_schema_privilege('anon','swiftpress_transfer_batches','USAGE')
  AND NOT has_schema_privilege('authenticated','swiftpress_transfer_batches','USAGE'),
  'private mapping schema is not exposed to browser roles');
SELECT ok(NOT has_function_privilege('authenticated',
  'swiftpress_transfer_batches.minimum_quantity(uuid)','EXECUTE'),
  'global threshold helper is not callable by browser roles');
SELECT is((SELECT count(*) FROM pg_auth_members m
  WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole
    AND m.roleid IN ('swiftpress_transfer_owner'::regrole,
                     'swiftpress_registered_order_owner'::regrole)),0::bigint,
  'installer owner-role SET grants were revoked');
SELECT ok(NOT has_table_privilege('authenticated','swiftpress_transfer_batches.requests','SELECT')
  AND NOT has_table_privilege('service_role','swiftpress_transfer_batches.requests','UPDATE'),
  'browser and service roles cannot mutate private batch rows');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_transfer_owner' AND prosecdef
  AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  FROM pg_proc WHERE oid='public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'::regprocedure),
  'batch RPC uses the existing protected transfer owner and fixed search path');
SELECT ok(NOT has_function_privilege('anon','public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)','EXECUTE')
  AND has_function_privilege('authenticated','public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)','EXECUTE'),
  'batch RPC is authenticated-only');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner' AND prosecdef
  AND provolatile='s' AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  FROM pg_proc WHERE oid='public.get_branch_tarpaulin_queue()'::regprocedure),
  'Tarpaulin queue owner/security/volatility/search-path are preserved');
SELECT ok((SELECT position('public.swiftpress_tarpaulin_inventory_preview(o.id)' in prosrc)>0
  FROM pg_proc WHERE oid='public.get_branch_tarpaulin_queue()'::regprocedure),
  'Tarpaulin queue calls only the read-only legacy-compatible inventory preview');
SELECT ok(NOT has_function_privilege('authenticated',
  'public.swiftpress_tarpaulin_inventory_preview(uuid)','EXECUTE'),
  'Tarpaulin private projection cannot be called directly by a customer');

-- This regression tests stock/queue behavior, not initial staff onboarding.
-- The later protected onboarding guard intentionally forces newly inserted
-- real branches inactive. Bootstrap only the synthetic fixture rows with the
-- trigger disabled within this ROLLBACK-only transaction, then immediately
-- restore it BEFORE any application RPC is exercised.
ALTER TABLE public.branches DISABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000278001','Correction 278 Source','Source',true),
 ('00000000-0000-4000-8000-000000278002','Correction 278 Destination','Destination',true);
ALTER TABLE public.branches ENABLE TRIGGER six_initial_branch_onboarding;
SELECT ok((SELECT tgenabled='O' FROM pg_trigger
  WHERE tgrelid='public.branches'::regclass AND tgname='six_initial_branch_onboarding'),
  'protected branch onboarding trigger restored before behavior checks');
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
 raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000278011','authenticated','authenticated',
  'corr278-source@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000278012','authenticated','authenticated',
  'corr278-destination@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000278011','Correction 278 Source Admin',
  'branch_admin','00000000-0000-4000-8000-000000278001',true),
 ('00000000-0000-4000-8000-000000278012','Correction 278 Destination Admin',
  'branch_admin','00000000-0000-4000-8000-000000278002',true);
INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,
 units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional)
VALUES
 ('00000000-0000-4000-8000-000000278021','corr278_a4_bond','Correction 278 A4 Bond','paper',
  'sheet','ream',500,1500,true,false),
 ('00000000-0000-4000-8000-000000278022','corr278_vinyl','Correction 278 Vinyl',
  'tarpaulin','square_foot',NULL,1,8,true,false);
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
SELECT b.id,i.id,0,i.default_minimum_threshold
FROM public.branches b CROSS JOIN public.inventory_items i
WHERE b.id IN ('00000000-0000-4000-8000-000000278001','00000000-0000-4000-8000-000000278002')
 AND i.id IN ('00000000-0000-4000-8000-000000278021','00000000-0000-4000-8000-000000278022')
ON CONFLICT(branch_id,inventory_item_id) DO NOTHING;
-- Branch thresholds deliberately differ: requests use the receiving branch's threshold.
UPDATE public.branch_inventory SET minimum_threshold=1000
WHERE branch_id='00000000-0000-4000-8000-000000278002'
 AND inventory_item_id='00000000-0000-4000-8000-000000278021';
UPDATE public.branch_inventory SET quantity_on_hand=CASE
 WHEN inventory_item_id='00000000-0000-4000-8000-000000278021' THEN 5000 ELSE 100 END
WHERE branch_id='00000000-0000-4000-8000-000000278001'
 AND inventory_item_id IN ('00000000-0000-4000-8000-000000278021','00000000-0000-4000-8000-000000278022');
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,
 quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES
 ('00000000-0000-4000-8000-000000278001','00000000-0000-4000-8000-000000278021',
  'system_adjustment',5000,0,5000,NULL,'corr278-source-stock-paper','Isolated test stock',
  '{"source":"correction_278_fixture"}'::jsonb),
 ('00000000-0000-4000-8000-000000278001','00000000-0000-4000-8000-000000278022',
  'system_adjustment',100,0,100,NULL,'corr278-source-stock-vinyl','Isolated test stock',
  '{"source":"correction_278_fixture"}'::jsonb);

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000278012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000278012',true);
SET LOCAL ROLE authenticated;
SELECT is(public.current_branch_id(),'00000000-0000-4000-8000-000000278002'::uuid,
  'receiving admin resolves to active synthetic branch under current staff authority');
SELECT ok(public.is_branch_admin_for('00000000-0000-4000-8000-000000278002'::uuid),
  'receiving admin authorization uses the protected operational-status function');
SELECT is((SELECT (x->>'min_request_quantity')::numeric FROM
  jsonb_array_elements(public.get_interbranch_stock_request_catalog()->'items') x
  WHERE x->>'id'='00000000-0000-4000-8000-000000278021'),2::numeric,
  'A4 bond paper uses the requesting-branch minimum of two reams');
SELECT is((SELECT (x->>'min_request_quantity')::numeric FROM
  jsonb_array_elements(public.get_interbranch_stock_request_catalog()->'items') x
  WHERE x->>'id'='00000000-0000-4000-8000-000000278022'),8::numeric,
  'Vinyl minimum is in its selected square-foot unit');
SELECT throws_ok($$SELECT public.request_interbranch_stock(
  '00000000-0000-4000-8000-000000278001',
  '00000000-0000-4000-8000-000000278021','ream',1,
  '00000000-0000-4000-8000-000000278101','Below requesting-branch minimum')$$,
  '22023',NULL::text,'legacy single-item RPC enforces requesting-branch minimum');
-- The existing protected single-item RPC accepts ONLY the configured request
-- unit (ream here). Base-unit substitution is rejected before the minimum check.
SELECT throws_ok($$SELECT public.request_interbranch_stock(
  '00000000-0000-4000-8000-000000278001',
  '00000000-0000-4000-8000-000000278021','sheet',3,
  '00000000-0000-4000-8000-000000278104','Below minimum as sheets')$$,
  'PT409',NULL::text,'base-unit substitution cannot bypass the configured reporting unit');
SELECT throws_ok($$SELECT public.request_interbranch_stock_batch(
  '00000000-0000-4000-8000-000000278001',
  '[{"item_id":"00000000-0000-4000-8000-000000278021","unit":"ream","quantity":"3"},
    {"item_id":"00000000-0000-4000-8000-000000278022","unit":"square_foot","quantity":"7"}]'::jsonb,
  '00000000-0000-4000-8000-000000278102','Should rollback')$$,
  '22023',NULL::text,'invalid second item rolls back first item atomically');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.interbranch_stock_requests
  WHERE id=extensions.uuid_generate_v5('00000000-0000-4000-8000-000000278102',
    '00000000-0000-4000-8000-000000278021')),0::bigint,
  'failed batch leaves no successful first child');
SELECT is((SELECT count(*) FROM swiftpress_transfer_batches.requests
  WHERE id='00000000-0000-4000-8000-000000278102'),0::bigint,
  'failed batch leaves no parent identity');

SET LOCAL ROLE authenticated;
SELECT is(jsonb_array_length(public.request_interbranch_stock_batch(
  '00000000-0000-4000-8000-000000278001',
  '[{"item_id":"00000000-0000-4000-8000-000000278021","unit":"ream","quantity":"3"},
    {"item_id":"00000000-0000-4000-8000-000000278022","unit":"square_foot","quantity":"8"}]'::jsonb,
  '00000000-0000-4000-8000-000000278103','One shared reason')->'items'),2,
  'two valid items are created in one batch');
SELECT is(jsonb_array_length(public.request_interbranch_stock_batch(
  '00000000-0000-4000-8000-000000278001',
  '[{"item_id":"00000000-0000-4000-8000-000000278021","unit":"ream","quantity":"3"},
    {"item_id":"00000000-0000-4000-8000-000000278022","unit":"square_foot","quantity":"8"}]'::jsonb,
  '00000000-0000-4000-8000-000000278103','One shared reason')->'items'),2,
  'retry of same batch returns prior result');
SELECT throws_ok($$SELECT public.request_interbranch_stock_batch(
  '00000000-0000-4000-8000-000000278001',
  '[{"item_id":"00000000-0000-4000-8000-000000278021","unit":"ream","quantity":"4"}]'::jsonb,
  '00000000-0000-4000-8000-000000278103','One shared reason')$$,
  '23505',NULL::text,'same batch identifier cannot be reused with changed items');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.interbranch_stock_requests WHERE id IN (
  extensions.uuid_generate_v5('00000000-0000-4000-8000-000000278103',
    '00000000-0000-4000-8000-000000278021'),
  extensions.uuid_generate_v5('00000000-0000-4000-8000-000000278103',
    '00000000-0000-4000-8000-000000278022'))),2::bigint,
  'successful batch creates exactly two immutable child requests');
SELECT is((SELECT count(*) FROM public.interbranch_stock_events WHERE transfer_id IN (
  extensions.uuid_generate_v5('00000000-0000-4000-8000-000000278103',
    '00000000-0000-4000-8000-000000278021'),
  extensions.uuid_generate_v5('00000000-0000-4000-8000-000000278103',
    '00000000-0000-4000-8000-000000278022'))),2::bigint,
  'batch replay creates no duplicate request events');
SELECT is((SELECT sum(quantity_on_hand) FROM public.branch_inventory WHERE
 branch_id IN ('00000000-0000-4000-8000-000000278001','00000000-0000-4000-8000-000000278002')
 AND inventory_item_id IN ('00000000-0000-4000-8000-000000278021','00000000-0000-4000-8000-000000278022')),5100::numeric,
 'request creation leaves source and destination inventory unchanged');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000278012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000278012',true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_interbranch_stock_requests()) record
  WHERE record->>'batch_id'='00000000-0000-4000-8000-000000278103'),2::bigint,
  'branch history displays two inventory lines under one request group');
RESET ROLE;
SELECT ok((SELECT relrowsecurity FROM pg_class
  WHERE oid='swiftpress_transfer_batches.lines'::regclass),
  'private grouped transfer mapping enforces RLS');
SELECT ok(NOT has_table_privilege('authenticated','swiftpress_transfer_batches.lines','SELECT')
  AND NOT has_table_privilege('service_role','swiftpress_transfer_batches.lines','SELECT'),
  'group mapping is not directly exposed to browser or service role');
SELECT is((SELECT count(*) FROM swiftpress_transfer_batches.lines WHERE
  batch_id='00000000-0000-4000-8000-000000278103'),2::bigint,
  'multi-item request records two immutable lines for one request');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner'
  FROM pg_proc WHERE oid='public.get_interbranch_stock_request_catalog()'::regprocedure),
  'new stock catalog runs under existing registered-order owner');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_registered_order_owner'
  FROM pg_proc WHERE oid='public.swiftpress_tarpaulin_inventory_preview(uuid)'::regprocedure),
  'Tarpaulin preview uses the existing restricted order owner');
SELECT ok((SELECT pg_get_userbyid(proowner)='postgres' AND prosecdef
  AND provolatile='i' AND proisstrict
  FROM pg_proc WHERE oid='swiftpress_transfer_batches.child_id(uuid,uuid)'::regprocedure),
  'batch child ID is supplied by a private fixed-purpose immutable definer');
SELECT ok(NOT has_schema_privilege('swiftpress_transfer_owner','extensions','USAGE')
  AND has_function_privilege('swiftpress_transfer_owner',
    'swiftpress_transfer_batches.child_id(uuid,uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated',
    'swiftpress_transfer_batches.child_id(uuid,uuid)','EXECUTE'),
  'child ID adapter does not widen extensions or browser privileges');
-- Validate child UUID determinism through the authorized batch RPC and the
-- immutable child records above, never by directly entering the private schema
-- as postgres (the schema intentionally does not grant postgres USAGE).
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_transfer_owner'
  AND position('swiftpress_transfer_batches.lines' IN prosrc)>0
  FROM pg_proc WHERE oid='public.get_interbranch_stock_requests()'::regprocedure),
  'transfer history exposes grouped line mapping under existing transfer role');
SELECT ok(NOT has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
  AND NOT has_schema_privilege('swiftpress_registered_order_owner','public','CREATE'),
  'temporary schema creation grants are not retained');
SELECT * FROM finish();
ROLLBACK;
