# MR-02 protected SQL correction handoff

October 10, 2026, Asia/Manila. Codex SOL. Human-approved bounded local SQL
corrections implemented and focused checks passed. Architecture re-review is
pending. No Git closure, integration, hosted migration, deployment or production
acceptance is claimed. This supplements, without rewriting, prior handoffs.

## A. Repository state and exact incremental delta

Worktree: `D:\CAPSTONE\swiftpress-mr02-standardized-pricing`.
Branch: `module-mr02-standardized-pricing`.
Initial/final HEAD: `81e8b62d1cf05fe45c73a6e52ef306388c9d678d`.
All changes remain unstaged. No Git write or hosted mutation occurred.

Five paths changed in this round:

- New `supabase/migrations/20261010123000_mr02_correct_registered_analysis_release.sql`.
- New `supabase/migrations/20261010124000_mr02_reject_null_paymongo_required_inputs.sql`.
- Updated `supabase/tests/database/212_mr02_colored_v7_paymongo_finalization.test.sql`:
  only two added NULL checkout/centavo rejection probes, each retaining the
  existing six rejection/state assertions. No existing assertion weakened.
- New `supabase/tests/database/213_mr02_registered_analysis_release.test.sql`.
- New this handoff, `docs/mr02-protected-sql-correction-handoff.md`.

The migration timestamps were unused and follow 20261010122000. All original
23 MR-02 implementation files and the completed claim-lifecycle correction
remain byte-identical to this round's preflight. Of 26 earlier files, only Test
212 changes. Previous handoff evidence is intact. All 185 tracked immutable
migration blobs match HEAD under repository-aware Git hashing. The original
three MR-02 migration files and frozen Tests 207/208/209 are unchanged. Final
worktree inventory is 30 paths, with zero staged paths.

Initial `git status --short`:

```text
 M app/guest/order/draft/[submissionId]/analysis/page.tsx
 M app/order/draft/[submissionId]/analysis/page.tsx
 M app/super-admin/configuration/page.tsx
 M components/super-admin/global-configuration-management.tsx
 M lib/order/registered-customer-colored-print.test.mjs
 M lib/order/registered-customer-colored-print.ts
 M services/file-analyzer/app/models.py
 M services/file-analyzer/app/orchestrator.py
 M services/file-analyzer/app/supabase_gateway.py
 M services/file-analyzer/tests/test_worker.py
?? app/super-admin/configuration/standard-pricing-actions.ts
?? components/super-admin/standard-pricing-groups.tsx
?? docs/mr02-architecture-correction-handoff.md
?? docs/mr02-implementation-handoff.md
?? lib/super-admin/standard-pricing-loader.ts
?? lib/super-admin/standard-pricing.test.mjs
?? lib/super-admin/standard-pricing.ts
?? services/file-analyzer/app/processors/colored_print_v7.py
?? services/file-analyzer/tests/test_colored_v7.py
?? services/file-analyzer/tests/test_mr02_policy_capability.py
?? supabase/migrations/20261010120000_mr02_standardized_pricing_groups.sql
?? supabase/migrations/20261010121000_mr02_colored_v7_commercial_policy.sql
?? supabase/migrations/20261010122000_mr02_consistent_document_pricing_reads.sql
?? supabase/tests/database/210_mr02_standardized_pricing_groups.test.sql
?? supabase/tests/database/211_mr02_colored_v7_commercial_policy.test.sql
?? supabase/tests/database/212_mr02_colored_v7_paymongo_finalization.test.sql
```

## B. Registered release correction

Only effective definition change:

```diff
- attempt_count = pg_catalog.greatest(attempt_count - 1, 0)
+ attempt_count = GREATEST(attempt_count - 1, 0)
```

Source matched the immutable original release body before editing. The new
migration patches the current pg_get_functiondef text under the established
owner, rather than reformatting or rebuilding the function. Its normalized
baseline-definition MD5 is `2870ddcb03433dd3b8d47c8824a69e21`.

Permanent Test 213: **28/28 PASS** against actual disposable PostgreSQL.
Owned release returns the established JSON result, requeues, clears worker/
lease through the existing trigger, restores attempts 2 -> 1 and resets existing
processing metadata. Attempts 1 -> 0 and synthetic floor 0 -> 0 never go negative.
Wrong owner, duplicate release and a stale previous owner after a real protected
re-claim return false without mutating the analysis. Protected re-claim increments
1 -> 2; its new owner releases back to 1. Expired submission still returns the
canceled submission identity, fails analysis with canceled evidence, clears
ownership and preserves its prior attempt count. Guest wrong-owner and successful
release preserve their existing behavior and budget. No Guest SQL changed.

Release retains owner `swiftpress_file_analysis_owner`, jsonb result, identical
argument types, VOLATILE, SECURITY DEFINER and `search_path=pg_catalog`.
Its ACL remains exactly:

