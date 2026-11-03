# Architecture handoff — retention compatibility corrections

**NOT SAFE TO MERGE.** Local implementation and verification only. Registered
payment preparation and Registered creation are corrected separately. The current
Photo/Tarpaulin cancellation finalizer still conflicts with retention; making it
succeed without first addressing the application's legacy path-only Storage removal
would violate the approved deletion boundary. See [AUDIT.md](AUDIT.md) for the exact
reproduction, authorization/operation matrices and proposed separate package.

## Separate correction inventory

The previous payment correction remains byte-identical:

- `supabase/migrations/20261201163000_retention_registered_payment_parent_lock.sql`
- `supabase/tests/database/259_retention_registered_payment_parent_lock.test.sql`
- `supabase/tests/concurrency/259_retention_payment_parent_lock.mjs`
- Its 26 evidence/harness files under `supabase/operations/retention-payment-lock-correction/`.

This creation/cancellation-audit task adds six implementation/permanent-test files:

- `supabase/migrations/20261201164000_retention_registered_creation_deadline_compatibility.sql`
- `supabase/tests/database/260_retention_registered_creation_workflow.test.sql`
- `supabase/tests/database/261_retention_guest_manual_workflows.test.sql`
- `supabase/tests/database/262_retention_creation_authorization.test.sql`
- `supabase/tests/database/263_retention_cancellation_finalization.test.sql` — intentionally retained failing regression.
- `supabase/tests/concurrency/260_retention_creation_cleanup.mjs`

Every evidence/harness file is separately enumerated with SHA256 in
[inventory.json](inventory.json); source before/after hashes and preservation
comparisons are in [preservation.json](preservation.json). Historical intermediate
harnesses and failed attempts are evidence, not additional migrations. The current
permanent SQL files are authoritative; do not regenerate them using earlier
intermediate build scripts. Only migrations 163000 and 164000 are installable
compatibility corrections. Recorded catalog function definitions are read-only
inspection exports, not replacement migrations.

## Verified causes and corrections

1. Payment: the retention trigger's SELECT FOR UPDATE could see zero rows for an
   authorized locked Registered quotation even though ordinary SELECT saw one.
   Migration 163000 adds the reviewed owner-only locked-parent USING policy with
   WITH CHECK(false), guarded against exact predecessor policy/grant composition.
   The actual payment RPC now succeeds with triggers enabled and locks one parent.
   Owner/browser direct status/id/expiration changes remain rejected. No payment
   amounts or protected function/trigger bodies changed.
2. Creation: BEFORE INSERT sets expires_at to created_at + 24h, then the old
   Registered INSERT policy's expires_at IS NULL check raises 42501 on the actual
   INSERT. Migration 164000 changes just that check to finite creation plus the
   exact mandatory 24h deadline. Every ownership/role/branch/service/default check
   is retained. Nine predecessor failures and reapplication are rejected.
3. Cancellation: an accepted request expires an uploaded draft, then the unchanged
   service finalizer's order_files UPDATE raises 55000. Current application code
   would physically remove the returned bucket/path objects if allowed through.
   This is deliberately **unfixed** pending the specific Architecture proposal
   in AUDIT.md. It is not classified as an obsolete fixture or hidden by retries.

The initial 42501 and corrected enabled-trigger success are in
[failure-before.json](failure-before.json) and [creation-after.json](creation-after.json).
Previous payment before/after evidence remains in the payment correction folder.
All normal operations in new tests use current protected branch onboarding.
Synthetic analyzer results/provider events are labeled; no real documents or
credentials are used. Financial, payment, inventory, trigger and role bodies are
unchanged. Original Package 1 24h deadlines, one-hour completed retention, Manual
expiration authority, CP03A protections and MR09 candidate metadata are preserved.

## Exact local verification

| Permanent database test | Passed | Failed |
|---|---:|---:|
| 216 installment lifecycle | 38 | 0 |
| 239 managed receipt/reconciliation | 34 | 0 |
| 256 trusted retention, unchanged | 88 | 0 |
| 257 Manual absolute expiration, unchanged, serial clock-sensitive run | 49 | 0 |
| 258 Backend Package 2, unchanged | 21 | 0 |
| 259 payment lock compatibility | 43 | 0 |
| 260 complete Registered workflow | 30 | 0 |
| 261 Guest/Manual workflow and all service creation identities | 20 | 0 |
| 262 creation authorization/cancellation requests | 23 | 0 |
| **Required and new passing subtotal** | **346** | **0** |
| **263 current cancellation finalization** | **6** | **4** |
| 228 counter pending checkout, supplementary | 39 | 0 |

These are distinct selected final results, not a sum of repeated attempts.
[verification-summary.json](verification-summary.json) maps exact files and retained
TAP. All DB test data/temporary privileges roll back. Test 257 ran with no concurrent
local test/benchmark load; its assertions and timing were not weakened. A concurrent
benchmark ALTER POLICY/fixture role-DDL experiment caused a test-harness deadlock
in one 258 attempt; that raw result is retained and its serial rerun passes 21/21.
An early creation-race harness incorrectly waited for a second creation before
releasing the first transaction; the existing branch serialization correctly
blocked it. Its test-owned transaction was rolled back, and the corrected test
verifies the definite lock timeout and subsequent distinct explicit intent.

Real sessions in [concurrency.json](concurrency.json) prove the payment parent lock,
expiration lock, no expired payment admission, one owned payment and read-only
recovery after a simulated lost successful response. No ambiguous mutation is
replayed. [creation-concurrency.json](creation-concurrency.json) proves invisible
uncommitted creation, existing branch serialization, two canonical new drafts and
concurrent disabled cleanup. Destructive cleanup is never dispatched.

