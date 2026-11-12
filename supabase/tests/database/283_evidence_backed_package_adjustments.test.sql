-- Correction #2: deterministic package-adjustment evidence, rollback and replay.
-- This regression runs ONLY against an isolated disposable database.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT * FROM no_plan();

-- This standalone PostgreSQL QA runner does not start a Realtime WebSocket
-- client; Supabase therefore has not created a current-day messages partition.
-- Package-adjustment ledger triggers legitimately broadcast inventory changes.
-- Supply a transaction-scoped DEFAULT partition to accept those broadcasts
-- without weakening or suppressing any inventory/notification triggers.
-- The test's final ROLLBACK removes this QA-only partition and its messages.
DO $qa283_realtime_partition$
BEGIN
  IF to_regclass('realtime.messages') IS NULL THEN
    RAISE EXCEPTION 'Realtime messages baseline missing from QA database' USING ERRCODE='42P01';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_inherits inheritance
    JOIN pg_class child ON child.oid=inheritance.inhrelid
    WHERE inheritance.inhparent='realtime.messages'::regclass
      AND pg_get_expr(child.relpartbound,child.oid)='DEFAULT'
  ) THEN
    EXECUTE 'CREATE TABLE realtime.qa283_messages_fallback PARTITION OF realtime.messages DEFAULT';
  END IF;
END $qa283_realtime_partition$;

SELECT ok((SELECT pg_get_userbyid(proowner)='swiftpress_super_admin_inventory_owner'
 AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
 FROM pg_proc WHERE oid='public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)'::regprocedure),
 'evidence-backed adjustment uses the established protected inventory owner');
SELECT ok(NOT has_function_privilege('anon',
  'public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)','EXECUTE')
 AND has_function_privilege('authenticated',
  'public.adjust_inventory_with_package_evidence(uuid,uuid,public.inventory_unit,numeric,uuid,text,text,numeric,bigint,jsonb,text,uuid)','EXECUTE')
 AND NOT has_table_privilege('authenticated','swiftpress_inventory_packages.scopes','UPDATE'),
 'only the protected callable path may update package verification state');

-- Existing packaged A4 Bond identity is deliberately reused. Reconciliation
-- support is code-bound and must not be faked by inserting a duplicate catalog ID.
SELECT set_config('qa283.item',id::text,true) FROM public.inventory_items
 WHERE code='a4_bond_paper' AND is_active AND base_unit='sheet'
 AND reporting_unit='ream' AND units_per_reporting_unit=500;
SELECT ok(current_setting('qa283.item',true) IS NOT NULL,'packaged Bond inventory identity exists');

ALTER TABLE public.profiles DISABLE TRIGGER USER;
UPDATE public.profiles SET is_active=false WHERE role='super_admin'::public.user_role AND is_active;
ALTER TABLE public.branches DISABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO public.branches(id,name,address,is_active)
 VALUES('00000000-0000-4000-8000-000000283001','Evidence Branch','Fixture only',true);
ALTER TABLE public.branches ENABLE TRIGGER six_initial_branch_onboarding;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,
 raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES('00000000-0000-4000-8000-000000283011','authenticated','authenticated',
 'qa283-super@example.invalid','',now(),'{}','{}',now(),now());
INSERT INTO public.profiles(id,full_name,role,branch_id,is_active)
 VALUES('00000000-0000-4000-8000-000000283011','Evidence Super Admin','super_admin',NULL,true);
ALTER TABLE public.profiles ENABLE TRIGGER USER;
INSERT INTO public.branch_inventory(branch_id,inventory_item_id,quantity_on_hand,minimum_threshold)
VALUES('00000000-0000-4000-8000-000000283001',current_setting('qa283.item')::uuid,0,500)
ON CONFLICT(branch_id,inventory_item_id) DO UPDATE SET
 quantity_on_hand=0,minimum_threshold=EXCLUDED.minimum_threshold;

SELECT set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000283011","role":"authenticated"}',true);
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000283011',true);
SET LOCAL ROLE authenticated;
SELECT is((public.restock_physical_inventory_unit(
 '00000000-0000-4000-8000-000000283001',current_setting('qa283.item')::uuid,'ream',3,
 '00000000-0000-4000-8000-000000283101','QA trusted reams')->>'quantity_on_hand')::numeric,1500::numeric,
 'trusted full-ream restock establishes package contents');
RESET ROLE;
SELECT ok((SELECT verified AND base_balance=1500 FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000283001'
 AND item_id=current_setting('qa283.item')::uuid),
 'new package inventory starts with verified unopened reams');
SELECT set_config('qa283.version',version::text,true)
 FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000283001'
 AND item_id=current_setting('qa283.item')::uuid;

SET LOCAL ROLE authenticated;
SELECT is((public.adjust_inventory_with_package_evidence(
 '00000000-0000-4000-8000-000000283001',current_setting('qa283.item')::uuid,'ream',1,
 '00000000-0000-4000-8000-000000283102','Removed one physically confirmed sealed ream',
 'decrease',1500,current_setting('qa283.version')::bigint,
 '[{"unit":"ream","capacity":500,"count":2,"remaining":500,"unopened":true}]'::jsonb,
 'Physical count confirmed that two unopened 500-sheet reams remain after removing one unopened ream.',
 '00000000-0000-4000-8000-000000283103')->>'package_verified')::boolean,true,
 'evidence-backed adjustment and exact package reconciliation succeed together');
