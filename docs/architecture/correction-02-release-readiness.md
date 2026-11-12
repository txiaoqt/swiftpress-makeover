# Correction #2 — Architecture Review and Release Gate

**State:** Implemented, *provisionally PostgreSQL-functional*, **not release-approved**. PR #28 review branch `module-package-provenance-review-20261111`. Production must remain unchanged.

## Current evidence (2026-11-11)

- Base commit at verification: `59e34ec400dd7be587deff2922b0342fe827afc6`, hosted Supabase 308 existing migrations through `20261201181200`.
- Local original QA: `swiftpress_reliability_qa_20261110` in `swiftpress-three-corrections-qa-20261110`, not modified.
- Disposable clone: `swiftpress_pkg_c02_disposable_fast1`. The draft SQL executed and COMMITTED on the clone, then the corrected pgTAP test executed **33/33 passing assertions**, with `1..33` and `ROLLBACK`.
- The disposable clone was already provisioned with a QA-only `realtime.messages` DEFAULT partition, by local `supabase_admin`, outside production. The immutable production Realtime reconciliation trigger was **not modified**. The missing partition previously caused an SQL failure before receipt assertions could complete.
- Tests verify protected manifest RLS/ACL, branch authorization, unavailable packages, stale source versions, 500-sheet atomic move (exactly two transactions), approval replay, destination pending receipt/confirmation, no duplicate movement and verified package scopes.
- Application CI tests, TypeScript, lint, Next.js build passed on earlier review head; must rerun after final changes.
- **Existing populated-database regressions passed 195/195** (240, 278, 282, 283, 292). Still unproven: browser preview E2E, concurrency under simultaneous writers, mixed-capacity/partial/opened receipt scenarios, and formal acceptance AT-01–AT-15.
- Separate GitHub `verify-correction02-disposable-db.yml` full-history replay is **blocked in pre-existing historical migrations** before the feature test. A green full 309-migration replay must not be claimed. Never edit applied migration versions to hide this problem.

## Verified local regression closure — 2026-11-11 17:21 Asia/Manila

User-operated local PowerShell regression runner at `3402aed1584123c9803b413e380b891befc18bb2` on the **disposable** database `swiftpress_pkg_c02_disposable_fast1` in `swiftpress-three-corrections-qa-20261110` completed **all five populated-database tests: 195/195 assertions**, each with PostgreSQL exit code 0 and an explicit `ROLLBACK`:

| Permanent test | Assertions | Result |
| --- | ---: | --- |
| 240 — Interbranch stock requests and transfers | 88/88 | PASS |
| 278 — Three controlled corrections | 37/37 | PASS |
| 282 — Branch-aware safe stock requests | 20/20 | PASS |
| 283 — Evidence-backed package adjustments | 17/17 | PASS |
| 292 — Protected interbranch package provenance | 33/33 | PASS |

Log directory reported locally:
`C:\Users\NICOLE~1\AppData\Local\Temp\swiftpress-c02-regressions-20261111-172136`.
The report was provided by the operator; these Windows log files are not remotely accessible via GitHub. No new migrations, inventory movements, QA fixture rows or hosted changes are asserted based on this report. The original QA database is not the disposable target.

**Test 250 passed (80/80)** on its dedicated disposable clone using a transaction-scoped empty-data prerequisite, after updating its synthetic source stock to honor the current branch-safe reserve rule. The original populated QA databases were not altered.

**CI full-history replay still blocked** before C02 tests due to unrelated prior migration ordering. Green application CI does **not** mean this workflow succeeded. Maintain architecture release HOLD for browser, concurrency, hostile-actor and sterile Test 250 validation.

## Verified Test 250 closure — November 11, 2026, 18:24 Asia/Manila

The operator executed `scripts/verify-correction02-250-isolated.ps1` at review commit
`ec2f2bf7ac71ed1e4d27da3853abe8c3af05e9fc` against the **dedicated disposable**
`swiftpress_pkg_c02_disposable_test250_v1`, cloned from previously verified
`swiftpress_pkg_c02_disposable_fast1`.

