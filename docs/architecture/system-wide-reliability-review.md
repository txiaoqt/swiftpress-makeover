# System-wide Reliability and Performance Correction

**Technical recommendation: conditional GO for Architecture/Human-controlled production integration.**
The owner now requires all Human QA and Browser QA after production deployment;
those journeys are deferred, never counted as passed and are not independent
release blockers. No confirmed unresolved defect was found in the modified
execution contracts. Architecture must explicitly disposition the unverified
real-broker/production-load risks and retained historical fixture limitations.
This recommendation is not source acceptance, Git closure or deployment authority.

## Final source review: Registered Colored reconciliation

The targeted Architecture finding is **confirmed and corrected locally**. The
accepted frozen candidate could strand completed-but-obsolete File A after File B
was durably admitted, stale reconciliation timed out, and an independent worker
completed B. With every status completed, the component stopped its recovery
timer; the quotation correctly continued rejecting A. This required manual
intervention. Accepted SQL evidence established the database fences, not automatic
recovery of this client state.

One deterministic Node scenario executes the actual Registered upload component,
recovery hook, server action and result parser with controlled RPC/worker outcomes.
Against the three byte-exact runtime sources from the independently accepted ZIP,
it fails specifically because zero recovery timers remain after both statuses
complete. With this correction it passes, including a full component remount:
one admission of B, the original reconciliation timeout, one successful bounded
reconciliation retry, dispatch of only requeued A, preservation of completed B,
and no remaining timer after successful reconciliation/completion. This is
component/backend orchestration evidence, not browser or real-broker acceptance.

The component records uncertain reconciliation in its existing session-scoped
analysis-attempt marker, keyed by submission/service/file identities. It arms
before Colored Proceed so a lost action response retains intent, restores only
that explicit marker after remount, and clears it on confirmed reconciliation.
Completed status alone cannot clear it or announce successful completion. The
hook uses the existing four scheduled attempts (30/120/150/150 seconds), sharing
the current submission/file-set/cycle budget and serializing recovery requests.
Persistent failure exhausts that budget; it does not create a scan or recurring
retry loop. Ordinary completed work without outstanding intent adds no stale
reconciliation call. Responses from replaced file sets cannot arm new work.

The queued-only Colored branch now invokes the existing protected stale-requeue
RPC directly, rather than full Proceed. It admits no missing identity and
dispatches only queued analyses, including a newly requeued stale A; processing
and completed siblings remain untouched. A zero-requeue acknowledgement does
not refresh the route. Missing-admission recovery on later non-queued-only
attempts retains the complete authorized Proceed gate. These intent flags convey
retry state only; protected SQL remains the authority for eligibility, removal,
locking, cancellation, expiry, ownership, leases, duplicates and quotation inputs.
No migration, analysis algorithm, authorization contract or quotation guard changed.

Evidence: `qa-local-evidence/srpc/closure/registered-colored-reconciliation/`.
`accepted-frozen-regression.txt/json` records the expected failing frozen-source
comparison; `recovery-final.txt` records 22/22 directly affected action/hook tests;
`uploader-preservation.txt` records 3/3 existing Registered B&W/Colored/Book Binding
automatic-analysis tests selected by name. Targeted TypeScript semantic checks
and zero-warning ESLint cover the three revised runtime files. No broad SQL,
Node, analyzer, build, benchmark or browser suite was repeated. Earlier whole-app
build/type/lint results remain evidence for their recorded frozen hashes, not a
new whole-app build assertion for these three revised files. All unchanged
database security, performance, worker and stale-quotation evidence is retained.

The candidate still contains exactly 51 paths. Only three runtime files, their
two existing focused test files and this handoff differ from the accepted ZIP.
The refreshed `verification-manifest.json` identifies all current hashes and this
six-path revision. The original accepted archive and its SHA-256
`895349620b32eafdea39505876f9c9815b0276e6f4d83d48f7da837fcc4b0d83`
are preserved unchanged; that archive represents the preceding candidate.

**Source acceptance recommendation:** accept this targeted revision with the
existing corrections. No confirmed source defect remains from this finding.
The conditional technical integration recommendation, atomic migration order,
external broker/load risks and baseline-failure dispositions below remain in
effect. Human QA and Browser QA remain explicitly deferred until production is
deployed and live. Architecture/Human authorization is still required for Git
closure, hosted installation and deployment.

## Provenance and retained environment

Human authorization: the SRPC package, resume instructions and focused G1-G7 Architecture completion instruction. This consolidates the prior checkpoint; it does not restart SR-01 through SR-08.
Worktree: D:\CAPSTONE\swiftpress-system-wide-reliability. Branch:
architecture/system-wide-reliability. Initial HEAD and both live correction and
production remote heads matched 8754d8ab181937ca14539afc7056ea3baabfd421.
Final HEAD is unchanged and the index is empty. No staging, commit, push, merge,
hosted mutation, payment experiment or production queue consumption occurred.

Docker restart/storage relocation was revalidated. The retained original unified
QA postgres database had 313 migrations; swiftpress_cr08_qa had later overlays
and was rejected as a canonical source after protected function hash comparison.
Original QA databases, historical fixtures and volumes remain preserved.

Owned target: swiftpress-srpc-canonical-8754d8a, container
a815604c93f22cfe0c2191c651d0fa255abed68db96602fa670ed140a2ca5989,
volume swiftpress_srpc_canonical_8754d8a. PostgreSQL 17.6, network none, no published
ports, active cron disabled. Its first restore inherited installer default ACLs
and was invalid. Only that owned invalid copy was repaired; the original source
was not modified. This correction is recorded rather than describing the first
restore as valid verification.

The qualified restore matched 655 function bodies/owners/ACLs/security/config,
410 policies, 1,535 columns, 110 relations, 10 schemas, 59 roles and 54 memberships.
Five immutable tail migrations advanced the copy from 313 to canonical 318,
latest 20261201194500. Replay used psql and explicit local ledger entries; it is
not represented as Supabase CLI installation. Three SRPC migrations end at 321.

On the latest resume, no interrupted Node/Python/Docker CLI process or test SQL
session remained. The target subsequently stopped with exit 255, no OOM flag and
no explanatory database error. The same container was restarted; migrations,
STABLE helper metadata and 31 retained dispatch fixtures were revalidated.
No database or volume was recreated during that resume. Historical unrelated
Auth/Realtime containers were not used as acceptance evidence.