SELECT is((public.adjust_inventory_with_package_evidence(
 '00000000-0000-4000-8000-000000283001',current_setting('qa283.item')::uuid,'ream',1,
 '00000000-0000-4000-8000-000000283102','Removed one physically confirmed sealed ream',
 'decrease',1500,current_setting('qa283.version')::bigint,
 '[{"unit":"ream","capacity":500,"count":2,"remaining":500,"unopened":true}]'::jsonb,
 'Physical count confirmed that two unopened 500-sheet reams remain after removing one unopened ream.',
 '00000000-0000-4000-8000-000000283103')->>'already_applied')::boolean,true,
 'retry replays the original outcome without duplicate adjustment');
RESET ROLE;
SELECT ok((SELECT verified AND base_balance=1000
  AND version=current_setting('qa283.version')::bigint+2
  FROM swiftpress_inventory_packages.scopes
  WHERE branch_id='00000000-0000-4000-8000-000000283001'
  AND item_id=current_setting('qa283.item')::uuid),
 'the verified scope advances twice, once for stock observation and once for reconciliation');
SELECT is((SELECT count(*) FROM public.inventory_transactions
 WHERE idempotency_key='00000000-0000-4000-8000-000000283102'),1::bigint,
 'replayed adjustment adds exactly one immutable ledger entry');
SELECT is((SELECT count(*) FROM swiftpress_inventory_packages.reconciliations
 WHERE id='00000000-0000-4000-8000-000000283103'),1::bigint,
 'replayed evidence creates one immutable reconciliation record');

SET LOCAL ROLE authenticated;
SELECT throws_ok(format($q$SELECT public.adjust_inventory_with_package_evidence(
 '00000000-0000-4000-8000-000000283001',%L,'ream',1,
 '00000000-0000-4000-8000-000000283104','Bad evidence must rollback',
 'decrease',1000,%s,
 '[{"unit":"ream","capacity":500,"count":2,"remaining":500,"unopened":true}]'::jsonb,
 'Physical count deliberately mismatches adjusted total to require rollback.',
 '00000000-0000-4000-8000-000000283105')$q$,
 current_setting('qa283.item'),current_setting('qa283.version')::bigint+2),
 '22023',NULL::text,'mismatched package totals rollback the entire adjustment');
RESET ROLE;
SELECT is((SELECT quantity_on_hand FROM public.branch_inventory
 WHERE branch_id='00000000-0000-4000-8000-000000283001'
 AND inventory_item_id=current_setting('qa283.item')::uuid),1000::numeric,
 'invalid physical package evidence does not change stock');
SELECT is((SELECT count(*) FROM public.inventory_transactions
 WHERE idempotency_key='00000000-0000-4000-8000-000000283104'),0::bigint,
 'invalid physical evidence rolls back the stock ledger');

SET LOCAL ROLE authenticated;
SELECT throws_ok(format($plain$SELECT public.adjust_physical_inventory_unit(
 '00000000-0000-4000-8000-000000283001',%L,'sheet',5,
 '00000000-0000-4000-8000-000000283106',
 'Loose sheets removed without identifying the opened package','decrease')$plain$,
 current_setting('qa283.item')),
 'PT409',NULL::text,
 'ordinary physical adjustment cannot bypass exact package evidence');
SELECT throws_ok(format($legacy$SELECT public.adjust_super_admin_branch_inventory(
 '00000000-0000-4000-8000-000000283001',%L,-5,
 '00000000-0000-4000-8000-000000283109','Legacy base-only package correction')$legacy$,
 current_setting('qa283.item')),
 'PT409',NULL::text,
 'legacy Super Admin base-only adjustment also requires exact physical package evidence');
RESET ROLE;
SELECT ok((SELECT verified AND base_balance=1000 FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000283001'
 AND item_id=current_setting('qa283.item')::uuid),
 'rejected bare adjustment preserves tracked package verification');
SELECT is((SELECT count(*) FROM public.inventory_transactions
 WHERE idempotency_key='00000000-0000-4000-8000-000000283106'),0::bigint,
 'rejected manual adjustment adds no inventory transaction');

-- Simulate a preexisting unknown physical state for a pure isolated fixture.
-- This UPDATE occurs only under this rollback-only pgTAP transaction and is
-- NOT a production reconciliation or a recommendation to change hosted scopes.
UPDATE swiftpress_inventory_packages.scopes SET verified=false
 WHERE branch_id='00000000-0000-4000-8000-000000283001'
 AND item_id=current_setting('qa283.item')::uuid;
SELECT set_config('qa283.latest_version',version::text,true)
 FROM swiftpress_inventory_packages.scopes
 WHERE branch_id='00000000-0000-4000-8000-000000283001'
 AND item_id=current_setting('qa283.item')::uuid;
SET LOCAL ROLE authenticated;
SELECT throws_ok(format($q$SELECT public.adjust_inventory_with_package_evidence(
 '00000000-0000-4000-8000-000000283001',%L,'sheet',5,
 '00000000-0000-4000-8000-000000283107','Unsafe re-verification',
 'decrease',1000,%s,
 '[{"unit":"ream","capacity":500,"count":1,"remaining":500,"unopened":true},
   {"unit":"ream","capacity":null,"count":1,"remaining":495,"unopened":false}]'::jsonb,
 'Previous package breakdown is unknown and cannot be silently certified.',
 '00000000-0000-4000-8000-000000283108')$q$,
 current_setting('qa283.item'),current_setting('qa283.latest_version')),
 'PT409',NULL::text,'unverified existing packages cannot be automatically marked verified');
RESET ROLE;
SELECT is((SELECT count(*) FROM public.inventory_transactions
 WHERE idempotency_key='00000000-0000-4000-8000-000000283107'),0::bigint,
 'failed re-verification creates no stock adjustment');
SELECT * FROM finish();
ROLLBACK;
