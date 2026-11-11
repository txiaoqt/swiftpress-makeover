# Correction #2 — Implementation Handoff: Protected Transfer Package Provenance

## QA migration divergence — verified against production (November 11, 2026)

Read-only local QA history from `swiftpress_reliability_qa_20261110`:
284 applied migrations through `20261201162000`. Full canonical source and hosted
Supabase have 308 migrations through `20261201181200`.

**Crucial:** The 284 local versions are NOT the canonical 284-version prefix.
QA contains seven alternate-only versions:
`20261026110000`, `20261026113000`, `20261026123000`,
`20261026130000`, `20261026133000`, `20261130200000`,
`20261130210000`.
Hosted production and canonical repository instead contain seven CP03A
cleanup versions: `20261026014455`, `20261026014505`,
`20261026022757`, `20261026023518`, `20261026035700`,
`20261026041524`, `20261026042102`.

The existing `scripts/verify-correction02-disposable.ps1` deliberately
rejects this divergence **before database cloning or any SQL**. Its
284+24 instructions are BLOCKED; do not loosen migration-history checks or
insert synthetic history rows. The alternative seven migrations may contain
different SQL and cannot be assumed equivalent to the production seven.

**Next:** Perform one read-only source analysis listing the seven QA-only
migration `name` fields and their key CP03A function/table existence,
ownership and definition fingerprints. Compare against canonical production
evidence. If equivalence cannot be established, do not use that QA source as
a canonical test baseline. Build a separate verified baseline after resolving
the migration-order defect in isolation, or obtain an approved canonical
schema-only test copy without production data. No hosted mutations.

## Verified isolated CI replay blocker — November 11, 2026

The fresh GitHub Actions disposable-Supabase runner did **not** reach the new
Correction #2 SQL draft. Run:
https://github.com/OVnicole/swiftpress/actions/runs/42959646412

The pinned CLI v2.116.0 started a clean local Supabase stack and applied many
canonical migrations, then failed on existing applied migration
`20261026014455_extend_managed_guest_eventual_retry.sql` before testing our
draft. That Oct 26 guard references
`swiftpress_abandoned_drafts.executions`, which does not exist in a clean
replay at that point. The corresponding abandoned-draft preparation migrations
are versioned `20261130020000`, `20261130030000`,
`20261130070000`, and `20261130190000` — chronologically later than the
Oct 26 migration. **A fresh replay of the canonical migration directory is
not currently reproducible.** This is independent of this Correction #2
patch. Do not reorder, edit or backfill existing hosted migrations just to
silence the failure.

Next safe database proof: clone a known-good, already-verified local QA
PostgreSQL baseline into a distinct `swiftpress_pkg_c02_disposable_*`
database, preserving roles, schemas, extensions, Realtime and the exact 308
migration records. The included
`scripts/verify-correction02-disposable.ps1` refuses any database not
matching that convention. It does not create or reset any database and must
only be used AFTER the separate verified clone exists. Its SQL draft and
pgTAP must then run against that disposable clone, followed by the existing
240/250/278/282/283 tests. No production Supabase privileges, migrations or
data may be changed as part of this verification.

Do not call the draft PostgreSQL-verified or the full correction complete.
Static CI, Next.js build and client tests are not database integration proof.


## Review-branch implementation update — November 11, 2026

**Provisional review implementation only; NOT DEPLOYED.** Since the original requirements were written, this branch now contains:
- `supabase/drafts/correction02_protected_transfer_provenance_REVIEW_ONLY.sql`: **untested SQL draft**, not an actual migration, creating protected manifest/receipt RPCs and a private RLS table. Must not be applied to hosted Supabase. The SQL is reviewed statically but has NOT been executed on PostgreSQL.
- `supabase/drafts/correction02_provenance_disposable_pgtap_REVIEW_ONLY.sql`: draft rollback-only functional and authorization fixture for isolated PostgreSQL, not executed yet.
- `app/staff/inventory/transfers/package-actions.ts`: server actions that read only trusted manifest/receipt RPCs and authorize source/destination operations via existing `requireBranchAdmin`; missing RPCs fail closed.
- `components/physical-package-transfer.tsx`: explicit source batch selection and receiving confirmation, with no pre-selected physical counts and a legacy stock-only warning.
- `lib/inventory/package-transfer-read.ts` and regression tests: strict RPC shape validation with bigint physical batch IDs preserved as strings.
- `components/inventory-transfer-workspace.tsx`, `components/inventory-transfer-live.tsx`, and `app/staff/inventory/transfers/page.tsx`: opt-in physical dispatch/receipt UI and separate operation identifiers.
- `.github/workflows/verify-package-provenance.yml`: Node tests, SQL **static** safety gates, TypeScript, lint and application build. **These cannot prove PostgreSQL execution or role safety.**