At the final focused resume, Docker was reachable but the retained canonical
and closure databases and closure HTTP services had exited 255 at
2026-11-26T08:52:27Z. Both database identities above/below were unchanged; OOM was
false and Docker supplied no state error. The same containers were restarted.
Read-only closure/resume-catalog.json confirms both still have 321 migrations,
ten private STABLE invoker helpers, 43 public base tables and cron launch off
(neither qualified copy has a cron.job catalog). Existing successful checks
were retained. Only the interrupted browser boundary was resumed. The original
readiness failure and subsequent stopped-service/Auth failure are retained as
incomplete attempts, not successful browser evidence.

The incomplete npm installation was recovered from installed main-checkout
dependencies after identical package-lock SHA-256 verification:
6B87DA7031E26660CBEB966B947ED1D922EA8B498C09D4FB0ADE0ABAE8185851.
Package files remain unchanged. Installed Next.js 16.2.10 guides were read before
edits. Supabase, Postgres and React review skills were applied.

## SR-01: contracts, operation map and defect register

Current source/catalog have 43 public application tables and five service codes,
with Lamination/finishing semantics preserved. The instruction's broader
six-service wording was not used to invent a code or change a service contract.
No application table, index, business workflow or dependency was introduced.

| Defect | Evidence and minimal correction | Preservation evidence |
| --- | --- | --- |
| R1 high: missing analysis admission stranded behind stale Colored check | Confirmed source/incident. Admit currently authorized missing file identities before stale reconciliation. | Stale failure still blocks readiness/dispatch; malformed responses fail closed; no stale pricing input accepted. |
| R2 high: queued-only recovery and browser markers omit interrupted admission | Registered/Guest/Manual reauthorize current drafts and recover validated missing rows using existing protected admission. | Lost replies, changed file sets, failed/locked/removed/foreign states; finite recovery; exact two-file continuation. |
| R3 medium: duplicate authentication/result reads | Reuse one authorized client within the action; omit only a redundant zero-requeue middle read. | Pinned action comparison: 10 to 5 RPCs for completed work, 10 to 6 with a new sibling; same persisted successful results. |
| R4 medium: inconsistent failure handling | Explicit SQLSTATE/transport categories; two-attempt safe-read allowlists and operation-specific mutation reconciliation. | No blanket mutation retry; worker/lease/attempt guards remain. |
| R5 medium: temporary failures reported as expired credentials | Registered authentication and Guest readiness distinguish dependency outage from actual invalid/expired authority. | Invalid/missing/wrong-role/recovery sessions remain denied; outage returns safe unavailable state. |
| R6 high: repeated RLS planning/parent scans | Nested plans showed broad repeated parent evaluation in an indexed status read. Ten exact predicates receive private STABLE invoker boundaries. | Same predicates, nested RLS, policy roles/commands/permissiveness and calling snapshot; independent expression comparisons. |
| R7 medium: Super Admin dependency failures became login/access redirects | Pinned-baseline executable reproduction; distinguish temporary claims/role failures from permanent denials, matching existing Branch Admin behavior. | New focused auth tests preserve invalid-session, wrong-role and successful-client contracts; no access is granted during an outage. |
| R8 measured reporting authorization cost | One existing inventory reporting SELECT policy evaluates a zero-argument STABLE role check per inventory row. Wrap only that check in an uncorrelated SELECT. | Same caller-context condition, helper, nested RLS and policy metadata. Matched report median 2691.481 -> 365.336ms; full report equality, 58 security assertions and concurrent revocation pass. No session/global cache or calculation rewrite. |
| R9 high: completed statuses hide an outstanding Registered Colored reconciliation | Frozen-source regression confirms the exact A-obsolete/B-independently-completed edge. Preserve explicit reconciliation intent through completed observation and remount, within the existing finite retry budget. | Revised real component/action/hook scenario passes; queued-only calls cannot admit missing siblings or dispatch processing work. Existing protected stale-quotation/worker/authority contracts are unchanged. |

| Workflow / source | Transaction and recovery boundary |
| --- | --- |
| Upload/validation/removal: lib/order, lib/guest and canonical lifecycle migrations | Managed file UUID/path, canonical digest and removal fence. Re-read current authority; no uncertain Storage write/delete replay. |
| Analysis: customer actions, Manual operations, analyzer gateway/orchestrator, dispatch schema | File/analysis/event identities; parent serialization, single active analysis, worker/lease/attempt fencing. |
| Configuration/quotation: protected service RPCs | Current mutable draft and canonical results determine readiness; strict parsing, no global sensitive cache or pricing change. |
| Payments: lib/payments, payment-return/provider routes | Existing payment/checkout/request identities and authoritative reconciliation; no added money-changing replay. |
| Orders/queue/release | Database eligibility and locks retain fairness, effective rank, payment, stock and lifecycle authority. |
| Inventory/transfers: lib/inventory/transfer-actions.ts | Existing operation UUID must match current request; exact conversions and PT409 handling retained. |
| Reporting/dashboards: selective sections and bounded-report correction | Existing role/branch filters, bounded scans and financial reconciliation retained. |
| Realtime: existing refresh controller, unified refresh and Guest tracking | Existing connection ownership, deduplication, bounded lease lifecycle and freshness retained. |
| Cleanup: lib/files/file-retention-cleanup.ts and retention migrations | Existing claim IDs, finality, deadlines and deletion eligibility; no physical cleanup test. |

Reads can repeat only within their explicit budget. Idempotent writes require
current authority and durable identity. Protected transitions and external
effects reconcile uncertain outcomes. Application-generated SQLSTATE 40001
remains forbidden; PT409 remains business conflict. No new global scan,
scheduler, competing refresh framework or increased worker concurrency.

## SR-02: infrastructure findings and limitations

Hosted read-only inspection found ACTIVE_HEALTHY Supabase in ap-southeast-1,
318 migrations, authenticated statement timeout 8s, anon 3s, authenticator
statement/lock timeout 8s, max connections 60. One activity snapshot had nine
idle/two active sessions and one background entry. Cumulative analysis statistics:
326 calls, 152,786.58 ms total, 7,892.82 ms maximum. Branch reports: three calls,
14,125.86 ms total, 4,907.90 ms maximum. These are not incident p95 or evidence of
CPU/pool/lock saturation.