Python: 144 passed, one baseline-dependent simulation initially skipped; after
mounting the preserved baseline, that exact simulation passes separately. Thus
**145 distinct tests passed, 0 failed**, with two existing dependency deprecation
warnings. Both XML reports are retained. No passing suite was needlessly repeated.

Application: **130 passed, 1 failed / 131**. The failed Manual accordion markup
assertion is present byte-for-byte (normalized line endings) in committed baseline,
as is its target component; hashes in `baseline-application-failure.json` prove
this. No UI/test expectation was changed. The earlier sandbox-blocked Node attempt
is preserved separately from the executed suite.

TypeScript `tsc --noEmit`, scoped ESLint for the five Package 2 TS/TSX files, and
`git diff --check` pass. Migration checks include CLI-created names, dependency
ordering after 160000/161000/162000, real disposable installation, 10 payment and
9 creation negative guards, creation reapplication rejection and protected catalog
postconditions. No lint/build/hosted acceptance is inferred from these checks.

## Legacy fixture results and unresolved assertions

The unchanged focused legacy batch 038/039/040/041/042/049/050/051/059/075/076/
160/164/173/180/218/228 records **604 passes, 35 assertion failures and 8 aborted
files**. Aborted files are not counted as successful completed tests. Detailed
assertion/error lists remain in verification-summary.json and the raw batch JSON.

Confirmed obsolete assumptions include nullable Registered expiry and historical
service-column grants in 038, the 40-table checkpoint in Guest tests, direct
branch/admin seeding without current onboarding, and 076's absent Storage bucket.
Guest 164/173 fixtures are rejected by current operating-hours admission. Current
onboarded public-RPC workflow tests are provided separately; original assertions
are preserved. This does **not** label every historical failure obsolete: 039's
42501 vs P0002 response mismatch and 218's six balance-collection assertions remain
unresolved legacy verification limits. Test 180's raw fixture lacks service context;
adding only that context exposes the real cancellation finalizer defect reproduced
without fixture substitution in 263. The new defect is a blocking source issue.

Manual protected configuration/counter order/Human abandonment pass with explicitly
synthetic accepted file/analyzer evidence. Successful managed upload registration
is not established because the existing exclusive writer boundary/model acceptance
is disabled. Its fail-closed response is tested. A rollback-only attempt to set
only admission readiness was rejected by the coordinator constraint; no model
acceptance/reference/image digest was fabricated and no gate remains enabled.
This is a documented verification gap, not a claimed complete Manual upload flow.
No code or verification assertion was changed to bypass that boundary.

## Performance evidence and limits

The 58.3% reduction remains an **offline virtual-clock simulation**, reproduced
against the actual old/new scheduler source. At the deployed 15s/30s base intervals:

| Idle daily gateway requests | Before | After |
|---|---:|---:|
| Interactive | 14,400 | 4,800–4,802 |
| General | 8,640 | 4,800–4,802 |
| Combined | 23,040 | 9,600–9,604 |

Across five seeds each, pickup remains below 30s and recovery below 60s after lease
expiry in this simulation. These are not measured production counts or throughput
claims. Dedicated heartbeat ownership, jitter and bounded fallback remain unchanged.
The original protected-owner recovery selection evidence remains unchanged:
4,354 ? 3,309 median buffer hits (24.0% lower), 462.80 ? 452.04ms median with large
noise; no substantial elapsed-time improvement is asserted.

This task retains 120 initial and 120 alternating/counterbalanced full-function
EXPLAIN ANALYZE/BUFFERS samples. Initial phase timings were noisy, so a
counterbalanced comparison was added instead of claiming a regression or gain.
Its before/after median buffers are identical for every sampled path:

| RPC path | Before ms | After ms | Buffers both phases |
|---|---:|---:|---:|
| Generic Registered analysis read | 916.297 | 860.134 | 13,262 |
| B&W configuration | 143.886 | 110.782 | 3,950 |
| Colored configuration | 161.746 | 95.742 | 3,924 |
| Financial state | 79.140 | 75.030 | 720 |
| Combined analysis claim | 171.520 | 182.395 | 454 |

Outer plan structures match. No extra scans/buffer cost is observed from the
INSERT-only predicate correction. FunctionScan plans do not expose every nested
function plan; wall-clock ranges remain noisy (some seconds), and the claim median
is 6.3% higher in this comparison. Do not attribute that timing causally to this
policy or treat it as production regression/improvement. Source/metadata confirms
no SELECT/UPDATE read policy, claim logic or function body changed. Full plans,
statistics and comparison are in performance*.json and plan-comparison.json.

No Azure/Vercel/Supabase region, replica, timeout, privilege or hosted configuration
change occurred. Region/network effects and the production memory/swap symptoms
remain unverified hypotheses. No notification infrastructure was added. Package 2
redundant empty stale-recovery scans and its documented pickup tradeoff remain.

## Preservation and integration decision

The exact original Package 1 **63/63 files**, pre-payment combined **124/124 files**,
and pre-creation combined **153/153 files** match their recorded SHA256 values.
The new source delta is additive and separately inventoried. `inventory.json`
contains the complete combined tracked/untracked Git delta, split into Package 1,
Package 2, payment compatibility and creation/cancellation-audit compatibility.
The manifest excludes only its own self-referential hash.

Branch and HEAD remain the authorized branch/base, index empty. No staging,
commits, pushes, merges, rebases, deployments, live QA, hosted changes or physical
Storage deletion occurred. All retention maintenance/deletion and all seven CP03A
gates remain OFF, verified in catalog-after.json. Architecture review is still
required. Both additive policies can be reviewed independently, but **neither
package pair nor the complete combined delta is ready for integration** until
cancellation closure is reconciled with exact-generation cleanup and the remaining
required workflow verification gaps are resolved.
