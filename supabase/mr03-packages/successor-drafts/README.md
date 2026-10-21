# MR-03 forward-only successor candidates

These files are unversioned and non-executable planning candidates. The original unit-permission bodies and source guards remain. Temporary owner grants now preserve existing memberships and name their grantor. The selected-unit threshold correction is a separate guarded successor.

## Mapping and order

1. `mr03_units_and_permissions.sql` replaces the colliding root version `20261009120000_mr03_inventory_units_and_permissions.sql`.
2. `mr03_legacy_restock_item_lock.sql` replaces the colliding root version `20261010120000_mr03_legacy_restock_item_lock.sql` and must follow MR03-UNITS.

## Compatibility prerequisites

MR03-UNITS requires the exact protected function signatures, owners, `SECURITY DEFINER` flags, fixed `pg_catalog` search paths, and source anchors checked by its guards. It also requires the physical inventory unit schema, `inventory_items`, `branch_inventory`, existing ledger functions, `swiftpress_function_owner`, `swiftpress_super_admin_inventory_owner`, and `swiftpress_inventory_finishing_owner`. Any changed deployed function body must be reconciled from authoritative source before versioning; do not weaken or remove the source anchors.

MR03-LOCK requires MR03-UNITS' guarded legacy restock body, `inventory_unit`, the auth helpers, an inventory-items table without RLS, and an absent `swiftpress_mr03_item_lock_owner`. A pre-existing owner or helper is a partial-lineage conflict requiring integration-owner review. Preserve the narrow column privileges, NOLOGIN/NOINHERIT owner, fixed search path, NULL-reporting-unit lock behavior, helper EXECUTE grant, and final privilege revocations.

Final timestamps require authoritative applied and reserved migration history. Neither candidate may be placed in `supabase/migrations` until allocated.

3. `mr03_threshold_selected_unit.sql` follows both candidates. It adds the authenticated Super Admin RPC `set_super_admin_inventory_threshold_unit(uuid,uuid,numeric,inventory_unit,numeric,inventory_unit,inventory_unit,numeric)`. It locks authoritative item metadata through the existing narrow item-lock owner, compares the submitted snapshot, computes an exact whole Base threshold, then delegates to the unchanged threshold authority while the item lock is held. The old Base-valued RPC loses API-role EXECUTE so it cannot bypass the selected-unit boundary. The existing owner retains internal execution. No balance or ledger rewrite occurs.

The threshold guard's `cbaddf6cecd0187a792638b94aae7b50` body hash is derived from committed production `d8d63530cc9d35f1c690da10b80a87268b64e642`, migration `20261005190000`; it is not a hosted-catalog claim. Missing threshold RPCs (`PGRST202`/`42883`) yield an unavailable application action with no legacy fallback. Other errors and malformed results fail closed. Deploy the compatible application first; installing this candidate revokes the legacy threshold API and therefore requires that application ordering. Protected historical threshold tests require a separately reviewed selected-unit fixture adaptation; they were not weakened here.

Architecture-approved completion: the selected-unit threshold direction and legacy API restriction are now approved. Focused review confirmed the SQL bytes remain unchanged from the prior Phase 2 candidate and its guard matches pinned production source. Test 184 now covers the real selected-unit API, exact package conversion, Base fallback, stale metadata, inactive/unauthorized callers, unchanged balances/ledger and legacy direct denial. Permanent execution and hosted rollout remain gated by the selected effective database lineage. No new timestamp, hosted mutation or deployed API change is claimed.


Phase 3 source integration preserves the two historical colliding originals under `../historical-originals/`, with unchanged checkout bytes and canonical feature-HEAD content. The active root instead retains production's Colored V6 and standardized-pricing versions. The successor order and source guards above remain unchanged; no new version was allocated or executed.