Vercel dpl_Fd9ts5LtMe3GCxj4ghAzJ7MvqSZG was READY on the pinned commit in iad1.
Recent runtime-log inspection returned no entries, which does not prove incident
health. Azure apps are in East Asia. The General worker reported min 1/max 5,
1 CPU/2 GiB. The inspected 24-hour window had maxima 414,139,882 CPU nanocores,
388,313,088 working-set bytes, two replicas, zero restarts. General Service Bus
had zero active/scheduled messages and one dead letter. No message was consumed,
peeked, retried or settled.

Historical CPU/memory/disk/pool/lock telemetry and production network latency
remain unestablished. Region differences are observations, not a proven cause.
No hosted setting changed. New analyzer diagnostics log only operation, category,
attempt, duration and validated analysis/event UUID correlation; no raw
parameters, document content, credentials or payment data.

## SR-03 through SR-06: implementation and migration boundary

Registered/Guest admission uses existing service-only queue RPCs sequentially
for files sharing a parent. No new intent table or browser authority. An
uncertain response is reconciled on a fresh authorized read, not immediately
replayed. Guest rereads persisted overview even if the analyzer response is lost.
Manual reuses its existing protected request.

Recovery retains delays 30s/120s/150s/150s, keyed by submission/file set/request
cycle. Validated idle documents can recover. New files reset only the appropriate
completion/recovery gate; unsupported/non-AFA services make no recovery call.

TypeScript retries only five named safe reads, at most twice with 100-250 ms
jitter. Python retries only two named persisted analysis-state reads. Gateway
mutations have one attempt. Completion repeats its cached result once only
after actual 57014/40001/40P01/55P03 rollback and current ownership checks;
uncertain transport and PT409 use persisted reconciliation. Algorithms,
classification, pricing, financial state, inventory formulas and UI structure
remain unchanged.

Three CLI-generated, additive migrations, ordered after canonical history:

1. 20261201200000_bound_analysis_status_policy_planning.sql: four exact
   function-owner predicates; drift/authority metadata guards.
2. 20261201201000_bound_analysis_dispatch_policy_planning.sql: six exact
   analysis-owner predicates; same guards.
3. 20261201202000_preserve_srpc_policy_statement_snapshots.sql: exact-definition
   guards then STABLE semantics for only the ten new invoker helpers.

The first experiment reused an older VOLATILE technique. Its later
snapshot-preserving successor exposed that issue before acceptance. The third
additive file corrects only new helpers; neither applied migration was edited.
Affected SQL and performance gates were repeated after correction. Earlier
VOLATILE timings remain explicitly provisional.

Any future approved release must use the reviewed atomic bundle, avoiding an
intermediate VOLATILE installation. scripts/srpc-policy-bundle.py combines
immutable SQL bodies in one transaction, explicitly ends temporary guard-table
lifetimes and prepares ledger entries. Its SQL replay passed inside a
rollback-only canonical catalog fixture; the candidate catalog/journal restored
exactly. Ledger inserts are prepared, not hosted-tested. Existing RPC definitions,
owners, grants, signatures, constraints, triggers and business locks are unchanged.
New helpers retain private execution, fixed search paths and SECURITY INVOKER.

## Performance evidence

Same retained synthetic metadata, actual authenticator/role contexts, three
SQL calls/client, sequential controlled levels. SQL timing excludes Docker
connection overhead. It is not browser/Azure/Storage/broker capacity evidence.

| Clients | Status p95 original -> final (ms) | Preparation p95 original -> final (ms) |
| ---: | ---: | ---: |
| 1 | 678.951 -> 27.634 | 708.500 -> 190.269 |
| 5 | 624.242 -> 61.671 | 1249.325 -> 221.659 |
| 10 | 1719.518 -> 99.502 | 2301.760 -> 1328.517 |
| 15 | 3390.107 -> 186.780 | 2950.626 -> 1446.485 |

At 15 clients: approximately 94.5%/51.0% reductions. Final maxima:
210.255/1607.657 ms. These paths meet the local 500 ms read/2 s write targets;
samples are small and host scheduling varies. No production percentile promise.
Measured dispatch transactions rolled back their events; candidate policies and
order/payment/inventory counts were preserved. Successful benchmarks were not
repeated on the latest resume.

A separate real-SQL exercise processed 31 synthetic analyses across 1/5/10/15
client groups, with at most five worker claims together. Duplicate delivery had
one owner. A held parent lock produced real 57014: zero analysis rows after
abort, one after authorized recovery, unchanged business counts. This proves
metadata/locking behavior, not document computation or message throughput.

Pinned action harness: completed RPCs 10 -> 5 (50%); new sibling 10 -> 6 (40%);
claims checks 5 -> 1, result reads 3 -> 2, equivalent successful persisted result.
This measures request counts, not network latency. Reporting p95 under 3s and
zero unexpected timeouts in a realistic normal-load run are still unproven.

## SR-07: verification ledger and exact failures

- Earlier TypeScript/lint/build records cover their recorded frozen hashes;
  the final Registered Colored revision changes three of the 15 runtime files.
  Its targeted semantic/lint checks and 25 focused tests pass. The authorized
  release preflight's integrated production build also passes compilation,
  whole-project TypeScript and static generation against the final runtime
  candidate with synthetic loopback-only configuration: build ID
  `fjXEeVKyYw2oU2yL82MaG`, log `release/production-build.txt`, source hashes in
  `release/production-build.json`. The initial build attempt encountered ignored
  frozen-source evidence copies in the TypeScript input glob; those three copies
  were preserved with non-source suffixes before retrying the failed build gate.
  No candidate source or TypeScript configuration was changed to resolve that
  evidence-directory issue. Earlier checks and their raw artifacts are retained.
- Final focused auth tests: 4/4 pass. The additional auth/report selection passed
  26/27 before removing its one-time Git-baseline diagnostic from the permanent
  test. Its sole failure is the previously recorded post-deployment login-copy
  assertion, unchanged in the exact 94-case baseline comparison. The diagnostic
  source and output remain in closure; permanent tests require no Git ancestry.
- Latest UI/recovery selection: 75 pass/zero fail. Registered/Guest actions,
  Manual workflow, read budgets, admission and auth selections passed.
- Broad Node: 1,674 tests, 1,580 pass, 94 fail. All failed cases reproduced on
  pinned source: 88 in the common subset, six additional bracket-path cases
  executed directly. Exact test name, source location and cause are recorded,
  not just aggregate totals. Data-URL harness/import errors and old source
  expectations are prevalent; no unrelated test cleanup.