**Must pass before changing this from an implementation draft to release candidate:**
1. Use the pinned Supabase CLI to generate a migration in an isolated worktree; preserve all applied 308 migration files. **Important chronological exception:** hosted migration history already ends at `20261201181200`, which is later than the current November 11, 2026 date. The generated CLI timestamp will therefore sort *before* the last hosted version. Do NOT apply it out of order. After CLI creation, perform an explicitly reviewed monotonic version rename to a unique version strictly greater than `20261201181200`, confirming that no other branch introduced the same version. Record both original CLI-generated and final version filenames in the handoff.
2. Apply the SQL prototype to a **disposable** full-baseline PostgreSQL instance and execute the rollback-only fixture with `ON_ERROR_STOP`, observing any SQL privilege, PL/pgSQL syntax, constraint or trigger errors.
3. Correct all issues and rerun package regression Tests 240/250/278/282/283 plus new receipt lifecycle tests, stale/concurrent/replay tests, and ACL postflight.
4. Verify browser interactions on a preview connected to an **isolated test database** (not hosted production), including evidence selection, recipient confirmation and source/destination Unverified safeguards.
5. Independently review exact migration grants/owner/RLS and prove no historical inventory backfill or unauthorized verification; only then request release approval.

Current production `database-architecture@59e34ec4` and 308 hosted migrations are intentionally unchanged.


