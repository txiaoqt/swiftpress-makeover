-- Permanent Regression 292: protected physical transfer provenance/receipt lifecycle.
-- Requires canonical migration 20261201182000_protected_interbranch_package_provenance.sql.
-- Run ONLY on isolated, physically seeded disposable PostgreSQL, with Realtime
-- partition routing provisioned by the local authorized Realtime owner.
-- This rollback-only regression never changes a hosted database.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

-- Test only the protected inventory/transfer transaction and receipt
-- evidence. Realtime partition provisioning belongs to Supabase's Realtime
-- owner, not to the non-superuser "postgres" QA role. Never attempt to CREATE
-- child partitions in the protected realtime schema or borrow its privileges.
-- Existing MR-05 invalidation is best-effort: swiftpress_mr05_emit() catches
-- Realtime delivery errors and emits a WARNING, without rolling back stock.
-- Delivery/partition lifecycle must be tested separately by its real owner.
SELECT ok(to_regclass('realtime.messages') IS NOT NULL,
  'Supabase Realtime parent exists; QA does not mutate protected partitions');


SELECT ok(to_regclass('swiftpress_inventory_packages.transfer_provenance') IS NOT NULL,
 'private immutable transfer provenance table exists');
SELECT ok((SELECT relrowsecurity FROM pg_class
 WHERE oid='swiftpress_inventory_packages.transfer_provenance'::regclass),
 'physical manifests use RLS');
SELECT ok(NOT has_table_privilege('authenticated',
 'swiftpress_inventory_packages.transfer_provenance','SELECT')
 AND NOT has_table_privilege('authenticated',
 'swiftpress_inventory_packages.transfer_provenance','INSERT')
 AND NOT has_table_privilege('authenticated',
 'swiftpress_inventory_packages.transfer_provenance','UPDATE'),
 'authenticated cannot read or mutate protected physical manifest rows');
SELECT ok(NOT has_function_privilege('anon',
 'public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)','EXECUTE')
 AND has_function_privilege('authenticated',
 'public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)','EXECUTE')
 AND NOT has_function_privilege('anon',
 'public.confirm_interbranch_package_receipt(uuid,uuid,jsonb,bigint)','EXECUTE'),
 'only authenticated protected RPC calls are exposed');
SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner'
  AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
 FROM pg_proc WHERE oid=
 'public.approve_interbranch_stock_with_packages(uuid,numeric,uuid,text,jsonb,bigint)'::regprocedure),
 'approval owns and fixes protected package execution search path');
SELECT ok(NOT has_schema_privilege('swiftpress_super_admin_inventory_owner','public','CREATE'),
 'DDL public CREATE is revoked after migration');
SELECT ok(NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.branches','REFERENCES')
 AND NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.profiles','REFERENCES')
 AND NOT has_table_privilege('swiftpress_super_admin_inventory_owner','public.inventory_items','REFERENCES'),
 'temporary FK REFERENCES are fully revoked');

-- Synthetic isolated fixture: branch admins can authenticate, but SQL fixture
-- bootstrapping uses explicit postgres rights; final ROLLBACK removes every row.
ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin'::public.user_role AND is_active;
ALTER TABLE public.branches DISABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO public.branches(id,name,address,is_active) VALUES
 ('00000000-0000-4000-8000-000000292001','QA Package Source','Isolated only',true),
 ('00000000-0000-4000-8000-000000292002','QA Package Destination','Isolated only',true);
