# Backend Performance & Reliability Package 2 — local review handoff

**NOT READY FOR COMBINED INTEGRATION — SOURCE-OF-TRUTH / ARCHITECTURE CONFLICT.**
The authorized Package 2 corrections are local and unstaged. A newly reproduced
Package 1 financial authorization defect prevents a combined readiness claim.
No Git write, hosted Supabase/Azure/Vercel change, deployment, live QA, scheduler
activation or physical Storage deletion occurred. Architecture review is pending;
this report does not approve either package.

## Blocking financial compatibility finding

An active Registered Customer, on a branch created and activated through current
onboarding, cannot create a PayMongo payment for a valid locked Book Binding quote.
The actual protected `get_or_create_registered_customer_paymongo_payment` call
raises `55000: Submission unavailable` inside Package 1's
`guard_absolute_draft_deadline` trigger. Cleanup controls remain OFF: disabling
maintenance does not avoid this always-installed trigger.

`financial-diagnostic.json` records two otherwise identical rollback-only runs:

| Diagnostic | Outcome |
|---|---|
| Original retention payment trigger enabled | 55000: Submission unavailable |
| Only that trigger disabled inside the diagnostic transaction | Payment creation succeeds |

The trigger owner sees **one** authorized parent row with ordinary SELECT and
**zero** rows with SELECT FOR UPDATE. The trigger locks the parent at
`20261201160000_trusted_file_retention.sql:124`, then raises at line 148.
The retention SELECT policy allows the customer's row (line 52), but the added
UPDATE policy is service-only (line 45). PostgreSQL applies UPDATE row policies
to FOR UPDATE selection. This is a row-lock authorization conflict, not a changed
financial amount or an expired draft. Both diagnostic runs roll back; no trigger
was left disabled. The separate unmodified Test 216 also aborts on this path.

This finding conflicts with the instruction to preserve Package 1 exactly while
preserving normal financial behavior. Package 1 files, policies and protected
function bodies were preserved. No permissive policy, service-context fabrication,
omitted parent lock, retention bypass or automatic financial replay was introduced.
The Human subsequently authorized a separate additive correction investigation.
Its [review report](row-lock-investigation/REVIEW.md) identifies a narrowly scoped
policy candidate that passes the role/mutation probe, actual parent-lock race,
Tests 256 (88/88), 257 (49/49 serial comparison), and 216 (38/38). The candidate
remains a proposal; no correction migration is installed in the primary local
database. Implementation/Architecture approval remains pending. Raw timing-sensitive
Test 257 failures and the successful serial comparison are both preserved.
The same parent-lock pattern should be reviewed across authenticated writers;
only the payment failure is directly established by this diagnostic.

## Provenance and preservation

Worktree: `D:\CAPSTONE\swiftpress-trusted-file-cleaner-retention`.
Branch and HEAD remain `module-trusted-file-cleaner-retention` and
`59791fc8cad3000d087b81c273f60371c7f632fb`.
`package1-before.json` captures the original five tracked modifications and all
58 untracked files with SHA-256 hashes. `package1-before.patch` captures the tracked
delta. `package1-preservation.json` compares every original file after this work.
`inventory.json` contains the complete combined delta, separately attributed to
Package 1 and Package 2, including evidence and untracked files.

The Package 1 handoff was read and preserved. Canonical replay ordering remains:
256 manifest-ordered historical migrations, twelve MR09 artifacts, thirteen root
migrations, retention 160000, Manual authority 161000, then Package 2 162000.
The CLI created the new migration; its generated calendar timestamp was renamed
to `20261201162000` solely to respect these existing dependency dates. No earlier
migration or MR09 v4 candidate metadata was changed.

## Implemented corrections

* Analyzer idle polling uses bounded exponential backoff with independent random
  jitter. It starts at the existing configured interval and grows to a default
  maximum of 30 seconds (or the existing interval if already larger). Successful
  claims, completion/capacity release, and recovered work reset the delay. The
  first claim/recovery after process startup remains immediate.