- Analyzer: 568 pass, two fail, ten skipped. Both fail on pinned source:
  test_gateway_rpc_allowlist_is_exact and
  test_customer_frontend_never_renders_internal_uncertain_state in
  tests/test_static_boundaries.py. Their static text heuristics already fail;
  assertions were not weakened. Three initially dependency-blocked cross-service
  cases passed using cached pinned validator packages in a QA-only image.
- Permanent Test 302: 37 pass. Real authenticator/service authority, two-file
  durable admission, one active worker, exact continuation, completion fence,
  foreign denial, private STABLE metadata and independent comparisons with ten
  frozen original expressions. Whole transaction rolls back; no document bytes.
- Test 042 keeps all eight semantic checks and follows only the exact private
  predicate boundary when present. Its unrelated inactive-branch fixture failure
  persists; the new boundary-shape assertion passes.
- Completed broad SQL evidence is overridden only by affected post-STABLE,
  corrected Test 042, explicit disposable-opt-in and required-installer reruns.
  Final merged result: 222 files, 54 passing/168 failing; 6,049 assertions,
  5,809 passing/240 failing; 119 files terminate with SQL errors. Comparison
  against the qualified canonical baseline has no new failed file, failed
  assertion or changed SQL error cause. Exact identities, locations, TAP
  diagnostics and errors are in verification-manifest.json.
  Catalog preservation is checked after each completed phase.

The initial ACL-contaminated restore suite is invalid and excluded. Twenty
tests previously stopped at disposable opt-in guards; only those were rerun
with a session-local flag after verifying the disconnected target. Six then
passed; the remaining failures were compared with a canonical rollback fixture.
Four installer-sensitive tests were also investigated rather than treating
permission failures as proof of the modified reliability contract.

Those completed installer runs establish Test 268 at 22/22 and Test 269 at 3/3
on the candidate. Test 269's baseline missed its fixture's natural 20-second
pre-expiry window; the candidate retains both pre-expiry success and post-expiry
denial. The two remaining worker gates have identical baseline/candidate blockers:

| Gate / location | Exact cause and disposition |
| --- | --- |
| Test 270, first completion call, line 33 | Hard-coded coverage tier 029fe89a-4c9c-4ddb-80aa-639a4b0717c4 is absent. Current active bw_quarter has UUID 77bb3a5b-35fa-4327-a288-da3c1613f943. The unchanged completion guard rejects the fixture before assertions: every page result requires an active coverage tier for the service. No tier or test expectation was changed. |
| Test 271, line 45 | Adding its fault CHECK validates two pre-existing page-2 rows before entering the worker's scoped planner mode, raising Fault not reached in scoped mode. Its empty-page fixture assumption does not hold in this preserved QA copy. No row was deleted or constraint weakened. |
| Test 273, original fixture | Second active Super Admin violates one_active_super_admin_idx. Qualified variant reuses the sole existing QA Super Admin, with conflict-safe fixture inserts; all original 82 assertions pass on baseline and candidate. No existing profile is modified. |
| Test 301, original fixture | Missing temporary installer owner membership. Qualified variant supplies NOINHERIT/ADMIN FALSE/SET TRUE authority only inside the rollback transaction, then revokes it; all 15 original assertions pass on baseline and candidate. |
| Test 043, original fixture | New branch-onboarding rules leave its intended active branch inactive; postgres SESSION_USER also invokes a historical operator-review context. Qualified non-operator variant completes current onboarding, retains the intended inactive second branch and all 43 original assertions. Both baseline and candidate pass 43/43, including foreign-recovery denial. The first overlay accidentally activated the second branch and is explicitly invalidated, not counted as success. |

The focused variants close the prioritized executable SQL fixture gaps. They
do not establish genuine browser/broker integration or repair the historical
CI fixtures. Architecture retains disposition of the original failed tests.
Recreating the database,
erasing retained rows or weakening catalog/security checks was not used to make
the suite green.

Separately labeled worker fixture variants close the executable worker-contract
gap without changing either original test or retained data. The harness resolves
the two coverage UUIDs by canonical active service/tier code and marks only the
temporary injected CHECKs NOT VALID, so they still reject new page writes while
ignoring unrelated old rows at ADD time. Test 270's variant passes all 24
assertions and Test 271's variant all three, on both canonical and candidate
policies. This covers real B&W/Colored/Book result persistence, invalid payloads,
worker fencing, planner-mode restoration, partial-page rollback and genuine
57014 propagation. All expected outcomes/assertions remain unchanged.

Original-test failures remain in the 222-file totals. The qualified 27 assertions
are additional evidence, not relabeled permanent-test passes. Original/executed
SQL hashes, tier mappings, exact transformed SQL, intermediate incomplete runs
and unchanged-catalog proof are retained under database-worker-qualified-* and
database-worker-complete-*. Canonical CI fixture remediation remains a separate
Architecture disposition; actual external worker integration is still unverified.

Tests 043/273/301 add 140 unchanged assertions passing on each policy baseline;
the successful 27 worker-variant assertions and Test 302's 37 assertions were
retained without rerunning them. Original-file totals remain 54 passing/168
failing. verification-manifest.json classifies each of the 168 failures as a
qualified gate, related unresolved contract/fixture, covered catalog assertion,
or failure outside modified execution contracts. Baseline equality alone never
clears a related acceptance gate. No all-suite historical cleanup was attempted.

Remaining SQL failures include frozen historical schema expectations, obsolete
fixtures, current onboarding/owner-membership prerequisites, Super Admin
uniqueness, branch hours and empty-isolated-fixture requirements. A copied
Realtime partition warning does not prove broadcast delivery. No protected
assertion, algorithm or business guard was weakened to obtain green results.

Mocks prove deterministic fault/contract cases; real SQL proves persisted
identity, locks and policy behavior. Neither proves real external integration.
Actual browser refresh/disconnect/multi-tab behavior and Storage -> validator ->
analyzer -> broker -> quotation end-to-end acceptance remain unverified.

## Final focused closure under the revised owner policy

The revised final closure directive supersedes pre-production browser acceptance.
No further local browser attempt, Next.js readiness investigation or Preview QA
was run. Earlier browser successes, failures and invalidated retained-document
results remain historical evidence; none is promoted to a workflow pass. The
local readiness issue is outside this release gate. All pending browser/Human
journeys appear in the post-production checklist below.

