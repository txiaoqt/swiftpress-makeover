# MR-03 forward-only successor candidates

These files are unversioned and non-executable planning candidates. Their SQL bodies preserve the original approved definitions; only successor comments are added because the original MR-03 guards already fail closed on incompatible installed objects.

## Mapping and order

1. `mr03_units_and_permissions.sql` replaces the colliding root version `20261009120000_mr03_inventory_units_and_permissions.sql`.
2. `mr03_legacy_restock_item_lock.sql` replaces the colliding root version `20261010120000_mr03_legacy_restock_item_lock.sql` and must follow MR03-UNITS.

## Compatibility prerequisites

MR03-UNITS requires the exact protected function signatures, owners, `SECURITY DEFINER` flags, fixed `pg_catalog` search paths, and source anchors checked by its guards. It also requires the physical inventory unit schema, `inventory_items`, `branch_inventory`, existing ledger functions, `swiftpress_function_owner`, `swiftpress_super_admin_inventory_owner`, and `swiftpress_inventory_finishing_owner`. Any changed deployed function body must be reconciled from authoritative source before versioning; do not weaken or remove the source anchors.

MR03-LOCK requires MR03-UNITS' guarded legacy restock body, `inventory_unit`, the auth helpers, an inventory-items table without RLS, and an absent `swiftpress_mr03_item_lock_owner`. A pre-existing owner or helper is a partial-lineage conflict requiring integration-owner review. Preserve the narrow column privileges, NOLOGIN/NOINHERIT owner, fixed search path, NULL-reporting-unit lock behavior, helper EXECUTE grant, and final privilege revocations.

Final timestamps require authoritative applied and reserved migration history. Neither candidate may be placed in `supabase/migrations` until allocated.