ALTER TABLE public.branches ENABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
 raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('00000000-0000-4000-8000-000000292011','authenticated','authenticated',
 'qa292-source@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000292012','authenticated','authenticated',
 'qa292-dest@example.invalid','',now(),'{}','{}',now(),now()),
 ('00000000-0000-4000-8000-000000292013','authenticated','authenticated',
 'qa292-super@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active) VALUES
 ('00000000-0000-4000-8000-000000292011','QA Source Admin','branch_admin',
 '00000000-0000-4000-8000-000000292001',true),
 ('00000000-0000-4000-8000-000000292012','QA Destination Admin','branch_admin',
 '00000000-0000-4000-8000-000000292002',true),
 ('00000000-0000-4000-8000-000000292013','QA Super Admin','super_admin',NULL,true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;

-- Reuse actual supported physical Bond inventory identity. The real conversion
-- is 500 sheets per ream; no duplicate catalog identity is introduced.
SELECT set_config('qa292.item',id::text,true) FROM public.inventory_items
 WHERE code='a4_bond_paper' AND is_active AND base_unit='sheet'
  AND reporting_unit='ream' AND units_per_reporting_unit=500;
SELECT ok(current_setting('qa292.item',true) IS NOT NULL,
 'supported physical Bond identity exists in baseline');

INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold) VALUES
 ('00000000-0000-4000-8000-000000292001',current_setting('qa292.item')::uuid,0,1),
 ('00000000-0000-4000-8000-000000292002',current_setting('qa292.item')::uuid,0,1)
ON CONFLICT(branch_id,inventory_item_id) DO NOTHING;
UPDATE public.branch_inventory SET quantity_on_hand=2000,minimum_threshold=1
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND inventory_item_id=current_setting('qa292.item')::uuid;
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
 quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000292001',current_setting('qa292.item')::uuid,
 'manual_restock',2000,0,2000,'00000000-0000-4000-8000-000000292011',
 'qa292-source-opening','Isolated unopened physical reams',
 '{"source":"physical_inventory_restock","selected_unit":"ream","selected_quantity":"4","trusted_conversion":"500"}'::jsonb);
UPDATE public.branch_inventory SET quantity_on_hand=500,minimum_threshold=1
 WHERE branch_id='00000000-0000-4000-8000-000000292002'
 AND inventory_item_id=current_setting('qa292.item')::uuid;
INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
 quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
VALUES('00000000-0000-4000-8000-000000292002',current_setting('qa292.item')::uuid,
 'manual_restock',500,0,500,'00000000-0000-4000-8000-000000292012',
 'qa292-destination-opening','Isolated unopened physical ream',
 '{"source":"physical_inventory_restock","selected_unit":"ream","selected_quantity":"1","trusted_conversion":"500"}'::jsonb);

SELECT ok((SELECT verified FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid)
 AND (SELECT verified FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292002'
 AND item_id=current_setting('qa292.item')::uuid),
 'trusted physical restock starts with verified source and destination');

SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000292001',current_setting('qa292.item')::uuid,
 'ream',1,'00000000-0000-4000-8000-000000292101','QA source transfer')->>'status'),
 'requested','receiver creates ordinary 1-ream request without changing balances');
RESET ROLE;

SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292011',true);
SET LOCAL ROLE authenticated;
SELECT ok((public.get_interbranch_package_source_choices(
 '00000000-0000-4000-8000-000000292101')->>'eligible')::boolean,
 'source admin can inspect protected verified source batch choices');
RESET ROLE;
SELECT set_config('qa292.batch',(SELECT id::text FROM swiftpress_inventory_packages.batches
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid
 ORDER BY id LIMIT 1),true);
SELECT ok(current_setting('qa292.batch',true) IS NOT NULL,'actual original batch identifier available');
SELECT set_config('qa292.sourcever',(SELECT version::text FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid),true);
SELECT ok(current_setting('qa292.sourcever',true) IS NOT NULL,'source package version captured BEFORE approval');

-- Prove unauthorised receiver cannot approve source manifest.
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292012',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format($call$SELECT public.approve_interbranch_stock_with_packages(
 %L,1,%L,NULL,%L::jsonb,current_setting('qa292.sourcever')::bigint)$call$,
 '00000000-0000-4000-8000-000000292101',
 '00000000-0000-4000-8000-000000292102',
 jsonb_build_array(jsonb_build_object('batch_id',current_setting('qa292.batch'),
    'unopened','1','opened_base','0'))::text),
 '42501',NULL::text,'destination cannot author source physical dispatch');
RESET ROLE;

SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292011',true);
SET LOCAL ROLE authenticated;

-- A direct authenticated legacy approval must not bypass actual package proof.
SELECT throws_ok($legacy$
 SELECT public.decide_interbranch_stock(
  '00000000-0000-4000-8000-000000292101','approve',1,
  '00000000-0000-4000-8000-000000292198',NULL)
$legacy$,'PT409',NULL::text,
 'authenticated direct legacy approval cannot bypass physical-package proof');