**Status: NOT IMPLEMENTED — required protected database/application implementation.**
**Review branch:** `module-package-provenance-review-20261111` (PR #28). Never merge or deploy this specification as if it solved the live discrepancy.

## 1. Immutable baselines and source of truth

1. Verify current `database-architecture`, expected branch divergence, all 308 existing migrations, applied schema, `AGENTS.md`, and the approved Correction #2 requirements.
2. Do not edit previous migrations including `20261201181100` and `20261201181200`.
3. Read the full current definitions and security metadata (owner, fixed search_path, privileges, policies) of:
   - `public.decide_interbranch_stock(uuid,text,numeric,uuid,text)`
   - `public.dispatch_interbranch_stock(uuid,uuid)`
   - `public.receive_interbranch_stock(uuid,uuid)`
   - `public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)`
   - `swiftpress_inventory_packages.observe_ledger()`
   - `public.reconcile_inventory_packages(uuid,uuid,numeric,bigint,jsonb,text,uuid)`
4. Inspect active RLS and existing `swiftpress_transfer_owner` / `swiftpress_super_admin_inventory_owner` / `swiftpress_inventory_finishing_owner` grants. Do not grant broad direct table writes to `authenticated`, `anon`, or `service_role`.

## 2. Proven cause and nonnegotiable invariant

- Main Branch A4 Bond Paper inventory: **4,343 sheets** while the current package epoch totals **3,843**; `verified=false`.
- STALL 10 source: **499** recorded sheets, **1,999** in current package records; `verified=false`.
- The 2026-11-10 500-sheet transfer moved exactly `1 ream`, but the request, transfer events and transaction metadata contain no physical sealed/partial package breakdown.
- The existing trigger explicitly sets `verified=false` for `transfer_dispatch` and `transfer_receipt`.
- Thus never infer that 500 transferred sheets were one unopened 500-sheet package. Never silently add package batches or flip `verified=true` on these historical scopes.

## 3. Required new protected transfer/receipt contract

Design a backwards-compatible, versioned contract with two distinct assertions:

**Source manifest:** A source branch admin verifies actual dispatched packages. Capture immutable transfer ID, source and destination IDs, item, selected unit, base quantity, per-batch original capacity, unopened count, opened contents, source scope epoch/version and the actor/operation ID. Validate exact total against transfer base quantity and against the currently `Verified` source's locked package ledger. Mixed original capacities and partial contents must be supported. Unknown provenance means the stock remains Unverified.

**Destination receipt:** A destination branch admin confirms the actual physical package composition received, with branch/item/transfer/operation identity and optimistic destination scope version. Match the immutable source manifest **exactly** (or explicitly escalate discrepancy); do not treat the source admin's unconfirmed approval as proof that the destination physically received those packages. `Verified` destination status requires BOTH verified destination pre-transfer stock AND confirmed incoming contents equalling current physical and ledger totals. Otherwise keep status Unverified. Audit mismatches.

**Atomicity:** Existing `decide_interbranch_stock` is `atomic-v1`, updates both balances, emits ledger rows and marks transfer `settled` in one call. Do not replace it silently. Architecture must explicitly choose one of:
- **Versioned two-stage state machine:** new `dispatched/awaiting_receipt` flow with package evidence, branch-confirmed receipt and exact stock timing; keep `atomic-v1` as legacy compatible branch; OR
- **Versioned atomic quantity / pending evidence:** retain immediate settled quantity movement, separately record source-dispatched manifestation and require confirmed receiver evidence to certify package accounting later. User-visible status must not misrepresent physical handoff as complete before receipt confirmation.

Both routes must ensure pending evidence does NOT double-book or move stock a second time; retries must preserve immutable event identity and return original result.

## 4. Protected database implementation boundaries

- Create any migration exclusively as an additive new numbered migration generated with the pinned local Supabase CLI, never mutate a historic file or apply experimental SQL to production.
- Keep package provenance state in a **private schema**, RLS enabled and owned by an existing purpose-specific NOLOGIN protected role or a tightly scoped new owner. No browser direct writes.
- If extending `swiftpress_inventory_packages.batches`, preserve existing `transaction_id` / `reconciliation_id` constraints and histories, and prove exclusive provenance type compatibility. Avoid many entries per unique transaction ID violating existing unique indexes.
- Make **authorization part of the protected RPC**, not trusted from a client ID; source and recipient must be active assigned branch admins, Super Admin exception access remains strictly scoped.
- Lock item identity and both branch balances in deterministic order, followed by package scopes and batches. Use version checks and throw `PT409` for stale state.
- Record immutable physical manifest and recipient evidence linked to transfer and stock transaction identifiers. Never edit existing historical `inventory_transactions`.
- Exact decimal arithmetic; no floating-point rounding, no assumed unopened packages, no implicit capacity equivalence when batches differ.
- No manual SQLSTATE 40001; replay a valid operation ID returns the same result; mismatched payload ID reuse is rejected.
- Preserve present notification, movement, threshold, shortage, report, realtime and role contracts. Existing automatic deduction/restock behavior must remain valid.

## 5. Application implementation boundaries

- Branch Admin transfer approval UI must make real physical package identification/manifest explicit; no automatic selection of sealed counts from a quantity.
- Destination Branch Admin has a clear receipt confirmation or mismatch flow, with exact packed quantities.
- Show `Verified`, `Unverified`, and `Awaiting physical receipt` distinctly, grounded in the protected database. Never display a calculated ream equivalent as confirmed sealed packages.
- Super Admin retains `Verify Existing Packages` to record an actual counted breakdown of previously uncertain stock, without changing ledger quantity.
- The existing verified-manual-adjustment pathway and the branch-free general/quick supplier workflows must not regress.
- New client code should accept a missing additive RPC by showing an unavailable state, never calling a legacy path that silently certifies packages.

## 6. Permanent disposable regression matrix (required before release)

Build new permanent pgTAP tests on a **new isolated PostgreSQL/Supabase QA stack**, avoiding any reset of the user's existing QA container. Cover AT-01..AT-15 in the accompanying architecture acceptance document, including:
1. Valid trusted sealed receipt/restock, printed-sheet deduction and exact opened stock.
2. Verified source/destination with actual approved manifest + exact physically confirmed receipt.
3. Source already Unverified, destination already Unverified, and previous broken package epochs.
4. Multiple capacities, partial opened contents, zero balance, mixed batches, over-dispatch.
5. Wrong branch actor, missing receipt attestation, stale versions, cross-branch mismatches and absent grants.
6. Same-ID retry, conflicting replay, concurrent approvals, simultaneous print-release and inventory adjustment.
7. Notification generation unchanged and source/destination quantity totals fully preserved.
8. Existing tests `240`, `250`, `278`, `282`, `283` plus changed application lint, TypeScript and optimized build.

All transaction fixtures must roll back. Explicitly verify **no historical source/destination inventory rewrite**, no silent verification, no public schema CREATE leftover and no widened role grants.

## 7. Implementation and review checkpoints

- The pure proposal helper `lib/inventory/package-transfer-provenance.ts` is **not** an authoritative database verifier, mutation path or proof of real handoff. Its receipt `confirmedBy` value is illustrative; it must be ignored as authorization until protected server-side actor checking is implemented.
- Check new PR #28 CI for deterministic proposal tests; these cannot substitute for database lifecycle tests.
- Produce a Codex handoff listing exact changed files, migration hashes, pgTAP assertion counts, isolated QA environment and pending risks.
- Architecture reviews the implementation and proof before Git integration; Human QA remains post-deployment.
- Do **not** merge PR #28 or deploy a partial feature solely because its app build is READY.
