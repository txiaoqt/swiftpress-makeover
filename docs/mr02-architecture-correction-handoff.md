# MR-02 Architecture correction handoff

October 10, 2026, Asia/Manila. Codex SOL. Local correction evidence only.
Correction A's post-claim application lifecycle is corrected; its existing
Registered release SQL defect remains. Correction B is **not passing**: Test
212 exposed missing provider-payment identity acceptance. SQL changes are
stopped pending separate Architecture/Human authorization. No acceptance,
Git closure, integration or deployment is claimed.

## A. Initial/final state and incremental delta

Worktree: `D:\CAPSTONE\swiftpress-mr02-standardized-pricing`.
Branch: `module-mr02-standardized-pricing`.
Initial/final HEAD: `81e8b62d1cf05fe45c73a6e52ef306388c9d678d`.
Index remains unstaged. No Git write or hosted mutation occurred.

Exactly five paths comprise this correction round:

- Modified existing MR-02 `services/file-analyzer/app/supabase_gateway.py`.
- Modified existing MR-02 `services/file-analyzer/tests/test_mr02_policy_capability.py`.
- Appended focused coverage and imports to `services/file-analyzer/tests/test_worker.py`.
- Added `supabase/tests/database/212_mr02_colored_v7_paymongo_finalization.test.sql`.
- Added this correction handoff.

