# Correction #2 — Single Pre-Release Gate / Controlled Production Release

**Scope:** Combine remaining technical tests and independent Architecture review into **ONE release-readiness decision**. Human browser QA is **AFTER production deployment**, as directed by the owner.

**Review baseline:** PR #28, branch `module-package-provenance-review-20261111`. Migration candidate `20261201182000_protected_interbranch_package_provenance.sql`. No changes to historic migrations, hosted Supabase or production Vercel from this document.

## Evidence already CLOSED — DO NOT re-run by default

| Permanent PostgreSQL test | Count | Source |
|---|---:|---|
| 240 — Interbranch transfers | 88/88 | operator-reported isolated PostgreSQL, rollback |
| 250 — Seven corrections packages | 80/80 | operator-reported independent disposable clone, rollback |
| 278 — Three controlled corrections | 37/37 | operator-reported isolated PostgreSQL, rollback |
| 282 — Safe stock requests | 20/20 | operator-reported isolated PostgreSQL, rollback |
| 283 — Evidence-backed adjustments | 17/17 | operator-reported isolated PostgreSQL, rollback |
| 292 — Protected physical transfer provenance | 33/33 | operator-reported isolated PostgreSQL, rollback |
| **TOTAL** | **275/275** | All six passed, no hosted writes |

Latest passing old Test 250 run: commit `ec2f2bf7ac71ed1e4d27da3853abe8c3af05e9fc`, disposable `swiftpress_pkg_c02_disposable_test250_v1`. Original QA `swiftpress_reliability_qa_20261110` and primary disposable `swiftpress_pkg_c02_disposable_fast1` protected.

Application lint, TypeScript, build, supplier and package proposal jobs all passed at `a8115e0b92f04eb4434cee8f8d06cdd03ff03a67`. PR remains draft and unmerged.

## One combined mandatory pre-release check (not separate approval loops)

**A. Focused NEW tests, in a disposable clone only.** Do not repeat 275 assertions. Run real concurrent independent database connections (transfer/transfer and transfer/stock adjustment/print-release); check serialization/retry and immutable provenance, exact source/destination ledger deltas, no duplicate movements. Include explicit security and edge-case fixture for wrong source/recipient actor, stale versions, conflicting operation replay, previously unverified source/destination, opened partial and mixed-capacity groups, and mismatch withholding verification. Each test must capture planned and actual assertion counts and PostgreSQL exit code.

**B. Architecture review in the SAME gate.** Check owner, definer search_path, grants, private table RLS, actor authorization, correct lock order, atomic quantity timing vs pending receipt, no historical backfill or synthetic Verified status, and app fail-closed handling. Ensure migration version remains greater than latest hosted applied version. Evaluate whether any newly discovered issue invalidates 275 test evidence; rerun affected tests only, not all by habit. Check GitHub CI at the final candidate commit.

**C. Existing full-replay CI issue — openly classify, do not mask.** GitHub `Correction 02 - Disposable PostgreSQL Integration` currently fails **before** Correction #2: it tries `20261026014455_extend_managed_guest_eventual_retry.sql` and references `swiftpress_abandoned_drafts.executions` before that relation exists, SQLSTATE 42P01. This is an existing historical migration-order problem, not a C02 assertion failure. Never rewrite an applied migration, suppress the error, or call CI green. Architecture must either get the full replay passing on a separately reproduced canonical historical baseline, or explicitly record an approved release exception based on verified full-latest isolated Postgres QA, exact hosted migration inventory and independent security/concurrency test evidence.

**D. One decision:** PASS only if A+B pass and C is resolved or explicitly risk-accepted by Architecture and the owner. Otherwise HOLD with concrete failure only. No repeated round trips to ask for the same already supplied data.

## Combined deployment after approval (one controlled release operation)

1. Verify PR head/base and latest hosted migration sequence; review exact version and final diff; approve and merge the agreed candidate into `database-architecture` only after A–D pass.
2. Run additive Supabase migration using authorized release process and confirm migration record, protected RPC metadata, and schema reload.
3. Confirm production Vercel READY is on the approved merge SHA, and run **non-mutating** production health/contract checks. No invented deployment success.
4. **Then** hand over LIVE production to Human QA for Source Branch Admin manifest, Destination Branch Admin physical receipt, Unverified history, mismatches, and notification/stock checks. Human QA is not a pre-deployment blocker, but failed post-deployment QA triggers normal rollback/remediation governance.

**Current status (revised branch candidate): HOLD.** The original 275/275 assertions were executed against an earlier candidate and are retained as *historical baseline evidence only*. Subsequent branch commits added protected legacy RPC guards for transfers and manual adjustments, durable destination discrepancy reporting, and changed 283/292 test expectations. These changed SQL and test files have **not** passed a fresh isolated PostgreSQL execution. A–D remain OPEN. No production merge, migration or Vercel deployment is authorized.