* Heartbeat renewal keeps its existing dedicated executor and ownership checks;
  idle scheduling cannot queue heartbeats behind document work. Stale recovery
  has its own 60-second default schedule with 80–100% jitter, measured from RPC
  completion. Bounded polling remains the recovery mechanism after restart or a
  missed event. No notification delivery is required. Separate ingestion and
  worker processes have no existing process-local wake channel; no new listener,
  infrastructure dependency or unsafe wake endpoint was added.
* A service-only SECURITY INVOKER `claim_next_file_analysis_lane` wrapper combines
  the existing Registered-first and Guest fallback into one request. It preserves
  the original claim functions, row locks, eligibility, workload thresholds and
  leases. The strict result identifies the audience for the original release RPC.
  Only PGRST202/42883 permit the old two-request path, with a process-local
  60-second missing-contract probe bound. Timeout, denied, malformed and lost
  claim responses never invoke the fallback or replay that mutation.
* A partial `(lease_expires_at,id)` index excludes terminal history and matches
  the recovery predicate. No protected SQL function was replaced. Before and
  final catalog captures verify all twelve investigated existing RPCs retain
  their source, ownership, ACLs and other metadata.
* Registered configuration dispatch uses the existing authorized service read.
  The configuration RPC already calls and validates the full generic analysis;
  the redundant page-level generic analysis read is removed. Configuration and
  specialized analysis reads run together, retaining strict parsers and matching
  submission checks. B&W/Colored read RPCs fall from four to three; Book Binding
  from three to two, excluding authentication. No analysis/pricing formula changes.
* Authorized customer order reads run concurrently. Staff order reads share the
  same already-authorized client for independent financial, availability and
  artwork reads; the redundant artwork-specific role/branch checks are removed
  while each protected RPC still authorizes independently. No financial result,
  client or branch authority is cached across requests or mutations.
* Financial reads produce safe recovery messages and closed-vocabulary diagnostics
  for timeout, missing contract, authorization, business rejection, temporary
  dependency failure and invalid contracts. No arguments, backend messages,
  customer documents, tokens or credentials are logged by the new diagnostics.
  No automatic financial, Storage, order or claim mutation retry was added.
* The missing availability RPC was confirmed absent in the complete local schema.
  Its additive service-only implementation delegates lifecycle decisions to
  Package 1's existing classifier. It is bounded at 25 IDs, rejects malformed
  input and returns unavailable for unknown/shared/review states. It creates no
  parallel retention authority or deletion permission. Existing authorization
  still precedes the service call. App-first missing-function fallback is unchanged.
  Local SQL proves the installed contract; hosted 404 elimination is not claimed.

## Measurements and limits

`polling-metrics.json` runs both actual scheduler implementations over a virtual
24-hour clock, with five jitter seeds per deployed interval. It is a deterministic
idle workload comparison, not observed Azure traffic. Counts include two original
lane claims per empty poll, one new combined claim, and recovery calls:

| Lane/base interval | Before requests/day | After requests/day |
|---|---:|---:|
| Interactive / 15 seconds | 14,400 | 4,800–4,802 |
| General / 30 seconds | 8,640 | 4,800–4,802 |
| Both | 23,040 | 9,600–9,604 |

This is approximately **58.3% fewer idle gateway requests** at these settings.
It is not a promise that the supplied production count of 21,842 will fall by that
exact fraction. Combined claims reduce HTTP round trips; the underlying Registered
and Guest database eligibility checks still both run on an empty queue.

At these settings, steady idle pickup averages about 13.55 seconds under uniform
arrival, with an observed maximum below 30 seconds. The old Interactive mean/bound
was 7.5/15 seconds; the old General mean/bound was 15/30 seconds. Thus Interactive
idle pickup can be slower. This explicit tradeoff needs Architecture acceptance.
Completion drains immediately rather than waiting for the maximum idle delay.
The real accelerated-clock arrival test submits without any notification and
drains three jobs within its 150ms bound. These scheduling bounds exclude gateway
request duration and event-loop scheduling overhead.