RESET ROLE;
SELECT ok((SELECT count(*)=0 FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000292101'),
 'rejected legacy approval leaves quantity ledger unchanged');
SELECT ok((SELECT count(*)=0 FROM swiftpress_inventory_packages.transfer_decision_authority),
 'no transaction-scoped authority can be supplied by a direct client');
SELECT ok(NOT has_table_privilege('authenticated',
 'swiftpress_inventory_packages.transfer_decision_authority','INSERT')
 AND NOT has_table_privilege('authenticated',
 'swiftpress_inventory_packages.transfer_decision_authority','SELECT'),
 'authenticated cannot inject or read package-transfer authorization');

SET LOCAL ROLE authenticated;
SELECT throws_ok(format($bad$SELECT public.approve_interbranch_stock_with_packages(
 %L,1,%L,NULL,%L::jsonb,current_setting('qa292.sourcever')::bigint)$bad$,
 '00000000-0000-4000-8000-000000292101',
 '00000000-0000-4000-8000-000000292102',
 jsonb_build_array(jsonb_build_object('batch_id',current_setting('qa292.batch'),
    'unopened','1','opened_base','1'))::text),
 'PT409',NULL::text,'unavailable opened physical stock cannot move stock');

SELECT throws_ok(format($stale$SELECT public.approve_interbranch_stock_with_packages(
 %L,1,%L,NULL,%L::jsonb,current_setting('qa292.sourcever')::bigint+1)$stale$,
 '00000000-0000-4000-8000-000000292101',
 '00000000-0000-4000-8000-000000292109',
 jsonb_build_array(jsonb_build_object('batch_id',current_setting('qa292.batch'),
    'unopened','1','opened_base','0'))::text),
 'PT409',NULL::text,'stale source package version cannot approve stock');

SELECT is((public.approve_interbranch_stock_with_packages(
 '00000000-0000-4000-8000-000000292101',1,
 '00000000-0000-4000-8000-000000292102',NULL,
 jsonb_build_array(jsonb_build_object('batch_id',current_setting('qa292.batch'),
 'unopened','1','opened_base','0')),current_setting('qa292.sourcever')::bigint)->>'status'),
 'settled','source-verified actual sealed manifest settles legacy quantity exactly once');
SELECT is((public.approve_interbranch_stock_with_packages(
 '00000000-0000-4000-8000-000000292101',1,
 '00000000-0000-4000-8000-000000292102',NULL,
 jsonb_build_array(jsonb_build_object('batch_id',current_setting('qa292.batch'),
 'unopened','1','opened_base','0')),current_setting('qa292.sourcever')::bigint)->>'status'),
 'settled','same physical approval identifier replays without duplicate movement');
SELECT throws_ok(format($different$SELECT public.approve_interbranch_stock_with_packages(
 %L,1,%L,NULL,%L::jsonb,current_setting('qa292.sourcever')::bigint)$different$,
 '00000000-0000-4000-8000-000000292101',
 '00000000-0000-4000-8000-000000292102',
 jsonb_build_array(jsonb_build_object('batch_id',current_setting('qa292.batch'),
    'unopened','0','opened_base','500'))::text),
 '23505',NULL::text,'replayed dispatch operation cannot change package manifest');

RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
  AND inventory_item_id=current_setting('qa292.item')::uuid),
 1500::numeric,'source stock balance decreases exactly 500 sheets');
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000292002'
  AND inventory_item_id=current_setting('qa292.item')::uuid),
 1000::numeric,'destination stock balance increases exactly 500 sheets');
SELECT ok((SELECT verified FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid),
 'verified source physical reams remain verified after manifest-backed dispatch');
SELECT ok(NOT (SELECT verified FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292002'
 AND item_id=current_setting('qa292.item')::uuid),
 'destination stays unverified until real physical receipt confirmation');
