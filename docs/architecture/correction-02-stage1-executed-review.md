# Correction #2 — Executed Stage 1 Architecture Review (2026-11-11)

**Decision: HOLD — not production approved.** This review is based on real available evidence. No hosted writes, merge, production deployment, or Human QA occurred.

## Directly verified

- PR #28 review head at start: `34124a1d58244238bed085155729d7c8acea8656`, production base `59e34ec400dd7be587deff2922b0342fe827afc6`. The PR is draft, mergeable and unmerged.
- Operator independently executed six database tests against isolated local PostgreSQL, **275/275 assertions PASS** with explicit ROLLBACK. This is preserved evidence, not rerun here.
- Live Supabase **read-only**: exactly **308 migrations**, latest `20261201181200`; `swiftpress_inventory_packages.transfer_provenance` and `approve_interbranch_stock_with_packages` are both ABSENT from hosted production.
- Live protected predecessor metadata: `public.decide_interbranch_stock`, `receive_interbranch_stock`, and `request_interbranch_stock` are `SECURITY DEFINER` owned by `swiftpress_transfer_owner`, with fixed `search_path=pg_catalog`; `public.reconcile_inventory_packages` is owned by `swiftpress_super_admin_inventory_owner`, same fixed path. No owner grant or hosted schema change was made.
- Reviewed the new migration SQL and server-side form actions for source role checks, exact batch selection and version, no direct browser writes to protected table, destination actor and physical receipt equality, operation replay and no second inventory movement in the receipt function. Focused Stage 1 static regression checks are in `scripts/tests/correction02-stage1-security-review.test.mjs` (non-runtime proof).
- CI-only dependency-staged replay progressed beyond the historical October 26 missing-relation failure, through November 30 and most December 1 migration history. No committed historic SQL file was edited. The alternative CI ordering is **not equivalent** to the production migration sequence.

## Full migration replay: proven blockers (not C02 assertion failures)

1. Raw canonical timestamp replay fails at historical `20261026014455_extend_managed_guest_eventual_retry.sql`: it references `swiftpress_abandoned_drafts.executions` before creation by `20261130030000_prepare_abandoned_draft_cleanup_queue.sql` (SQLSTATE `42P01`).
2. CI-only temporary ordering of seven dependent October 26 scripts passes that first blocker but subsequently stops at historical `20261201100000_manual_counter_gcash_acceptance.sql`: its security guard requires preexisting `swiftpress_registered_order_owner` membership authority of `postgres`, and fails with SQLSTATE `42501` (no privilege change performed).
3. Do **not** rewrite historic/applied migrations, grant wide owner privileges, disable these guards, or claim canonical full replay green. Any exception requires explicit Architecture and Human risk acceptance.

## Material gaps detected in Architecture review

- **Actual concurrent PostgreSQL sessions are NOT tested** by the 275 sequential pgTAP assertions. The current approval function reads scope data, calls atomic legacy transfer and checks optimistic versions after the ledger mutation (rollback on mismatch), but this source audit alone is not proof of two-session interleavings, lock sequencing or deadlock safety.
- **Physical receipt discrepancy is rejected but not durably recorded.** `confirm_interbranch_package_receipt` raises `PT409` for nonmatching `p_received`. The UI tells operators to report discrepancies but has no implemented protected mismatch-report mutation or durable mismatch record. This does not fully satisfy the approved requirement to audit physical discrepancies and offer an exception resolution path. A user must not confirm an incorrect manifest just to clear pending status.
- Current pgTAP 292 explicitly tests wrong recipient as source approver, stale source version, retry, mismatch and two balances, but does not prove independent source-vs-receiver sessions racing, mixed opened/capacity receipts, or unauthorized source attempting destination receipt.
- Release migration was copied from the verified SQL draft; the pinned Supabase CLI migration generation + monotonic renaming procedure has not been independently evidenced.
- Browser-based Human QA is **AFTER production deployment**, by user direction, not a Stage 1 pre-deployment gate.

## Release gate

**PASS only after** actual isolated multi-session concurrency and remaining adverse authorization/mixed-package evidence; discrepancy handling consistent with the accepted spec (either a protected durable mismatch-report path or explicit Architecture-approved alternative); independent ACL/lock-order review; and a clearly signed-off CI historical replay resolution or exception.

Production merge, Supabase migration and Vercel deployment remain excluded until approval. Neither green application CI nor `275/275` assertions substitutes for these specific missing proofs.