Recovery occurs within 60 seconds after lease expiry in the default schedule,
versus a previous 30-second schedule, excluding RPC duration/lock contention and
bounded backlog batches. With the existing 120-second lease, an isolated crashed
attempt can therefore wait up to approximately 180 seconds plus pickup/request
time. The authoritative recovery batch remains 25. Both workers still perform
global recovery; independent jitter and lower frequency reduce activity, and
existing SKIP LOCKED protection prevents duplicate recovery of an analysis.
No durable leader election/cooldown was introduced, so redundant empty recovery
scans remain a documented limitation.

`recovery-plans-owner.json` contains twelve before and twelve after EXPLAIN
(ANALYZE, BUFFERS, FORMAT JSON) plans for the exact bounded recovery selection,
executed as `swiftpress_file_analysis_owner` with its real RLS. The fixture has
500 valid submissions/files/analyses, 20 stale processing rows, normal triggers
enabled and no hosted data. The index is transactionally dropped/recreated for
comparison, then rolled back. Median shared buffer hits fall **4,354 -> 3,309
(24.0%)**. Median execution is **462.80 -> 452.04ms (2.3%)**, with substantial noise
(before 227–862ms; after 238–802ms). Buffer reduction is confirmed; a substantial
elapsed-time improvement is not established. An earlier postgres-role selection
profile is retained separately in `recovery-plans.json` and is not substituted
for the protected-owner result.

`read-plans.json` records twelve full-function EXPLAIN/BUFFERS samples per protected
RPC, with 25-page synthetic files or 100 synthetic failed payment attempts:

| Unchanged RPC path | Median ms | Range ms |
|---|---:|---:|
| Registered generic analysis results | 1,170.16 | 223–4,097 |
| B&W configuration | 661.85 | 289–1,489 |
| Colored configuration | 283.67 | 181–532 |
| MR08 payment state, 100 attempts | 151.82 | 47–321 |

These are local results, not production latency guarantees or before/after
financial SQL improvements. The confirmed redundant generic JSON read is removed
at the application layer. MR08 already has a submission/created-at index and its
current readiness helper is a no-op. No unsupported financial rewrite was made.
The larger bulk fixture exceeded its profiling budget under existing guards;
an initial single-submission fixture also hit the real ten-file limit. Neither
guard was disabled for performance profiling. The final representative fixture
uses one file per submission. Those seed failures are not labelled RPC timeouts.

## Verification

The local Package 1 source-replay database was copied using pg_dump/pg_restore to
the separately named `swiftpress_backend_package2` database inside its labelled,
network-isolated disposable Postgres 17 container. Provider schemas, function
ownership and ACLs were preserved using the existing local platform installer.
Only the new database's synthetic transactional rows were cleared before testing.
The original Package 1 proof database was not reset or mutated. Concurrency uses
a further isolated `swiftpress_backend_package2_races` template copy. No unrelated
container or application was stopped.

| Final focused check | Result |
|---|---|
| Python worker/gateway/settings/API/orchestration/current-boundary tests | 145 passed, 0 failed |
| Application reliability/availability/retention/coordinator/payment-return tests | 65 passed, 0 failed |
| Permanent Test 256, unchanged | 88 passed, 0 failed |
| Permanent Test 257, unchanged | 49 passed, 0 failed |
| New permanent Test 258 | 21 passed, 0 failed |
| Permanent CP03A Test 239, unchanged | 34 passed, 0 failed |
| Permanent analysis status Test 246, unchanged | 9 passed, 0 failed |
| TypeScript | Passed |
| Scoped ESLint | Passed |
| Additive migration execution and predecessor/metadata checks | Passed |
| git diff --check | Passed |