```text
{swiftpress_file_analysis_owner=X/swiftpress_file_analysis_owner,service_role=X/swiftpress_file_analysis_owner}
```

No application-side attempt update, worker retry/heartbeat/recovery change,
capability fallback change or new traffic/polling was introduced. Previous
81 passing focused gateway/capability/worker tests are reused because all those
files are unchanged; protected SQL claim/release is newly verified by Test 213.

## C. PayMongo mandatory-input correction

Only change is three guards in the existing initial invalid-payload condition:

```diff
- IF p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
+ IF p_checkout_session_id IS NULL
+    OR p_provider_payment_id IS NULL
+    OR p_amount_centavos IS NULL
+    OR p_checkout_session_id !~ '^cs_[A-Za-z0-9]+$'
```

All following regex, positive amount, timestamp/event validation and entire
finalization body remain exact. The migration's normalized baseline-definition
MD5 is `c960d7e0a93ad2f8c9c4c398ab383580`.

Before replacement, a narrow rollback-only probe established all three NULL
inputs were accepted: **23/26** (three expected failing rejection assertions).
The sentinel rolled back those wrongly accepted calls; it was not presented as
a production rejection. After correction, permanent Test 212: **126/126 PASS**.
Each NULL provider-payment ID, checkout-session ID and centavo amount now raises
the actual protected SQLSTATE **22023**, rather than the harness sentinel ZX001.
Their order count stays zero, payment and submission states stay unchanged, and
locked snapshot/components/rate references remain unchanged.

Valid V7 finalization retains exact algorithm/version admission, 3300-centavo
locked total, provider payment/event evidence, one Confirmed order, one queue
entry, converted submission, A5 C2S Glossy 120, three copies, component quantities
and immutable rate references. JSONB and canonical-text locked snapshots remain
identical. Repeated valid confirmation returns the same order/idempotent result,
creates no additional order, and does not modify successful payment evidence.

Existing malformed/mismatched identity, amount, caller/claims, paid-time/event,
conflicting payment, version/algorithm and tampered V7 evidence rejection tests
remain passing. Rejection tests compare actual SQLSTATE before assessing state;
accepted calls are still safely rolled back by sentinel and would fail the test.

Payment retains owner `swiftpress_registered_order_owner`, jsonb result,
identical signature, VOLATILE, SECURITY DEFINER, `search_path=pg_catalog` and
`statement_timeout=60s`. ACL remains exactly:

```text
{swiftpress_registered_order_owner=X/swiftpress_registered_order_owner,service_role=X/swiftpress_registered_order_owner}
```

Trusted authority, row locks, provider formats/evidence, amount matching, valid
idempotency, queues, all service branches and locked money/history are unchanged
outside the explicitly authorized mandatory NULL rejection.

## D. Independent structural, replay and compatibility evidence

Both migrations are transactional, dynamically use CREATE OR REPLACE under the
correct owner, and fail closed on unexpected function source or security state.
They capture/compare every pg_proc column except the intentionally modified
prosrc, retain explicit expected ACL/config/owner checks, revoke temporary schema
CREATE and postgres SET-role authority, and compare full role membership and
public schema ACL before completion. Existing ADMIN-only memberships are retained.
No PUBLIC EXECUTE, table, RLS policy or permanent privilege is added.

Independent post-replay comparison of **351 public functions** proves exactly
these two definitions changed. Full effective text equals its expected approved
replacement, including preserved original line endings. Target metadata,
function identities, signatures/results, ACLs, owners, volatility/security/config,
all other function definitions, memberships and public schema privileges match.
The public application contract remains **41 base tables**.

Guard tests deliberately changed the release body and payment timeout in
rollback-only transactions. Both rejected drift with **55000**, and complete
captured catalog equality proved rollback. Both migrations then replayed in order
and committed successfully. Re-applying each corrected definition is deliberately
rejected with 55000 by the forward-only expected-source guard; catalog/security
remain unchanged. These migrations are forward-only, not idempotent replay scripts.

After all focused checks, counts and row digests across all 41 public tables
match the pre-test capture. The catalog/security snapshot also matches the
post-migration capture. Thus test setup/finalization/cancellation fixtures leave
no persistent application-row or privilege changes. Evidence exports only
counts/digests, not private rows, customer documents or database dumps.

Directly affected historical payment compatibility:

- Unmodified existing Test 162: **18/18 PASS** (V4/V5 finalization, V4 repeated
  idempotency, malformed/unsupported snapshot rejection and protected metadata).
- Narrow V6 fixture reusing Test 209 page evidence: **12/12 PASS**, including
  customer lock, successful payment, one order, exact locked snapshot and repeat
  idempotency. The frozen Test 209 file was not changed or rerun in full.