| Gate | Final disposition | Evidence / remaining limit |
| --- | --- | --- |
| G1 exact scope | Reviewed locally | Original 48-path candidate retained; three necessary additions are the reporting migration, permanent Test 303 and guarded SQL reporting harness. Exact 51-path hashes/purposes are in the manifest. No unrelated UI, algorithm, pricing, financial/inventory formula, historical migration or security relaxation. |
| G2 security/snapshots/install | Local technical proof completed | Ten frozen predicate comparisons and original private ACLs retained. Atomic three-migration install/rollback proof preserved. New one-policy migration commits separately after that bundle; all other catalog categories unchanged. Exact 322-version ledger and local CLI dry run pass. |
| G3 recovery/concurrency | Focused backend acceptance completed | Retained stale-check timeout, lost-response identity reuse, sibling claim/parking, worker ownership/completion and obsolete V4 quotation rejection. New two-backend report/worker overlap passes 21 unchanged worker assertions. Browser races are owner-deferred; actual broker interruption remains a disclosed external gap. |
| G4 baseline fixtures | Prioritized affected gaps closed; historical failures retained | Qualified 043:43, 273:82 and 301:15 pass on both policy baselines. Worker 27 and Test 302:37 retained. New report results match across three scopes and Test 303 passes 58 assertions. Original 168 failed-file totals remain historical; per-file dispositions identify affected versus unrelated assertions. |
| G5 integration | Backend partial proof; Browser QA deferred | Genuine Auth, two sequential PDF Storage uploads, validator/canonical persistence and idempotent admission pass without Next or a browser. Broker publication/renewal/settlement/crash recovery and resulting end-to-end analyzed quotation are unverified. No mocks substitute for those contracts. |
| G6 performance | Confirmed reporting cost corrected; focused SQL mix passes | Matched all-branch report median falls 86.4%; original diagnostic role calls fall 2282 -> 7. Six concurrent report reads and 21 worker checks pass. Original SQL/request benchmarks retained. Production-scale p95, cloud saturation and broker-backed mixed throughput remain operational acceptance risks, not claimed results. |
| G7 release compatibility | Technical dependencies documented; risk disposition required | Active analyzer API/General WP and validator digests map to verified source. Current engine/lease/heartbeat/attempt settings are preserved. Application/analyzer first; atomic three SQL files second; standalone reporting migration third. Recoverable backup, exact hosted preflight and guarded forward recovery are mandatory before any separately authorized installation. |

The retained benchmark database stays at 321 migrations and remains disconnected.
The same task-owned closure container be399ef347a6378182aba8987961da0bf51e08866856e0447402267ad1d9492a
now has 322 migrations. No database/volume was recreated or deleted for this
revision. Its original qualified 313 restore and five immutable tails still
provide the protected 318 installation source. Only the measured fourth
migration was committed locally; the first three migration bytes are unchanged.

The original atomic bundle is deterministic UTF-8/LF, SHA-256
`d5d6237c8492fd6e8d4290100ef0725aa6e5687cf8565fa8aa26c6aca140fb1b`.
Its previous CRLF artifact is retained separately. The deliberate failure rolled
back catalog and ledger; the completed observer assertions saw only 318/no
helpers or 321/ten STABLE helpers. Raw observer sample rows were lost at a later
CLI connection assertion, as recorded in committed-install.json; no install was
repeated merely to recover samples. Ordinary sequential installation of those
three files remains prohibited because it exposes provisional VOLATILE helpers.
The bundle's count/latest guard is insufficient alone: compare the exact 318
version set and affected source/ACL/security metadata before installation, with
no concurrent migration installer.

The additional `20261201203000_bound_super_admin_inventory_report_authorization.sql`
was created with the installed CLI, then ordered after the existing future-dated
December migrations. It requires 321/the three STABLE corrections and exact
original predicate/helper/report hashes. It alters only
`branch_inventory_sa5_reporting_view_select` from
`CURRENT_USER = reporting_owner AND is_super_admin()` to the identical context
condition and `(SELECT is_super_admin())`. Policy command, roles, permissiveness,
WITH CHECK, all function metadata, grants, owners, memberships, views and report
bodies are preserved. Committed local catalog comparison and Test 303 rollback
both confirm that contract. All 322 local/repository/database version identities
match and `db push --dry-run --skip-vault` reports no pending migrations.
The standalone migration SHA-256 is
`cf406261e8908100320c02778bd6e7e2cfce8754570aa554ffada10d964f048f`.

## Reporting correction and backend verification

