# SwiftPress — Correction #2: Durable Package Provenance Repair

**Status:** Architecture acceptance contract. An isolated C02 draft implementation passed 33/33 PostgreSQL assertions; full regression, CI migration replay, and release review remain **OPEN**. Never deploy or mark inventory Verified based only on this document.

**Baseline:** `database-architecture@59e34ec400dd7be587deff2922b0342fe827afc6`. Production migration history 308 through `20261201181200`. Do not edit already-applied migrations.

## Confirmed production defect

At the 2026-11-11 read-only audit:
- Main Branch, A4 Bond Paper: base inventory = 4,343 sheets; current-epoch package batches = 3,843; package scope = **Unverified**; missing provenance = 500 sheets.
- STALL 10, A4 Bond Paper: base inventory = 499; current-epoch package batches total 1,999; package scope = **Unverified**.
- An atomic transfer of **1 ream = 500 sheets** from STALL 10 into Main Branch was recorded on 2026-11-10. The protected `swiftpress_inventory_packages.observe_ledger` trigger deliberately marks `transfer_dispatch` and `transfer_receipt` as Unverified. The transfer RPC records quantities and transfer ID, **not physical package provenance**.
- `20261201181100_evidence_backed_package_adjustment.sql` only covers an explicit evidence-backed manual adjustment when the prior package scope was already Verified. Ordinary adjustments remain conservative.

Do **not** run destructive updates or assign `verified=true` solely because base inventory and package arithmetic can be made equal. Old current-epoch batches need not represent physical inventory once the scope became Unverified.

## Target permanent behavior

1. **Retain existing trusted paths.** Sealed restocks with trusted actual receipt unit and automatic consumption from an already Verified scope should continue to trace packages. Unauthorized or unknown movements remain Unverified.
2. **Transfer manifest at physical dispatch.** Capture immutable transfer ID, source/destination, item/unit/conversion, actor, actual sealed-package count, opened-package contents (if present), and total base units. Validate against source's currently Verified package ledger *under the same inventory lock*; do not guess FIFO physical choices. Store the manifest in a protected, non-browser-writeable table.
3. **Physical receipt confirmation.** A destination operator explicitly confirms actual packages and units received. Match immutable manifest, quantity, branch, item and operation identifier before updating destination package ledger. Discrepancies remain pending or Unverified and require an exception workflow.
4. **State machine:** The existing `decide_interbranch_stock` currently marks approvals immediately `settled` while updating **both** branch balances. Before physical confirmation can be trusted, Architecture must reconcile or replace this atomic contract with a dispatch/receipt protocol; do not silently change existing authorization, notifications or ledger semantics.
5. **Source trust:** If source package scope was Unverified, automatic transfer cannot certify source or destination, even when transfer quantity is a whole ream. A manual physical count / protected reconciliation must establish the starting truth.
6. **Destination trust:** If the destination scope is already Unverified, even a fully confirmed incoming manifest cannot automatically certify the entire destination inventory; operator must reconcile all physical stock.
7. **Authorization:** Source operator proves dispatch; destination operator proves receipt; Super Admin may resolve exceptions. No unprivileged `anon` or `service_role` direct package-table writes, no broadly exposed SECURITY DEFINER RPC without explicit role checks. Respect established protected function ownership and least privilege.
8. **Idempotency and concurrency:** No duplicate ledger entries, batch entries or certificate events on retry. Validate same operation ID and exact payload. Lock item identity and both branch inventory rows in deterministic order, then package scopes/batches. Stale version conflicts fail with `PT409` and roll back.
9. **Uncertainty:** Keep `Verified`, `Unverified` and evidence-pending concepts distinct. A record of source quantities is not proof that a sealed package was physically transferred and received. Never alter historical stock balances or immutable transactions in a backfill.
10. **UI:** Show package composition and verification state for each branch/item. Explain Unverified with last causal event (transfer, manual adjustment, mismatch) without displaying fabricated counts. Offer `Verify Existing Packages` for actual counted packages. Evidence entry should support sealed and opened package groups.

## Permanent acceptance/regression matrix

- **AT-01:** 500-sheet sealed restock into empty, known scope becomes Verified with 1 unopened ream and exact balance.
- **AT-02:** 23-sheet automatic print deduction consumes an opened or unopened batch and retains Verified only with precise remaining count.
- **AT-03:** Evidence-backed manual adjustment with valid exact post-adjustment groups stays Verified; bare manual adjustment becomes Unverified.
- **AT-04:** Source Verified + actual sealed manifest + destination confirmed matching receipt updates both ledgers and remains Verified when both starting scopes are Verified.
- **AT-05:** Source Unverified forbids auto-certification of destination; no fake packages are inserted.
- **AT-06:** Destination Unverified remains Unverified until all stock is physically reconciled, regardless of a confirmed incoming ream.
- **AT-07:** Opened packages, mixed capacities, and partial dispatch are traced only using actual verified quantities and source groups, without assuming all reams have the same nominal capacity.
- **AT-08:** Over-dispatch, invalid units, stale scope version and absent source batches fail atomically with no inventory ledger movement.
- **AT-09:** Destination rejects discrepancy: retain pending/exception path without extra stock, duplicated transfer, or invented verification.
- **AT-10:** Same-ID retry returns original immutable result and causes no duplicate transactions or package events.
- **AT-11:** Concurrent transfers/print release/adjustment do not lose or double-spend packages.
- **AT-12:** Existing historical Unverified Main Branch stock stays Unverified until a real physical count. No retroactive `UPDATE public.branch_inventory`, old reconciliation rewrite, or scope certification.
- **AT-13:** Existing 240 interbranch stock tests, 250/283 package tests, and protected role/ACL tests still pass.
- **AT-14:** Browser shows correct physical-status messaging and supports user-visible dispatch + receipt evidence checks.
- **AT-15:** Post-deployment Human QA on trusted inventory fixtures confirms the whole workflow, followed by Architecture acceptance.

## Release governance

Implement exclusively on an isolated worktree/branch. Prototype additive migration(s) with exact versioned files, application workflow, and permanent pgTAP tests. Run clean standalone PostgreSQL tests *with all prior migrations* and existing 240/250/283 regressions, application lint/type-check/build, then read-only Architecture review. Do not reset existing user's QA Docker database, do not apply production SQL, and do not merge before the evidence and state-machine redesign is approved.

**Implementation remains pending.** This is a safeguarded design boundary, not a claim that automatic package verification now works.