All original 23 MR-02 files remain present. SHA-256 comparison against the
start-of-round capture confirms 21 are byte-identical; only the two authorized
MR-02 gateway/capability paths differ. Earlier handoff/evidence archives are
preserved. All earlier migration files, including all three MR-02 migrations,
and frozen Tests 207/208/209 remain unchanged. Total worktree delta: 26 files.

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
?? app/super-admin/configuration/standard-pricing-actions.ts
?? components/super-admin/standard-pricing-groups.tsx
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
```

## B. Correction A: claimed capability failure

Root cause: `SupabaseGateway.claim_next_analysis` validated a successful claim,
then performed the Colored policy lookup before recording Guest routing
identity. Its exception reached unchanged `worker.py:115`, which returns from
`_fill_capacity` before creating `_consume`, so no heartbeat/release started.

At `supabase_gateway.py:137`, Guest identity now records before that lookup.
At `:152`, an unexpected/malformed policy calls the new
`_release_policy_blocked_claim` helper exactly once and re-raises the original
fail-closed `GatewayUnavailable`. The helper requires the claim's returned
worker identity to equal this worker's identity and calls the established
`release_analysis(analysis_id, worker_id)` RPC path. It never claims, directly
updates rows, manipulates attempts or starts a processor. A mismatched owner
receives no release attempt. Guest failures use `release_guest_file_analysis_attempt`;
Registered failures use `release_registered_customer_file_analysis_attempt`.

Unconfirmed/malformed/failed releases log `released=false` and
`lease_recovery_pending=true`. There is no false success, immediate retry or
fill-cycle reclaim loop. Durable ownership remains until the existing bounded
lease/recovery process acts. Local Guest routing is discarded after this
non-consumer path, even on release failure. Confirmed cancellation releases
use existing cancellation cleanup, with a safe pending-cleanup log if needed.
No raw dependency error, credential or private document evidence is logged.

Capability semantics are unchanged: only PGRST202/42883 selects pre-activation
V6; only the exact approved policy activates V7. Other errors, network failure,
wrong strings and malformed present values fail closed. Policy remains probed
only for actual Colored claims, never empty queues or B&W/Book Binding work.
No cache conceals deployment-stage policy changes. Successful claims retain
normal heartbeat, cancellation, shutdown and completion machinery unchanged.

Focused checks:

- Offline analyzer image: **81 passed, 2 deselected**; no complete analyzer campaign.
- New tests cover Registered/Guest valid policy, both missing-RPC codes,
  malformed values, 42501/55000/PT409/network errors, owned route, unconfirmed
  releases, local-state cleanup, cancellation cleanup, idle/non-Colored claims,
  no duplicate processing/fill loop, and successful owned heartbeat/completion.
- Modified Python syntax checks PASS; gateway/worker imports PASS.
- One rollback-only disposable SQL ownership/budget check: **7/7**.
  Both wrong owners return released=false. Guest owned release returns true,
  decrements attempts from 2 to 1 and clears durable ownership.

**Existing Registered SQL blocker:** effective
`release_registered_customer_file_analysis_attempt(uuid,text)` still contains
`attempt_count = pg_catalog.greatest(attempt_count - 1, 0)`, originally at
`20260829140000_create_durable_analyzer_worker_queue.sql:408`. The controlled
owned release raises 42883: PostgreSQL GREATEST is an expression, not the
qualified function named here. Its transaction leaves processing status,
worker identity, attempt count and lease unchanged. This is the previously
recorded baseline lint finding, not a new application regression. The gateway
now attempts release and accurately records pending recovery; it cannot promise
Registered budget restoration while that SQL defect exists. Guest restoration
is proven against the actual protected RPC. No release SQL was changed.

## C. Correction B: permanent Test 212

New identity: `212_mr02_colored_v7_paymongo_finalization.test.sql`.
Test reuses Test 209's rollback-scoped synthetic branch/customer, protected
completion, customer pricing/Proceed, locked payment and service-role patterns.
It uses two one-page files (V7 visual and text-only), A5 C2S Glossy 120, three
copies and locked PHP 33.00 / 3300 centavos. No provider calls or real funds.

**Final result: 113/114**, exactly one preserved failure:

```text
not ok 33 - missing provider payment identity: protected rejection
# have: ZX001
# want: 22023
```

ZX001 is the test harness sentinel raised only after the confirmation RPC
returns successfully. Every negative probe is contained in a subtransaction;
the sentinel rolls back even unexpectedly accepted work. Thus the no-order /
unchanged-state assertions for this one probe establish harness rollback,
**not** a successful production rejection. The whole fixture also ROLLBACKs.

Passing positives establish exact V7 algorithm/version admission, locked
centavo amount, one Confirmed order, converted submission, successful payment,
provider/event evidence, one queue entry, same order on repeated confirmation,
unchanged successful payment, no extra order, unchanged JSONB and canonical text
snapshot, exact component quantities/rate IDs, A5 stock and three copies.

Passing negatives cover incorrect amount, invalid/mismatched checkout identity,
malformed nonnull provider-payment identity, missing event/timestamp, browser
caller and untrusted service-role claims, conflicting failed payment state,
version/algorithm mismatch, unsupported algorithm, tampered V7 policy and pixel
evidence. Snapshot/component/payment/submission rollback assertions accompany
each probe. No frozen test was changed or rerun.

**Actual source finding:** existing payment SQL at MR-02 migration `:1551`
uses `p_provider_payment_id !~ '^pay_[A-Za-z0-9]+$'` without an explicit NULL
check. With otherwise valid trusted parameters, NULL yields SQL unknown, the
IF does not reject, and the RPC finalizes V7 with missing provider payment
identity. The regex-only guard also exists in the earlier V6 definition; this
is not evidence that MR-02 invented that original guard. It is a financial
boundary defect exposed by the newly required focused test.

**Payment SQL modification: none.** Per directive Section 3, implementation
stops before financial SQL corrections. Smallest proposed correction for
separate authorization: explicitly reject NULL provider-payment identity
alongside the existing regex guard, retaining signature, owner, ACL, fixed
search path, trusted caller, amount, locking and idempotency behavior. Architecture
must approve the forward-only implementation scope before it is applied.

## D. Compatibility and safeguards

B&W, Book Binding and missing-capability V6 behavior pass focused gateway checks.
Historical V4/V5/V6 processors/snapshot interpretation were not modified; prior
compatibility evidence remains, without an unnecessary repeat campaign.
Models, orchestrator, worker production source, approved prices/UI, V7 coverage,
CMYK inventory, notifications, checkout initiation and provider integration are
unchanged. No SQLSTATE 40001, new polling/cache/retry service or authority change.
No environment/dependency/scaling/CPU/memory change. The 523-page analyzer issue
remains paused/out of scope. MR-08 comprehensive verification remains deferred.

## E. Evidence, environment and required decisions

Existing local tooling only. PostgreSQL used network-disabled disposable
`swiftpress-mr02-correction-check-v2`, read-only workspace mount and the existing
password-free synthetic baseline. Existing MR-02 migrations replayed unchanged.
No original QA or hosted database was mutated. The test container is stopped;
no historic evidence or container data was deleted.

The old final-check container could not restart its one-time init command.
The first new disposable bootstrap failed because initdb was invoked as root;
starting the second with the established postgres OS user resolved it. Initial
Test 212 aborted on a synthetic failed-payment timestamp constraint; the fixture
was corrected, with its NULL-identity failure retained. The narrow release
fixture initially named a nonexistent queued_at column; corrected fixture
completed 7/7. Initial import command quoting failed; corrected import exited 0.
These were development/fixture failures, not silently omitted pass claims.

Raw local ignored evidence:

- `node_modules/mr02-correction-analyzer.log` (81/81 selected tests).
- `node_modules/mr02-correction-test212-final.log` (113/114).
- `node_modules/mr02-correction-release-contract-final.log` and `.sql`
  (the SQL is `mr02-correction-release-contract.sql`; 7/7 known-contract checks).
- `node_modules/mr02-correction-initial-state.json` and
  `mr02-correction-preservation-check.json` (status/hashes; no credentials).

Exact focused command:

```text
python -m pytest -p no:cacheprovider tests/test_mr02_policy_capability.py tests/test_gateway.py tests/test_worker.py -k 'not one_hundred and not two_worker_identities' -q
psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -f /workspace/supabase/tests/database/212_mr02_colored_v7_paymongo_finalization.test.sql
```

psql exits zero on pgTAP assertion failures; the TAP result, not exit status,
determines Test 212 failure. TypeScript/ESLint/build/full suites were not rerun.
`git diff --check` PASS. The four frozen Test 207 differences remain as documented.

Separate authorization is required for (1) the NULL provider-payment guard and
(2) a forward-only repair of the existing Registered GREATEST release defect,
with protected ownership/grants preserved. Neither SQL correction is implemented.
Architecture re-review remains necessary; Correction B's acceptance criterion
is not met, and Registered controlled-release budget protection remains limited
by the existing SQL defect.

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