SELECT is((SELECT count(*)::integer FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000292101'),
 2,'exactly two atomic stock movements preserved');
SELECT is((SELECT sum(quantity_delta) FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000292101'),
 0::numeric,'legacy atomic transfer still conserves stock');

-- Receiver confirms physical contents; do NOT transfer quantity a second time.
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292012',true);
SET LOCAL ROLE authenticated;
SELECT ok((public.get_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292101')->>'status')='awaiting_receipt',
 'destination sees pending protected physical receipt');

SELECT throws_ok(format($mismatch$SELECT public.confirm_interbranch_package_receipt(
 %L,%L,'[]'::jsonb,(public.get_interbranch_package_receipt(%L)->>'expected_version')::bigint)$mismatch$,
 '00000000-0000-4000-8000-000000292101',
 '00000000-0000-4000-8000-000000292104',
 '00000000-0000-4000-8000-000000292101'),
 'PT409',NULL::text,'recipient mismatch never certifies physical packages');

SELECT is((public.confirm_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292101',
 '00000000-0000-4000-8000-000000292103',
 public.get_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292101')->'packages',
 (public.get_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292101')->>'expected_version')::bigint)->>'receipt_status'),
 'verified','receiver-confirmed matching sealed package restores destination verification');
SELECT ok((public.confirm_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292101',
 '00000000-0000-4000-8000-000000292103',
 public.get_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292101')->'packages',
 (public.get_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292101')->>'expected_version')::bigint)->>'already_applied')::boolean,
 'confirmed recipient operation replays without duplicating packages or movements');

RESET ROLE;
SELECT ok((SELECT verified FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292002'
 AND item_id=current_setting('qa292.item')::uuid),
 'destination fully verified only after receipt attestation');
SELECT is((SELECT count(*)::integer FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000292101'),
 2,'package receipt verification creates NO duplicate stock movement');
SELECT is((SELECT count(*)::integer FROM swiftpress_inventory_packages.transfer_provenance
 WHERE transfer_id='00000000-0000-4000-8000-000000292101'
 AND receipt_status='verified'),1,'one immutable physical receipt result recorded');

-- Second independent transfer: real receiver can report missing physical
-- packages; source cannot report on behalf of the receiver. No stock changes
-- are performed by the discrepancy operation.
SELECT set_config('qa292.secondbatch',(SELECT id::text
 FROM swiftpress_inventory_packages.batches WHERE
 branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid
 AND epoch=(SELECT epoch FROM swiftpress_inventory_packages.scopes
   WHERE branch_id='00000000-0000-4000-8000-000000292001'
   AND item_id=current_setting('qa292.item')::uuid)
 ORDER BY id LIMIT 1),true);
SELECT set_config('qa292.secondver',(SELECT version::text
 FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid),true);
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000292001',current_setting('qa292.item')::uuid,
 'ream',1,'00000000-0000-4000-8000-000000292121','QA discrepancy transfer')->>'status'),
 'requested','receiver can request a separate discrepancy-case ream');
RESET ROLE;
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.approve_interbranch_stock_with_packages(
 '00000000-0000-4000-8000-000000292121',1,
 '00000000-0000-4000-8000-000000292122',NULL,
 jsonb_build_array(jsonb_build_object('batch_id',current_setting('qa292.secondbatch'),
 'unopened','1','opened_base','0')),current_setting('qa292.secondver')::bigint)->>'status'),
 'settled','second manifest-backed transfer settles once');
SELECT throws_ok(format($bad$SELECT public.report_interbranch_package_discrepancy(
 %L,%L,'[]'::jsonb,'Received no packages, physical delivery discrepancy',
 (SELECT destination_scope_version FROM swiftpress_inventory_packages.transfer_provenance
 WHERE transfer_id=%L::uuid))$bad$,
 '00000000-0000-4000-8000-000000292121',
 '00000000-0000-4000-8000-000000292123',
 '00000000-0000-4000-8000-000000292121'),
 '42501',NULL::text,'source cannot report recipient discrepancy');
RESET ROLE;
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292012',true);
SET LOCAL ROLE authenticated;
SELECT throws_ok(format($equal$SELECT public.report_interbranch_package_discrepancy(
 %L,%L,%L::jsonb,'I inspected and received the sealed package',
 (public.get_interbranch_package_receipt(%L)->>'expected_version')::bigint)$equal$,
 '00000000-0000-4000-8000-000000292121',
 '00000000-0000-4000-8000-000000292123',
 '[{"capacity":"500","remaining":"500","count":"1","unopened":true,"unit":"ream"}]',
 '00000000-0000-4000-8000-000000292121'),
 'PT409',NULL::text,
 'identical actual packages cannot become a false discrepancy merely by JSON string typing');
SELECT is((public.report_interbranch_package_discrepancy(
 '00000000-0000-4000-8000-000000292121',
 '00000000-0000-4000-8000-000000292123','[]'::jsonb,
 'Actual delivery contained zero packages at receiving desk',
 (public.get_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292121')->>'expected_version')::bigint)->>'receipt_status'),
 'discrepancy_reported','recipient missing-package discrepancy is durably recorded');
SELECT ok((public.report_interbranch_package_discrepancy(
 '00000000-0000-4000-8000-000000292121',
 '00000000-0000-4000-8000-000000292123','[]'::jsonb,
 'Actual delivery contained zero packages at receiving desk',
 (public.get_interbranch_package_receipt(
 '00000000-0000-4000-8000-000000292121')->>'expected_version')::bigint)->>'already_applied')::boolean,
 'same discrepancy operation replays without a duplicate');
SELECT throws_ok(format($same$SELECT public.confirm_interbranch_package_receipt(
 %L,%L,(public.get_interbranch_package_receipt(%L)->'packages'),
 (public.get_interbranch_package_receipt(%L)->>'expected_version')::bigint)$same$,
 '00000000-0000-4000-8000-000000292121',
 '00000000-0000-4000-8000-000000292124',
 '00000000-0000-4000-8000-000000292121',
 '00000000-0000-4000-8000-000000292121'),
 '23505',NULL::text,'discrepancy cannot be falsely confirmed as an accepted physical receipt');
RESET ROLE;
SELECT is((SELECT count(*)::integer FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000292121'),
 2,'discrepancy report never adds a third stock movement');
SELECT is((SELECT count(*)::integer FROM swiftpress_inventory_packages.transfer_provenance
 WHERE transfer_id='00000000-0000-4000-8000-000000292121'
 AND receipt_status='discrepancy_reported'
 AND discrepancy_packages='[]'::jsonb
 AND discrepancy_reason='Actual delivery contained zero packages at receiving desk'),
 1,'physical discrepancy evidence is persisted in protected transfer provenance');
SELECT ok(NOT (SELECT verified FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292002'
 AND item_id=current_setting('qa292.item')::uuid),
 'discrepancy leaves physical destination packages Unverified');


-- Return from a legacy dispatched/in-transit transfer. The new protected
-- wrapper must settle quantities exactly once and reconcile the physically
-- counted entire source inventory, even when legacy dispatch made it unknown.
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292013","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292013',true);
SET LOCAL ROLE authenticated;
SELECT is((public.restock_physical_inventory_unit(
 '00000000-0000-4000-8000-000000292001',current_setting('qa292.item')::uuid,
 'ream',1,'00000000-0000-4000-8000-000000292130',
 'Isolated actual physical return preparation')->>'quantity_on_hand')::numeric,
 1500::numeric,'trusted source stock restock permits the staged return fixture');
RESET ROLE;

SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292012","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292012',true);
SET LOCAL ROLE authenticated;
SELECT is((public.request_interbranch_stock(
 '00000000-0000-4000-8000-000000292001',current_setting('qa292.item')::uuid,
 'ream',1,'00000000-0000-4000-8000-000000292131',
 'Fixture request for physical return')->>'status'),'requested',
 'recipient creates return fixture request within safe stock bounds');
RESET ROLE;
-- Only the isolated postgres QA setup may prepare this legacy approved status;
-- no live Branch Admin or browser path writes transfer state this way.
UPDATE public.interbranch_stock_requests
 SET status='approved',approved_base=500
 WHERE id='00000000-0000-4000-8000-000000292131';
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292011',true);
SELECT is((public.dispatch_interbranch_stock(
 '00000000-0000-4000-8000-000000292131',
 '00000000-0000-4000-8000-000000292132')->>'status'),
 'dispatched','legacy source dispatch creates in-transit stock with unknown package composition');
SELECT ok(NOT (SELECT verified FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid),
 'legacy dispatch remains Unverified until actual physical count');
SET LOCAL ROLE authenticated;
SELECT throws_ok($branch_return$SELECT public.get_interbranch_package_return_context(
 '00000000-0000-4000-8000-000000292131')$branch_return$,
 '42501',NULL::text,'source Branch Admin cannot read Super Admin return context');
SELECT throws_ok($branch_return$SELECT public.settle_interbranch_package_return(
 '00000000-0000-4000-8000-000000292131',500,
 '00000000-0000-4000-8000-000000292133',
 'Actual physical return needs package evidence','qa292:physical-return',1000,0,
 '[]'::jsonb,'Branch actor must never authorize a physical return.',
 '00000000-0000-4000-8000-000000292134')$branch_return$,
 '42501',NULL::text,'source Branch Admin cannot authorize protected physical return');
RESET ROLE;

SELECT set_config('qa292.returnver',(SELECT version::text
 FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid),true);
SELECT set_config('request.jwt.claims',
 '{"sub":"00000000-0000-4000-8000-000000292013","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000292013',true);
SELECT throws_ok($direct$SELECT public.settle_interbranch_stock_exception(
 '00000000-0000-4000-8000-000000292131','return',500,
 '00000000-0000-4000-8000-000000292133',
 'Actual physical return needs package evidence','qa292:physical-return')$direct$,
 'PT409',NULL::text,'direct legacy physical return cannot bypass full post-return package count');
SET LOCAL ROLE authenticated;
SELECT ok((public.get_interbranch_package_return_context(
 '00000000-0000-4000-8000-000000292131')->>'eligible')::boolean,
 'active Super Admin can read protected physical return context through RLS');
SELECT throws_ok(format($stale_return$SELECT public.settle_interbranch_package_return(
 '00000000-0000-4000-8000-000000292131',500,
 '00000000-0000-4000-8000-000000292133',
 'Actual physical return needs package evidence','qa292:physical-return',1000,%s,
 '[{"unit":"ream","capacity":500,"count":3,"remaining":500,"unopened":true}]'::jsonb,
 'I physically counted three unopened 500-sheet reams after this authorized return.',
 '00000000-0000-4000-8000-000000292134')$stale_return$,
 current_setting('qa292.returnver')::bigint+1),
 'PT409',NULL::text,'stale physical return version cannot credit stock');
SELECT throws_ok(format($bad_return$SELECT public.settle_interbranch_package_return(
 '00000000-0000-4000-8000-000000292131',500,
 '00000000-0000-4000-8000-000000292133',
 'Actual physical return needs package evidence','qa292:physical-return',1000,%s,
 '[{"unit":"ream","capacity":500,"count":2,"remaining":500,"unopened":true}]'::jsonb,
 'This deliberately incomplete count must roll back the entire physical return.',
 '00000000-0000-4000-8000-000000292134')$bad_return$,
 current_setting('qa292.returnver')::bigint),
 '22023',NULL::text,'invalid post-return package count rolls back stock settlement');
RESET ROLE;
SELECT ok((SELECT quantity_on_hand=1000 FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND inventory_item_id=current_setting('qa292.item')::uuid)
 AND NOT EXISTS(SELECT FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000292131'
 AND transaction_type='transfer_return')
 AND NOT EXISTS(SELECT FROM swiftpress_inventory_packages.transfer_return_authority),
 'failed physical returns preserve source balance, ledger and private authority');
SET LOCAL ROLE authenticated;
SELECT ok((public.settle_interbranch_package_return(
 '00000000-0000-4000-8000-000000292131',500,
 '00000000-0000-4000-8000-000000292133',
 'Actual physical return needs package evidence','qa292:physical-return',
 1000,current_setting('qa292.returnver')::bigint,
 '[{"unit":"ream","capacity":500,"count":3,"remaining":500,"unopened":true}]'::jsonb,
 'I physically counted three unopened 500-sheet reams after this authorized return.',
 '00000000-0000-4000-8000-000000292134')->>'source_package_verified')::boolean,
 'protected physical return atomically reconciles all 1500 sheets as 3 actual unopened reams');
SELECT ok((public.settle_interbranch_package_return(
 '00000000-0000-4000-8000-000000292131',500,
 '00000000-0000-4000-8000-000000292133',
 'Actual physical return needs package evidence','qa292:physical-return',
 1000,current_setting('qa292.returnver')::bigint,
 '[{"unit":"ream","capacity":500,"count":3,"remaining":500,"unopened":true}]'::jsonb,
 'I physically counted three unopened 500-sheet reams after this authorized return.',
 '00000000-0000-4000-8000-000000292134')->>'already_applied')::boolean,
 'identical physical return replay does not move stock or duplicate package reconciliation');
RESET ROLE;
SELECT ok((SELECT verified AND base_balance=1500 FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000292001'
 AND item_id=current_setting('qa292.item')::uuid),
 'post-return physical count restores exact verified source package scope');
SELECT is((SELECT count(*)::integer FROM public.inventory_transactions
 WHERE metadata->>'transfer_id'='00000000-0000-4000-8000-000000292131'
 AND transaction_type='transfer_return'),1,
 'physical return ledger is credited exactly once');
SELECT is((SELECT count(*)::integer FROM swiftpress_inventory_packages.reconciliations
 WHERE id='00000000-0000-4000-8000-000000292134'),1,
 'physical return writes one immutable reconciliation record');
SELECT is((SELECT count(*)::integer FROM swiftpress_inventory_packages.transfer_return_authority),
 0,'temporary physical return authorization never persists after successful transaction');

SELECT * FROM finish();
ROLLBACK;