**Result: PASS, 80/80 pgTAP assertions, explicit ROLLBACK, PostgreSQL exit 0.**
Test 250's synthetic transfer setup was updated to comply with the existing
branch-safe stock reserve rule, using an authorized restock rather than weakening
`swiftpress_transfer_batches.enforce_minimum`; the production transfer rule is unchanged.
The wrapper confirmed the existing clone matched its original before running.
Original `swiftpress_reliability_qa_20261110` and `swiftpress_pkg_c02_disposable_fast1`
remain unchanged, and there were no hosted operations.

Operator-reported local evidence:
`C:\Users\NICOLE~1\AppData\Local\Temp\swiftpress-c02-test250-20261111-182439.log`.
Log content remains on the operator's local Windows machine and has not been independently
ingested or replayed by this GitHub action.

**Combined functional and database regression evidence: 275/275 passing
assertions across Tests 240 (88), 250 (80), 278 (37), 282 (20), 283 (17), and 292 (33).**
No need to repeat these completed tests absent behavior changes. The *new* C02
migration itself is unchanged from the passing draft.

**Remaining gates are not implied passed:** true simultaneous-writer concurrency,
more hostile-actor/partial/opened/mixed package transfer coverage, separate
two-Branch-Admin browser QA, historical migration replay CI, and formal
Architecture approval. This remains a draft and must not deploy.

## Candidate artifacts

- `supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql`: **candidate** additive release migration. Its behavioral SQL matches the successfully executed review draft exactly; only header comments differ. No migration is applied to production by adding it to the review branch.
- `supabase/tests/database/292_interbranch_package_provenance.test.sql`: permanent rollback-only version of the **33/33-passing** isolated fixture, plus Realtime parent check.
- Original review draft and QA fixture under `supabase/drafts/` remain available for byte comparison and audit.
- Filename version 20261201182000 is strictly greater than hosted latest `20261201181200`; check again before integration for newer migrations or version collision.
- This file was materialized directly from the tested draft in GitHub, **not generated by a local pinned Supabase CLI**. The pinned CLI generation/renaming procedure prescribed by the acceptance contract remains a review checkpoint; do not claim that procedure completed.

## Mandatory regression execution (isolated disposable DB ONLY)

- Tests 240, 278, 282, 283 are each `BEGIN; ... ROLLBACK;`; run on the **existing disposable clone**, not the original QA/hosted database. `283` has a Realtime partition fixture, so the test expects the QA-only DEFAULT already provisioned. Capture complete `ok`/`not ok`, assertion plan and exit status; psql exit 0 alone is insufficient.
- **Test 250 requires an EMPTY disposable prerequisite** with no profiles, branches, or active ink catalog; DO NOT run it on populated `swiftpress_pkg_c02_disposable_fast1`. Run separately on an authorized sterile QA baseline. Do not weaken the test's guard.
- Re-run permanent Test 292 after candidate integration. No production mutation or data backfill.
- Review exact grants, security definer owners, no direct browser writes, no historical verified state changes, and source/destination actor separation.
- Browser QA must cover source package choice and destination receipt with two authenticated Branch Admins; manual verification of any previously Unverified stock stays mandatory.

## Architecture decision / release checklist

- [x] Authoritative C02 RPC draft executed on existing disposable QA.
- [x] 33/33 rollback-only PostgreSQL functional/authorization tests passed.
- [x] New candidate migration version > last 308 production migrations, test 292 preserved.
- [x] Populated-database tests 240/278/282/283/292 passed, 195/195, all rollback-only.
- [x] Test 250 passed (80/80) on a separate disposable clone with required empty-data prerequisite and ROLLBACK.
- [ ] Independent concurrency and unverified/mixed-package coverage completed.
- [ ] CI fresh 309-migration replay repaired safely without changing historical applied files.
- [ ] Protected grants/RLS and transaction semantics independently reviewed.
- [ ] Staging UI/2-actor end-to-end QA completed on isolated database.
- [ ] Human Architecture approval for merge and hosted migration/deployment.

**Release decision: HOLD.** Do not merge/deploy or run migration against hosted Supabase until open gates are resolved.
