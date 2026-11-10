-- Correction #1: isolated, rollback-only branch-specific safe transfer regression.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_transfer_owner' AND prosecdef
 AND proconfig=ARRAY['search_path=pg_catalog']::text[]
 FROM pg_proc WHERE oid='public.get_interbranch_stock_request_availability(uuid)'::regprocedure),
 'authoritative source availability belongs to the protected transfer owner');
SELECT ok(NOT has_function_privilege('anon','public.get_interbranch_stock_request_availability(uuid)','EXECUTE')
 AND has_function_privilege('authenticated','public.get_interbranch_stock_request_availability(uuid)','EXECUTE')
 AND NOT has_function_privilege('authenticated',
 'swiftpress_transfer_batches.minimum_quantity_for_branch(uuid,uuid)','EXECUTE'),
 'only an authorized app RPC can expose safe stock bounds');
SELECT ok((SELECT prosecdef AND pg_get_userbyid(proowner)='swiftpress_transfer_owner'
 FROM pg_proc WHERE oid='swiftpress_transfer_batches.enforce_minimum()'::regprocedure),
 'insert trigger retains protected owner');

-- Bootstrap synthetic branches and actors with their onboarding guard restored.
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin'::public.user_role AND is_active;
ALTER TABLE public.branches DISABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000282001','Safe Source','Fixture Source',true),
 ('00000000-0000-4000-8000-000000282002','Safe Receiver','Fixture Receiver',true);
ALTER TABLE public.branches ENABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
 ('00000000-0000-4000-8000-000000282011','authenticated','authenticated','safe282-source@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000282012','authenticated','authenticated','safe282-receiver@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000282011','Safe Source Admin','branch_admin','00000000-0000-4000-8000-000000282001',true),
 ('00000000-0000-4000-8000-000000282012','Safe Receiver Admin','branch_admin','00000000-0000-4000-8000-000000282002',true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;
INSERT INTO public.inventory_items(id,code,display_name,category,base_unit,reporting_unit,units_per_reporting_unit,default_minimum_threshold,is_active,is_provisional)
VALUES
 ('00000000-0000-4000-8000-000000282021','qa282_reams','Safe Test Reams','paper','sheet','ream',500,1000,true,false),
 ('00000000-0000-4000-8000-000000282022','qa282_vinyl','Safe Test Vinyl','tarpaulin','square_foot',NULL,1,10,true,false);
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold) VALUES
 ('00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282021',5000,1000),
 ('00000000-0000-4000-8000-000000282002','00000000-0000-4000-8000-000000282021',0,1500),
 ('00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282022',20,10),
 ('00000000-0000-4000-8000-000000282002','00000000-0000-4000-8000-000000282022',0,8)
ON CONFLICT(branch_id,inventory_item_id) DO UPDATE
  SET quantity_on_hand=EXCLUDED.quantity_on_hand, minimum_threshold=EXCLUDED.minimum_threshold;
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
 quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES
 ('00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282021',
 'system_adjustment',5000,0,5000,NULL,'qa282-opening-paper','Safe test opening','{"source":"qa282"}'),
 ('00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282022',
 'system_adjustment',20,0,20,NULL,'qa282-opening-vinyl','Safe test opening','{"source":"qa282"}');

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000282012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000282012',true);
SET LOCAL ROLE authenticated;
SELECT is((SELECT (item->>'min_request_quantity')::numeric FROM
 jsonb_array_elements(public.get_interbranch_stock_request_catalog()->'items') item
 WHERE item->>'id'='00000000-0000-4000-8000-000000282021'),3::numeric,
 'receiving branch threshold 1500 sheets creates a three-ream minimum');
SELECT is((SELECT (item->>'max_request_quantity')::numeric FROM
 jsonb_array_elements(public.get_interbranch_stock_request_availability('00000000-0000-4000-8000-000000282001')->'items') item
 WHERE item->>'item_id'='00000000-0000-4000-8000-000000282021'),7::numeric,
 'source 5000 sheets retains 1000-sheet threshold plus 500-sheet allowance');
SELECT is((SELECT (item->>'source_stock')::numeric FROM
 jsonb_array_elements(public.get_interbranch_stock_request_availability('00000000-0000-4000-8000-000000282001')->'items') item
 WHERE item->>'item_id'='00000000-0000-4000-8000-000000282021'),10::numeric,
 'source stock is presented in ten whole reams');
SELECT throws_ok($$SELECT public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282021','ream',2,
 '00000000-0000-4000-8000-000000282101','Below local minimum')$$,
 '22023',NULL::text,'single requests below receiving minimum are rejected');
SELECT throws_ok($$SELECT public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282021','ream',8,
 '00000000-0000-4000-8000-000000282102','Exceeds source allowance')$$,
 '22023',NULL::text,'single requests cannot deplete the one-unit source safety buffer');
SELECT throws_ok($$SELECT public.request_interbranch_stock_batch(
 '00000000-0000-4000-8000-000000282001',
 '[{"item_id":"00000000-0000-4000-8000-000000282021","unit":"ream","quantity":"3"},
   {"item_id":"00000000-0000-4000-8000-000000282022","unit":"square_foot","quantity":"10"}]'::jsonb,
 '00000000-0000-4000-8000-000000282103','Reject entire batch')$$,
 '22023',NULL::text,'invalid second item aborts the entire batch');
RESET ROLE;
SELECT is((SELECT count(*) FROM swiftpress_transfer_batches.requests
 WHERE id='00000000-0000-4000-8000-000000282103'),0::bigint,
 'failed batch leaves no private parent');
SELECT is((SELECT count(*) FROM public.interbranch_stock_requests
 WHERE id=extensions.uuid_generate_v5('00000000-0000-4000-8000-000000282103',
 '00000000-0000-4000-8000-000000282021')),0::bigint,
 'failed batch leaves no successful first child');

SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282021','ream',7,
 '00000000-0000-4000-8000-000000282104','Safe request one')->>'status'),'requested',
 'first complete request is accepted without reserving stock');
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282021','ream',7,
 '00000000-0000-4000-8000-000000282105','Safe request two')->>'status'),'requested',
 'second pending request does not reserve stock early');
RESET ROLE;
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000282011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000282011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.decide_interbranch_stock('00000000-0000-4000-8000-000000282104',
 'approve',7,'00000000-0000-4000-8000-000000282106',NULL)->>'status'),'settled',
 'first approval consumes only safe transferable source stock');
SELECT is((public.decide_interbranch_stock('00000000-0000-4000-8000-000000282105',
 'approve',7,'00000000-0000-4000-8000-000000282107',NULL)->>'status'),'rejected',
 'second pending approval is rejected once safety stock is reached');
SELECT is((public.decide_interbranch_stock('00000000-0000-4000-8000-000000282105',
 'approve',7,'00000000-0000-4000-8000-000000282107',NULL)->>'rejection_code'),'INSUFFICIENT_STOCK',
 'duplicate decision replays the same safe-stock rejection');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000282001'
 AND inventory_item_id='00000000-0000-4000-8000-000000282021'),1500::numeric,
 'source retains its 1000-sheet threshold plus 500-sheet allowance');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000282002'
 AND inventory_item_id='00000000-0000-4000-8000-000000282021'),3500::numeric,
 'destination receives only one approved full transfer');
SELECT is((SELECT count(*) FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000282105'),0::bigint,
 'rejected second approval creates no stock movement');
SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000282012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000282012',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000282001','00000000-0000-4000-8000-000000282021','ream',3,
 '00000000-0000-4000-8000-000000282108','Source safety exhausted')$$,
 '22023',NULL::text,'source above threshold but lacking safe allowance is unavailable');
RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
