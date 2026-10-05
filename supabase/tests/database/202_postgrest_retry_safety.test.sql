BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = extensions, public, pg_catalog;
SELECT plan(73);

-- Inspect final catalog definitions, never immutable historical migration text.
SELECT ok(NOT EXISTS (
  SELECT 1 FROM pg_catalog.pg_proc p
  JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.prokind IN ('f', 'p')
    AND pg_catalog.strpos(pg_catalog.pg_get_functiondef(p.oid), '40001') > 0
), 'No final public application function manufactures serialization failure 40001');

-- All 38 exact approved identities must survive this and future migrations.
SELECT ok(pg_catalog.to_regprocedure(signature) IS NOT NULL, signature || ' exists')
FROM (VALUES
  ('public.approve_tarpaulin_layout_revision(uuid,integer,text)'),
  ('public.book_binding_submission_engine(text,uuid,uuid,uuid,jsonb)'),
  ('public.confirm_branch_admin_walk_in_payment(uuid)'),
  ('public.confirm_guest_paymongo_payment(uuid,text,text,bigint,timestamptz,text,boolean)'),
  ('public.deactivate_branch_admin(uuid)'),
  ('public.proceed_book_binding_submission_engine(uuid,uuid,uuid,uuid)'),
  ('public.proceed_bw_print_submission_engine(uuid,uuid,uuid,uuid)'),
  ('public.proceed_colored_print_submission_engine(uuid,uuid,uuid,uuid)'),
  ('public.proceed_photo_print_submission_engine(uuid,uuid,uuid,uuid)'),
  ('public.proceed_registered_customer_colored_print_submission(uuid)'),
  ('public.proceed_registered_customer_tarpaulin_submission(uuid)'),
  ('public.promote_super_admin_configuration_item(text,text)'),
  ('public.record_registered_customer_canonical_artifact(uuid,text,text)'),
  ('public.record_tarpaulin_layout_revision(uuid,uuid,integer,text,text,text,bigint,text)'),
  ('public.regenerate_branch_admin_walk_in_claim_credential(uuid,integer)'),
  ('public.replace_branch_admin(uuid,uuid,uuid,text)'),
  ('public.replace_super_admin_book_binding_rate(uuid,integer,numeric,integer,numeric,public.book_binding_block_policy,smallint,smallint,numeric,boolean)'),
  ('public.replace_super_admin_document_print_rate(uuid,numeric,boolean)'),
  ('public.replace_super_admin_finishing_rate(uuid,numeric,boolean)'),
  ('public.replace_super_admin_global_etc_baseline(uuid,integer,integer,boolean)'),
  ('public.replace_super_admin_photo_print_rate(uuid,numeric,boolean)'),
  ('public.replace_super_admin_tarpaulin_addon_rate(uuid,numeric,integer,integer,boolean)'),
  ('public.replace_super_admin_tarpaulin_rate(uuid,numeric,boolean,text)'),
  ('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)'),
  ('public.set_bw_print_configuration_engine(uuid,uuid,uuid,public.paper_size,integer,text,integer,jsonb)'),
  ('public.set_colored_print_configuration_engine(uuid,uuid,uuid,public.paper_size,public.colored_paper_stock,integer,text,integer,jsonb)'),
  ('public.set_super_admin_finishing_active(text,boolean,boolean)'),
  ('public.set_super_admin_inventory_minimum_threshold(uuid,uuid,numeric,numeric)'),
  ('public.set_super_admin_inventory_package(uuid,public.inventory_unit,numeric,jsonb)'),
  ('public.set_super_admin_photo_etc(uuid,integer,integer,jsonb)'),
  ('public.set_super_admin_service_active(text,boolean,boolean)'),
  ('public.set_super_admin_tarpaulin_addon_active(text,boolean,boolean)'),
  ('public.set_super_admin_tarpaulin_default_material(uuid,uuid)'),
  ('public.set_super_admin_tarpaulin_material_active(uuid,boolean,boolean,jsonb)'),
  ('public.set_super_admin_tarpaulin_size_active(uuid,boolean,boolean,jsonb)'),
  ('public.update_super_admin_printer_ink_calibration(text,jsonb,jsonb)'),
  ('public.update_super_admin_shop_settings(text,text,boolean,timestamptz)'),
  ('public.update_super_admin_tarpaulin_settings(numeric,numeric,numeric,numeric,numeric,numeric,integer,integer,timestamptz)')
) AS approved(signature);