The inventory view itself is unchanged. Its underlying reporting-owner policy
was the repeated authorization path. The existing SQL helper remains STABLE and
SECURITY INVOKER, calling the unchanged active-profile reader. An uncorrelated
subquery makes it a query-local InitPlan; it stores no authorization in a session,
GUC, table or application cache. Revocation is checked again on the next statement.
This follows [PostgreSQL STABLE snapshot semantics](https://www.postgresql.org/docs/17/xfunc-volatility.html)
and the [documented uncorrelated SELECT RLS pattern](https://supabase.com/docs/guides/database/postgres/row-level-security#rls-performance-recommendations).

Matched isolated report data: 18 branches including inactive/zero-activity
branches, six orders spanning all five services and both order types, eight
successful/pending/failed/expired payments with Cash/GCash Counter/GCash Online,
557 inventory balances and four movement rows. Test 185's synthetic setup was
qualified to reuse the sole existing Super Admin without changing its row.
All CHECK/unique/FK constraints stayed active; the historical setup's USER trigger
states were restored exactly before measurement. Mandatory rollback preserved
all retained rows and catalog. This is report-result acceptance, not proof of
those synthetic rows passing current write-workflow transitions.

Independent final comparison against the untouched 321 benchmark clone checks
668 functions and 412 policies plus relation/column/schema ACLs, owners, RLS,
roles and memberships. Only this policy expression and the additional migration
version differ. Original baseline failures affecting nearby contracts were
reviewed without rerunning them: inactive-branch fixture (042), old operating
hours (045/172/205), expired drafts (047/061/246), sole-active-Super-Admin fixture
collisions (048 and retention tests), and obsolete installer SET authority (186).
Current worker/admission/removal proof is retained in 270/271/273/301/302 and
the new genuine file path; this does not relabel those entire historical tests.
Reporting Tests 185/222 retain frozen table/column/body expectations and an
empty-fixture branch-count assumption. Exact current-body guards, complete
result equality and Test 303 cover the newly modified reporting contract;
unrelated historical payment/retention assertions remain separate CI debt for
Architecture, not a reason to rewrite business rules.

| Scope | Baseline median ms | Corrected median ms |
| --- | ---: | ---: |
| All branches | 2691.481 | 365.336 |
| Active synthetic branch | 373.301 | 246.619 |
| Inactive synthetic branch | 225.682 | 286.136 |

Each median uses three measured calls after a warm call, unchanged five-second
per-statement probe budget and the same data/role/session. The all-branch median
improves 86.4% (7.37x). The small inactive-branch sample is slower by 60ms;
small scoped samples do not establish a reliable regression or improvement.
All report fields match, excluding only generated_at, across all 24 captures,
including financial reconciliation/classifications, amounts, service outputs,
queue, branch and inventory data. These are bounded synthetic measurements,
not a production p95 or arbitrary capacity target.

On the original retained 15-branch, zero-order/payment diagnostic dataset,
current_user_role calls fall from 2282 to 7; is_super_admin from 2281 to 6.
The new single profile records 41.302ms role self-time and 1157.350ms total report
latency versus the retained original 1489.699ms/2221.030ms diagnostic. Those
independent profiles are not the paired warm-median benchmark above. Across
12 multi-scope calls the cumulative profile delta is 5028 role calls, versus
14168 in the baseline phase; raw candidate counters include both phases and
must be subtracted, not treated as standalone counts.

Permanent Test 303 passes 58 assertions: nine modern/legacy/malformed identity
cases across reporting owner, view owner, authenticated, anon and service_role;
independent original versus corrected nested RLS row/error results; Branch Admin
scope; unchanged helper/calculation bodies, RPC/view ACLs and RLS. Concurrent
revocation is observed while a genuine report statement sleeps: that statement
retains its original snapshot, the next authenticated report is denied. The
owned closure QA actor is restored exactly, including its timestamp; only its
timestamp-maintenance trigger is paused transactionally during restoration.
No authorization trigger is disabled and the source/benchmark databases are
untouched. Three additional assertions reuse one prepared report query in the same
physical session: active access succeeds, transaction-local revocation denies
the next statement, and rollback restores access without rebuilding the query.

A focused two-backend mix observes both sessions active together. Six inventory
report reads take 1974.965/269.505/557.828/481.353/322.337/351.128ms while 21
unchanged admission/identity/worker/duplicate/completion/continuation assertions
from Test 302 pass on disposable rollback fixtures. Small QA scheduling gaps
make overlap observable; these are not worker-throughput measurements. The
report uses the populated retained inventory dataset with zero orders/payments;
nonempty financial equivalence was proved separately above. No higher-concurrency
cloud load, extra worker, timeout increase or speculative index was introduced.

The backend-only HTTP path reuses the existing synthetic customer/draft and
loopback Auth/Storage/validator services. Two genuine PDFs upload sequentially,
register through the protected staged-file RPC, validate as one page each and
persist source/canonical SHA-256 metadata. Both missing analysis identities are
admitted; repeated admission returns each same identity. The first completed
upload was retained when an unfinished internal-metadata assertion was corrected;
no new draft/database or overwrite was used. The upload projection intentionally
omits page evidence, so the assertion reads persisted local validator metadata.
No browser, Next runtime, real charge, mock action or production endpoint is used.
No file analysis execution or resulting authoritative quotation is claimed from
this probe; those stop at the unavailable isolated broker boundary.

Admission remains intent, not completed readiness. It creates no dispatch event.
Existing continuation and worker fences, canonical identity, validation, expiry,
configuration and stale-quote checks remain authoritative. An independent valid
sibling can process while stale reconciliation fails, without making obsolete
analysis authoritative. Installed JS/Python PostgREST RPC POST calls exclude
hidden SDK retries; the explicit safe-read budget remains two total attempts,
admission one attempt, and cached completion repeats only after proven abort
plus another protected worker checkpoint. Browser retry cycles remain finite;
their real interaction journeys are deferred to owner-required production QA.

## External risk and release artifact compatibility

No isolated Service Bus namespace/emulator, queues or producer/consumer
credentials are available. The exact unverified contracts are real send/accept
and ambiguous publish acknowledgement, duplicate delivery across process restarts,
lock renewal versus DB lease expiration, crash-after-completion before settlement,
continuation delivery and dead-letter handling. Database ownership/idempotency
and deterministic transport-failure tests do not prove those broker contracts.
If Architecture requires pre-release external-service proof, provision a dedicated
non-production broker with General queue and producer/consumer identities and
workers pointed only at this QA API/storage, preserving engine/lease/attempt
settings. Do not consume production messages or substitute mocks. This known
provisioning gap was not repeatedly investigated.

The retained read-only queue observation is 0 active/1 dead-letter/0 scheduled/
0 transfer. No peek, receive, retry, settle or consume occurred; the dead-letter
cause is unknown. Existing copied Realtime partition warnings are retained and
do not establish actual broadcast delivery.

Read-only active revision/registry inspection establishes:

| Artifact | Active identity and source mapping |
| --- | --- |
| Application | Vercel READY production dpl_Fd9ts5LtMe3GCxj4ghAzJ7MvqSZG, swiftpress-staging, iad1, protected 8754d8a baseline. No candidate deployment. |
| Analyzer API | ca-swiftpress-afa-api-stg--latest, active, traffic weight 100, zero replicas at observation; digest aeb221ea09083302db68e4d66ccdaf5518b7b43ab82e1f5195811e334da5db5e. |
| General WP | ca-swiftpress-afa-gen-wp-stg--0000003, active/Healthy, one replica at observation; same aeb221ea digest. Traffic weight zero is not a broker-consumer disable flag. |
| Analyzer source | Registry tag completion-retry-de72cf3-20261125055526 resolves de72cf3fb04d88a0584d228cd026c0c7bbeca92d. All 21 app Python files plus requirements match that commit after CRLF/LF normalization; that source equals protected 8754d8a. Only 209848 bytes of source layers were read, layer digests verified; no image executed. |
| Validator | ca-swiftpress-validator-stg--latest, active/weight 100, zero replicas at observation; digest 5f51c592368152de7707a757b863bce5d1b72dec787b024d5974eb12cf96bf85. Exact cached registry digest, nine app Python files plus requirements match 067111d011fea4964acd32cf599b02b79090b5f8 after LF normalization, unchanged at 8754d8a. Only stdlib hashing ran in a temporary network-none container; validator never started. |
| Retained old templates | Interactive/General old apps have no active revisions; no Container App jobs were listed. Their b085b56c template tag maps to older a9e4fc278f39 source. Do not activate these older templates as an SRPC rollback or add consumers. |

The whitelisted non-secret active API/WP settings both retain engine
`swiftpress-afa-v1`, lease 120 seconds, heartbeat 30 seconds and three attempts.
No hosted environment, identity, scaler, message or configuration was changed.
The SRPC analyzer changes only bounded read failure recovery and checkpointed
cached completion recovery. Queue message version/fields, result schemas,
processors, pricing versions, continuation, ownership and eligibility RPCs are
unchanged. Thus candidate app plus original analyzer/318 database is supported
at source/wire-contract level; no new client-visible DB RPC is needed. Candidate
analyzer plus original app/318 DB also preserves existing contracts. Old/new
workers can overlap only under the same protected engine/lane/lease contracts;
the database remains single-owner authority. This is not a claim that real
mixed-artifact broker delivery was exercised.

## Requirement completion assessment and recommendation

| Package | Final technical disposition | Remaining acceptance |
| --- | --- | --- |
| SR-01 | Scope, contract map, defect register and exact 51-path manifest complete. | Architecture acceptance and historical CI disposition. |
| SR-02 | Available readonly resource/artifact evidence and correlation diagnostics retained. | Historical resource/pool data and production incident attribution remain unavailable. |
| SR-03 | Focused auth/admission/recovery/worker/stale quote/security acceptance retained and extended. | Genuine broker failure behavior is a disclosed release risk; Browser/Human QA deferred. |
| SR-04 | Status/dispatch targets retained; measured reporting path corrected with full-result equality and focused backend mix. | Production p95/cloud saturation and broker-backed mixed throughput not claimed. |
| SR-05 | Existing 40-50% request-count reduction, bounded reads and recovery preserved. | Whole-browser request observation and multi-tab/disconnect journeys deferred. |
| SR-06 | Single-owner/duplicate/continuation/lease recovery contracts retained, SQL mix passes. | Actual publish/settlement/crash/cleanup integration needs broker risk disposition. |
| SR-07 | Existing build/types/lint/analyzer/broad evidence retained; focused reporting/HTTP/security/mixed checks pass. | Original historical failures remain recorded; no entire-suite green claim. |
| SR-08 | Exact artifacts/source mapping, 318 -> atomic 321 -> standalone 322 order, ledger/security proof and recovery procedure prepared. | Architecture/Human authorization and recoverable production backup/preflight before installation. |

Recommendation: approve controlled production integration only after Architecture
explicitly accepts or resolves the real-broker/production-load verification risk
and retained historical fixture dispositions. No confirmed outstanding source,
authorization, stale-quotation or calculation defect was found in modified
contracts. Deferred Browser/Human QA and local Next readiness are not independent
release blockers under the owner's revised policy. This is a conditional technical
recommendation, not an AI approval of source, Git or deployment. No such action
is authorized or performed in this package.

Final verification reuses the valid TypeScript, lint, production builds, analyzer,
concurrency and request/SQL benchmark evidence. All four migration hashes remain
unchanged. Three runtime hashes changed in the accepted Registered Colored
revision; their focused checks and the release integrated production build above
cover the final runtime source. Test 303 and the affected SQL/HTTP evidence are
retained without rerunning successful database checks. At the pre-closure
verification checkpoint, git diff --check passes, HEAD/branch remain pinned and
the index is empty. The retained local state contains exactly two valid
backend PDF files and two queued analysis rows, ten private STABLE helpers,
43 application tables, cron off and no pending test sessions. Their real broker
analysis is deliberately not advanced without isolated provisioning.

## Exact implementation manifest

The following 51 changed/new repository paths and SHA-256 hashes/purpose review are in
qa-local-evidence/srpc/verification-manifest.json. Raw evidence remains ignored
local material; no secret-bearing environment file was created.

```text
app/guest/order/draft/[submissionId]/analysis-actions.test.mjs
app/guest/order/draft/[submissionId]/analysis-actions.ts
app/guest/order/draft/[submissionId]/guest-file-upload.tsx
app/order/draft/[submissionId]/analysis-actions.test.mjs
app/order/draft/[submissionId]/analysis-actions.ts
app/order/draft/[submissionId]/registered-customer-file-upload.tsx
app/staff/orders/create-manual/operational-actions.ts
components/order/unified-order.test.mjs
components/staff/manual-analysis-retry.test.mjs
components/staff/manual-operational-workspace.tsx
docs/architecture/system-wide-reliability-review.md
lib/auth/registered-customer-reliability.test.mjs
lib/auth/registered-customer.ts
lib/auth/super-admin-reliability.test.mjs
lib/auth/super-admin.ts
lib/backend/read-recovery.test.mjs
lib/backend/read-recovery.ts
lib/backend/rpc-failure.ts
lib/order/analysis-admission.test.mjs
lib/order/analysis-admission.ts
lib/order/use-analysis-dispatch-recovery.test.mjs
lib/order/use-analysis-dispatch-recovery.ts
lib/staff/manual-locked-review.test.mjs
lib/staff/manual-operations.ts
lib/staff/manual-workflow.test.mjs
scripts/srpc-analysis-concurrency.py
scripts/srpc-analyzer-test.Dockerfile
scripts/srpc-closure-runtime.py
scripts/srpc-committed-install.py
scripts/srpc-database-tests.py
scripts/srpc-dispatch-comparison.py
scripts/srpc-evidence-summary.py
scripts/srpc-focused-closure.py
scripts/srpc-local-baseline.py
scripts/srpc-policy-bundle.py
scripts/srpc-qualify-restore.py
scripts/srpc-reporting-closure.py
scripts/srpc-request-comparison.mjs
scripts/srpc-restore-local-qa.py
scripts/srpc-runtime-qa.mjs
scripts/srpc-status-comparison.py
services/file-analyzer/app/orchestrator.py
services/file-analyzer/app/supabase_gateway.py
services/file-analyzer/tests/test_srpc_recovery.py
supabase/migrations/20261201200000_bound_analysis_status_policy_planning.sql
supabase/migrations/20261201201000_bound_analysis_dispatch_policy_planning.sql
supabase/migrations/20261201202000_preserve_srpc_policy_statement_snapshots.sql
supabase/migrations/20261201203000_bound_super_admin_inventory_report_authorization.sql
supabase/tests/database/042_registered_customer_upload_context_read.test.sql
supabase/tests/database/302_srpc_analysis_admission_recovery.test.sql
supabase/tests/database/303_srpc_reporting_statement_authorization.test.sql
```

Evidence directory: qa-local-evidence/srpc. Key artifacts:
restore-security-equivalence.json, local-baseline.json, candidate-*-migration.json,
verification-manifest.json, application-baseline-comparison.json,
analyzer-final.txt, recovery-ui-final.txt, build-integrated-final.txt,
status-policy-comparison.json, dispatch-policy-comparison.json,
analysis-concurrency.json, request-comparison.json, atomic-policy-replay.json
and srpc-policy-bundle.sql. The focused closure/ directory adds committed-install,
exact-ledger-version-set, statement-snapshot, recovery-fences, reporting-probes,
reporting-function-profile, historical browser results and refreshed tool-checks artifacts.
reporting-correction/ adds full-result comparisons, committed installation, Test 303,
concurrent revocation, focused mix, final profile and exact 322-version ledger.
backend-validation and azure-*-source-verification artifacts preserve genuine HTTP
file validation/admission and active immutable artifact/source mapping.
Qualified database-staging-final-* and database-dispatch-removal-* preserve the
new baseline/candidate fixture proofs. Full phase logs retain test identities, SQL errors,
plans and catalog hashes. Provisional and invalid runs are labeled separately.

## SR-08: prepared release and recovery procedure

Conditional technical GO remains subject to Architecture/Human acceptance of
external verification risk and historical fixture dispositions. All Human QA and
Browser QA occur only after separately authorized production deployment. No local
or Preview browser prerequisite remains. No Git or hosted write is authorized now.

If separately approved, use this exact order:

1. Capture and verify a recoverable production database backup, recovery point
   and restoration authority. Retain previous app/analyzer/validator immutable
   identities and the whitelisted engine/lease/heartbeat/attempt configuration.
   Compare the exact canonical 318 migration version set and affected catalog,
   function hash, owner, ACL, membership, policy and RLS metadata. Stop on drift;
   count/latest alone is insufficient. Prevent concurrent migration installation.
2. Integrate/deploy the compatible application and SRPC analyzer artifacts first,
   preserving engine swiftpress-afa-v1, General routing, lease 120, heartbeat 30,
   attempts three and existing concurrency/canonical identity rules. Original
   analyzer/validator plus new app and original 318 database retain source/wire
   compatibility. Validator source is unchanged and requires no SRPC redeployment.
   Capture new artifact identities; leave old inactive polling templates inactive.
3. Install the first three immutable migrations through the reviewed atomic
   bundle, including its three ledger entries in the same transaction. Verify
   exactly 321 versions, ten private STABLE invoker helpers, fixed paths and
   unchanged protected metadata. Never apply these three sequentially. Hosted
   installation remains separately authorized; successful local commit/CLI proof
   does not waive platform/installer privilege preflight.
4. Apply standalone 20261201203000 after the atomic bundle and its verification.
   Its transaction guards the exact original inventory predicate and unchanged
   report/helper bodies. Record its ledger entry through the supported installer,
   then verify exactly 322 versions and only the intended one-policy expression
   delta. Confirm all business RPC bodies, grants, owners, table/column/view ACLs,
   roles/memberships, triggers, RLS and calculations remain unchanged. No backfill,
   new application table, index, authorization cache or broad policy change.
5. After production deployment, execute the owner-approved checklist below and
   separately authorized operational observation. Stop on authorization, stale
   quotation, pricing, financial or inventory-ledger drift. Do not silently retry
   uncertain money transitions or receive/settle production broker messages as a
   diagnostic. Real-charge testing requires separate explicit Human authority.

Application/analyzer rollback uses the recorded compatible prior artifacts,
not the older inactive b085b56c polling templates. Preserve durable event IDs and
worker ownership; drain/reconcile through existing authorized controls before
replacement, rather than changing engine/lane rules around pending work.
Database recovery is forward-only: a separately reviewed guarded additive
migration restores the one original reporting predicate and, if necessary, the
ten original policy expressions. Preserve migration history and RLS, all data,
leases and protected identities. No executable forward-recovery migration is
claimed preapproved here; its guards must match the actual failed deployment.
Use backup restoration only under separate Human recovery direction. No procedure
above was executed against hosted resources.

## Explicitly deferred post-production Human and Browser QA

All items below are **deferred, not passed**. Their deferred status does not
independently block release readiness under the revised owner policy. Human QA
uses separately approved controlled fixtures and financial sandbox mechanisms;
this package grants no production mutation or real-payment authority.

- Registered Colored: two sequential uploads, admission interruption before/after
  response, persisted identity reconciliation, real analyzer/broker delivery and
  authoritative current-version quotation; stale predecessor cannot price work.
- Registered and Guest B&W/Book Binding; Manual analysis and QR intake; real
  validation/canonical files and representative non-AFA Photo/Tarpaulin workflows.
- Refresh, disconnect/reconnect and multiple tabs; duplicate delivery; owner/lease
  expiry; cancellation/session expiry/configuration locks; outage distinguished
  from expired or unauthorized sessions; bounded retries and changed file sets.
- Remove/replace a file before admission, while recovery/worker activity is in
  flight and after a stale result; stale quotations remain rejected and only one
  current analysis can become authoritative.
- Customer/Guest/Branch Admin/Super Admin access and branch boundaries; actual
  notifications/Realtime delivery and retention behavior. Copied Realtime warnings
  and deterministic mocks are not a pass for live service behavior.
- Financial sandbox payment initiation/reconciliation, inventory/transfer exactness,
  order transitions, queue fairness/capacity and claim/release eligibility. Preserve
  approved historical/pricing/analysis behavior and reconcile uncertain outcomes.
- Super Admin report scope/export, inactive/zero-activity branches, financial
  receipt classifications and stock states; observe representative live p95,
  lock/connection pressure and interactive/background behavior under separately
  approved load. Observe dead-letter growth read-only; do not infer its cause.

Evidence remains consolidated in this handoff and qa-local-evidence/srpc. No new
standalone closure report was created, no browser was launched under this revised
directive, and no Git closure, deployment or hosted mutation occurred.