B&W, Book Binding, Photo and Tarpaulin branches are byte-identical inside the
mechanically compared payment definition. Their full vertical suites were not
rerun. Pricing defaults/rate IDs, algorithms/classification thresholds, physical
CMYK inventory, notifications and historical snapshots were not edited.
All earlier analyzer/application files remain unchanged. No SQLSTATE 40001,
new worker architecture, resource allocation or memory-management change.
The 523-page memory-pressure issue stays paused and out of scope.

## E. Tests, limits and review package

| Focused check | Result |
|---|---|
| Test 213 | 28/28 PASS |
| Test 212 | 126/126 PASS |
| Existing Test 162 | 18/18 PASS |
| Narrow historical V6 payment check | 12/12 PASS |
| Exact effective definitions and protected metadata | PASS; only two approved changes among 351 functions |
| Transactional drift guards / already-corrected guards | Expected 55000 rejections; rollback/catalog preservation PASS |
| All 41 public row-count/digest comparisons after tests | PASS |
| Earlier source / 185 tracked migrations / frozen Tests 207-209 | Preserved |
| git diff --check | PASS |

Actual focused database command shape:

```text
psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -f <focused test or migration>
```

All database work used the existing isolated disposable
`swiftpress-mr02-correction-check-v2`, with network disabled and read-only source
mount. The container is stopped after evidence capture. No original QA or hosted
data was mutated. No real provider requests, env/dependency changes, deployment,
Git writes or destructive cleanup occurred.

Disclosed failures: the pre-fix three NULL probes deliberately produced three
failed pgTAP assertions (accepted invalid inputs); all are corrected and covered
in Test 212. The first drift-probe helper omitted the semicolon after exported
pg_get_functiondef and failed with 42601; correcting only that disposable helper
produced the required 55000 rejection/rollback proof. No final focused test fails.
Expected guard-rejection exit codes are intentional checks, not passing migrations.
No focused test was skipped. Prior four frozen Test 207 differences are preserved,
not reclassified or hidden. No full analyzer/database campaign, TypeScript/ESLint,
production build or browser campaign was repeated. Comprehensive MR-02 + MR-08
hard verification remains deferred until MR-08.

No unresolved defect or environment blocker is identified within these two
approved corrections. This limited evidence is not a claim that every SwiftPress
workflow was retested. Architecture must independently review before acceptance.
Future rollout remains separate and requires the existing hosted read-only pricing
verification and controlled application/worker/database activation plan.

Evidence ZIP: `%TEMP%\swiftpress-mr02-protected-sql-review-evidence.zip`.
Includes the five incremental file snapshots, the incremental patch, manifests,
exact before/after definitions and diffs, catalog/security comparison, row digests,
focused logs/fixtures, pre-fix failures and this handoff. Credentials, .env files,
customer artifacts, database dumps and node_modules directory are excluded.

Final `git status --short`:

```text
 M app/guest/order/draft/[submissionId]/analysis/page.tsx
 M app/order/draft/[submissionId]/analysis/page.tsx
 M app/super-admin/configuration/page.tsx
 M components/super-admin/global-configuration-management.tsx
 M lib/order/registered-customer-colored-print.test.mjs
 M lib/order/registered-customer-colored-print.ts
 M services/file-analyzer/app/models.py
 M services/file-analyzer/app/orchestrator.py
 M services/file-analyzer/app/supabase_gateway.py
 M services/file-analyzer/tests/test_worker.py
?? app/super-admin/configuration/standard-pricing-actions.ts
?? components/super-admin/standard-pricing-groups.tsx
?? docs/mr02-architecture-correction-handoff.md
?? docs/mr02-implementation-handoff.md
?? docs/mr02-protected-sql-correction-handoff.md
?? lib/super-admin/standard-pricing-loader.ts
?? lib/super-admin/standard-pricing.test.mjs
?? lib/super-admin/standard-pricing.ts
?? services/file-analyzer/app/processors/colored_print_v7.py
?? services/file-analyzer/tests/test_colored_v7.py
?? services/file-analyzer/tests/test_mr02_policy_capability.py
?? supabase/migrations/20261010120000_mr02_standardized_pricing_groups.sql
?? supabase/migrations/20261010121000_mr02_colored_v7_commercial_policy.sql
?? supabase/migrations/20261010122000_mr02_consistent_document_pricing_reads.sql
?? supabase/migrations/20261010123000_mr02_correct_registered_analysis_release.sql
?? supabase/migrations/20261010124000_mr02_reject_null_paymongo_required_inputs.sql
?? supabase/tests/database/210_mr02_standardized_pricing_groups.test.sql
?? supabase/tests/database/211_mr02_colored_v7_commercial_policy.test.sql
?? supabase/tests/database/212_mr02_colored_v7_paymongo_finalization.test.sql
?? supabase/tests/database/213_mr02_registered_analysis_release.test.sql
```