The permanent tests use the same rollback-only financial-helper EXECUTE fixture
prerequisites documented by Package 1. No production/client privilege is added.
The initial Test 246 attempt lacked pgTAP initialization; the harness now supplies
that prerequisite and the unchanged nine-assertion test passes. Initial worker
fixture expectations were updated to account for the missing additive claim
probe, and the exact RPC allowlist adds only the approved wrapper. No protected
assertion was removed. Python reports two existing dependency deprecation warnings.

Real concurrent sessions (`concurrency.json`) prove distinct Registered/Guest
claims while the Registered transaction remains locked, no duplicate recovery
across simultaneous recovery calls, attempt 2 after restart, and rejection of
renewal by the stale owner. Existing worker tests retain dedicated heartbeat,
lease ownership loss, shutdown, cancellation and policy-failure coverage. New
tests cover outages/jitter, missing-contract reprobes, malformed present claims,
no fallback after ambiguous mutations, delayed arrival without notifications,
configuration parallelism and financial freshness after authoritative change.

Other targeted permanent results remain reported, not weakened:

* Test 216 aborts during the first payment creation. The independent current-
  onboarding diagnostic establishes the Package 1 source defect above.
* Test 172 aborts on its obsolete direct branch fixture before Guest admission.
  Its raw insertion does not establish current active onboarding. No replacement
  fixture result or successful full Guest regression is claimed.
* Test 189 has 34 passing assertions and one obsolete exact-40-table assertion
  (actual current schema: 43); Package 2 adds no public table. The assertion and
  source are unchanged. No new full authorization acceptance is inferred.

The detailed TAP, Python XML, catalog, plan and concurrency artifacts are in this
directory. Historical failed attempts remain distinguishable from final passing
runs. No production build, hosted browser QA or full unrelated test suite was run.

## CP03A, infrastructure and remaining review

Package 2 changes no File Cleaner executor, coordinator, physical deletion path,
CP03A scheduler, retention deadline or writer-finality contract. Coordinator
timeout/malformed/denied paths and one-shot ambiguity safeguards pass their
application tests. Permanent Tests 239/256/257 retain durable evidence, exact-
generation dispatch and Manual authority checks. Final catalog evidence shows
both retention flags OFF, all seven CP03A gates OFF, and zero physical claims.

Public branding already uses React request-scoped memoization; no cross-user cache
was added. Noncritical availability/artwork is fetched concurrently, but these
pages still await it; further streaming is unfinished behind the Architecture
conflict. Full representative Staff detail/report/artwork/Manual configuration
profiling and the full role/payment finality regression remain incomplete.

The supplied East Asia analyzer and Singapore database placements can contribute
network latency, but material impact was not measured here. The checkout contains
no Vercel preferredRegion/region deployment setting; actual hosted Vercel placement
is unverified. Existing local compose CPU/memory values are not treated as Azure
deployment evidence. No region, replica, timeout, privilege or memory setting was
changed. Production timeout/swap causality is unproven. No blanket foreign-key
indexes or advisor-driven SECURITY DEFINER removals were introduced; hosted
advisor findings were not fetched and remain separate Architecture triage.

Before integration, Architecture must resolve the financial row-lock conflict,
review the new availability/claim contracts and index evidence, accept or revise
the pickup/recovery tradeoff, and decide the remaining verification scope. The
current combined result is **not verified and not ready for Human Git/deployment
closure**. The earlier Package 1 handoff and artifacts are preserved as historical
evidence; its passing local suite does not cover the newly established payment
failure. No cleanup activation is authorized by this handoff.

## Complete inventories

See `inventory.json`: every original Package 1 file, every separate Package 2
implementation/test/evidence path, and the complete combined Git delta. The
evidence inventory includes itself without a recursive self-hash. Package 1
before/after hashes are in `package1-preservation.json`; no Package 1 file required
modification, so there is no changed Package 1 before/after pair.