SELECT ok(pg_catalog.to_regprocedure('public.approve_tarpaulin_layout_revision(uuid,integer,text)') IS NOT NULL, 'approve_tarpaulin_layout_revision exists');
SELECT is((SELECT pg_catalog.pg_get_userbyid(proowner)::text FROM pg_catalog.pg_proc WHERE oid = pg_catalog.to_regprocedure('public.approve_tarpaulin_layout_revision(uuid,integer,text)')),
  'swiftpress_registered_order_owner', 'approve_tarpaulin_layout_revision retains protected owner');
SELECT ok((SELECT prosecdef FROM pg_catalog.pg_proc WHERE oid = pg_catalog.to_regprocedure('public.approve_tarpaulin_layout_revision(uuid,integer,text)')), 'approve_tarpaulin_layout_revision remains SECURITY DEFINER');
SELECT ok((SELECT proconfig @> ARRAY['search_path=pg_catalog'] FROM pg_catalog.pg_proc WHERE oid = pg_catalog.to_regprocedure('public.approve_tarpaulin_layout_revision(uuid,integer,text)')), 'approve_tarpaulin_layout_revision retains safe search_path');
SELECT ok(pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure('public.approve_tarpaulin_layout_revision(uuid,integer,text)')) ~ $pattern$ERRCODE[[:space:]]*=[[:space:]]*'PT409'$pattern$,
  'approve_tarpaulin_layout_revision stale revision conflict uses PT409');
SELECT ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure('public.approve_tarpaulin_layout_revision(uuid,integer,text)')), '40001') = 0,
  'approve_tarpaulin_layout_revision contains no 40001');

SELECT ok(pg_catalog.to_regprocedure('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)') IS NOT NULL, 'request_tarpaulin_layout_revision_changes exists');
SELECT is((SELECT pg_catalog.pg_get_userbyid(proowner)::text FROM pg_catalog.pg_proc WHERE oid = pg_catalog.to_regprocedure('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)')),
  'swiftpress_registered_order_owner', 'request_tarpaulin_layout_revision_changes retains protected owner');
SELECT ok((SELECT prosecdef FROM pg_catalog.pg_proc WHERE oid = pg_catalog.to_regprocedure('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)')), 'request_tarpaulin_layout_revision_changes remains SECURITY DEFINER');
SELECT ok((SELECT proconfig @> ARRAY['search_path=pg_catalog'] FROM pg_catalog.pg_proc WHERE oid = pg_catalog.to_regprocedure('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)')), 'request_tarpaulin_layout_revision_changes retains safe search_path');
SELECT ok(pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)')) ~ $pattern$ERRCODE[[:space:]]*=[[:space:]]*'PT409'$pattern$,
  'request_tarpaulin_layout_revision_changes stale revision conflict uses PT409');
SELECT ok(pg_catalog.strpos(pg_catalog.pg_get_functiondef(pg_catalog.to_regprocedure('public.request_tarpaulin_layout_revision_changes(uuid,integer,text,text)')), '40001') = 0,
  'request_tarpaulin_layout_revision_changes contains no 40001');

-- Supabase ADMIN-only grants are baseline administration, not borrowed SET authority.
SELECT ok(NOT pg_catalog.has_schema_privilege(owner_name, 'public', 'CREATE'),
  owner_name || ' retains no public schema CREATE')
FROM (VALUES
  ('swiftpress_book_binding_cost_owner'),
  ('swiftpress_bw_cost_owner'),
  ('swiftpress_colored_cost_owner'),
  ('swiftpress_customer_configuration_owner'),
  ('swiftpress_file_validation_owner'),
  ('swiftpress_inventory_finishing_owner'),
  ('swiftpress_photo_cost_owner'),
  ('swiftpress_registered_order_owner'),
  ('swiftpress_super_admin_configuration_owner'),
  ('swiftpress_super_admin_inventory_owner'),
  ('swiftpress_super_admin_staff_owner')
) AS owners(owner_name);

SELECT ok(NOT EXISTS (
  SELECT 1 FROM pg_catalog.pg_auth_members
  WHERE roleid = owner_name::regrole AND member = 'postgres'::regrole
    AND (grantor = 'postgres'::regrole OR inherit_option OR set_option)
), owner_name || ' retains no temporary postgres membership/SET authority')
FROM (VALUES
  ('swiftpress_book_binding_cost_owner'),
  ('swiftpress_bw_cost_owner'),
  ('swiftpress_colored_cost_owner'),
  ('swiftpress_customer_configuration_owner'),
  ('swiftpress_file_validation_owner'),
  ('swiftpress_inventory_finishing_owner'),
  ('swiftpress_photo_cost_owner'),
  ('swiftpress_registered_order_owner'),
  ('swiftpress_super_admin_configuration_owner'),
  ('swiftpress_super_admin_inventory_owner'),
  ('swiftpress_super_admin_staff_owner')
) AS owners(owner_name);

SELECT * FROM finish();
ROLLBACK;
