# Autoscaling amendment handoff - 2026-11-07

**Current approved target: one warm General replica, automatically scaling up to
five through the afa-general Service Bus scaler.** This supersedes only the fixed
five-replica configuration in the preserved v2 handoff below. F1/F2 are closed;
their implementation, SQL migration, Test 273 and all processing remain unchanged.

Local configuration preparation and focused verification are complete.
**Five-way Azure autoscaling, scaler authorization and safe active-work scale-in
are UNVERIFIED. Deployment remains blocked; no integration/deployment is approved.**
Stop at Architecture review. No runtime change was made to solve these limits.

## Amendment preflight and exact scope

Worktree, branch and HEAD remain the approved values recorded below. Initial
comparison matched all 42 accepted v2 files and all twelve protected file hashes.
The v2 ZIP and the separate MR-05/Azure readiness investigation were preserved.

Only four amendment files:
- services/file-analyzer/deploy/azure-dispatch/container-apps.plan.json
- services/file-analyzer/deploy/azure-dispatch/README.md
- services/file-analyzer/deploy/azure-dispatch/IMPLEMENTATION-HANDOFF.md
- services/file-analyzer/deploy/azure-dispatch/container-apps.plan.test.mjs (new)

The package now contains 43 implementation files: 39 original files unchanged,
three permitted deployment documents/plan amended, and one focused test added.
No business/runtime, processor, validator, canonical, upload, client, SQL or
workflow source was edited. Current amendment SHA-256 comparisons are exported.

## Configuration and identity

Review-only overlay for API 2025-07-01; deployAllowed remains false. General has
minReplicas 1, maxReplicas 5, custom type azure-servicebus, queue afa-general,
bare-namespace placeholder, messageCount "1", pollingInterval 30, cooldownPeriod
300, and a managed-identity resource-ID placeholder. Match that identity to the
General app's approved attached identity and existing client-ID environment entry.
The API image/engine, General command, Single revision mode, 1 CPU/2 GiB,
one-document concurrency, and other references are preserved. The existing
120-second grace value moved from overlay metadata to its actual API location,
template.terminationGracePeriodSeconds; it was not shortened.

API needs queue-scoped Data Sender. General needs queue-scoped Data Receiver AND
Data Sender for existing successor publication. The scaler needs an independently
verified runtime-property read; receiving alone does not establish that authority.
The Receiver definition includes queues/read, but effective KEDA managed-identity
authorization is not tested. No namespace exists. Do not add broad Data Owner or
SAS Manage as a workaround. Stop for separate review on a denied metric operation.
Interactive stays retained and inactive; no sixth consumer or extra app is added.

## Verification and safety limits

- Focused configuration: 8 passed / 0 failed / 0 skipped.
- Official Microsoft Scale/termination schema: 6 assertions passed, including
  negative type checks. This validates the selected overlay fields, not a complete
  ARM deployment, resolved placeholders or live identity/scale behavior.
- Existing dispatch/continuation Python: 44 passed / 0 failed / 0 skipped;
  2 deliberately deselected (five-process capacity and 105-second opt-in case).
- Existing recovery timer/hook/Manual cycle Node: 6 passed / 0 failed / 0 skipped.
- The passing idle test covers 10,000 empty receives and zero database discovery
  or periodic stale-recovery calls. Existing shutdown release, duplicate handling
  and broker-lock-loss tests pass using explicit local doubles.
- Whitespace check passed. No full build, SQL replay, heavy benchmark or live
  Azure/Service Bus test was newly performed for this configuration-only change.
  Earlier baseline failures and MR-05 replay blocker remain documented below and
  in the preserved readiness report; they were not repaired or hidden.

ActiveMessageCount is the inspected upstream metric, not an authoritative count
of PostgreSQL processing rows. Its locked-message behavior and Azure-managed KEDA
version remain unverified. If a locked message is omitted, five outstanding files
with one already locked can expose four and target four. If counted, metric five
can target five provided demand persists long enough. Neither conditional model
proves five ready workers. One-shot recovery may also occur before a scaled-out
replica is ready; original database/event deduplication still controls ownership.

Global counts do not identify idle replicas. Falling demand can select a busy
worker for removal even when enough other idle workers exist. The approximate
300-second stabilization is not a work-completion lock or guaranteed shutdown
time; KEDA cooldown concerns scale-to-zero and does not itself protect 5-to-1.
Original cooperative stop/release/publication and PostgreSQL lease protections
remain intact, but worst-case checkpoint/cleanup within the preserved grace and
forced-kill recovery are not proven for all eligible 50 MB files.

Required later live evidence: locked/renewed/settled metric readings, actual
1-to-5 ready replicas, five independent overlapping executions, scale-in while
processing with zero visible backlog, SIGTERM versus SIGKILL, ownership isolation,
broker acknowledgment loss, return recovery, and convergence to one healthy
minimum. If reliability needs runtime changes, stop for Architecture authorization.

## Costs and remaining release gates

At inspected East Asia retail rates, the warm single-replica gross compute
baseline is about $23.65/month if always qualifying idle, or $78.84 active
(730 hours). Above minimum, ALL replicas bill active: 2/3/4/5 continuously running
replicas imply $157.68/$236.52/$315.36/$394.20, before free grants and other costs.
Real cost depends on the time at each count, utilization, startup and stabilization.
No exact five-minute shutdown or idle-rate promise is made. Service Bus, shared
free grants, other apps, logging/network/storage and Students credit limitations
are separately described in README. No new credit/quota query was performed.

MR-05 baseline replay, authoritative quota/headroom, namespace/queue provisioning,
least-privilege identity bindings, reviewed image, heavy Linux cgroup capacity,
budget, real scaler/scale-in validation and controlled legacy-worker cutover remain
release gates. The unchanged fixed-five local compose/capacity fixture does not
test autoscaling.

New separate archive:
D:\CAPSTONE\swiftpress-afa-autoscaling-review-bundle.zip
Its external amendment evidence directory contains the exact checksum, initial/
final status, all source hashes, protected/F1/F2 comparisons, original/updated
configuration, amendment diff, full tracked diff and execution logs. The accepted
v2 archive is not overwritten. Local handoff is ready for independent review
with the blockers above; Git integration and production deployment are NOT APPROVED.

No commit, push, merge, rebase, permission grant, SQL write/migration, worker
start/restart, Azure/Vercel deployment, hosted mutation or production load occurred.

---

# Preserved v2 handoff - historical fixed-five proposal

# Architecture correction handoff v2 ? F1/F2 ? 2026-11-07

**F1 and F2 are implemented and locally verified. Submitted for independent Architecture review; no integration or deployment approval is claimed.**

## Preflight and preserved work

Worktree: `D:\CAPSTONE\swiftpress-afa-event-dispatch-5-analyzers`.
Branch: `architecture-afa-event-dispatch-5-analyzers`.
HEAD remains exactly `9a35a9438c509d2177b15ad1b0ae1044a31503d2`.
All 39 pre-existing source files matched the reviewed ZIP byte-for-byte before edits. Initial status, source hashes and a local initial snapshot were captured. The original review ZIP remains untouched. No reset, discard, checkout, rebase, stage, commit, push or merge occurred. Current package has 42 source files: the original 39 plus three focused test files. Historical migrations/tests, AGENTS.md and architecture source-of-truth documents remain unchanged.

## Confirmed defects and minimal corrections

F1: admission sent one notification per sibling. A processing predecessor made later exact claims busy; workers waited five seconds then abandoned. With maxDeliveryCount 20, a healthy predecessor exceeding roughly 100 seconds could consume a sibling's redelivery budget before it became eligible.

F2: Manual passed request cycle 0 permanently. Once the hook recorded `<submission>:0` as attempted, another Proceed in the mounted workspace could not get its own recovery timer.

Product changes are confined to the private dispatch candidate, internal dispatch/gateway/worker wiring, and one Manual request-cycle state. Original execution/result contracts and processors are unchanged. No shared HTTP 501 mapping, intake rule, upload limit or UI label/stage/notice was changed.

## F1: durable, submission-scoped continuation

Every admitted analysis retains its durable private event record. Admission now publishes only when that exact requested analysis is the eligible queued head within its submission. Other siblings still return the original queued identity but have no immediate dispatch route. They are not waiting in an abandonment loop.

The private selector uses the affected submission ID and existing indexes (`order_files_submission_idx`, unique submission/file-sequence index, and `file_analyses_file_key`). Its read-only Registered/Guest eligibility helpers are mechanically extracted from the hash-guarded original lane functions, add the submission predicate, select General, and remove only their claim/lock tail. The existing Manual adapter is retained. Actual exact claiming still calls the unchanged General predicates and locks. No new browser permissions, global scanner or ownership authority was introduced.

The private event records the successful claim worker/attempt. The new service-only `continue_file_analysis_dispatch(analysis_id,event_id,engine,max_attempts)` verifies that exact event's provenance and authoritative transition:

- Completed predecessor: original claim attempt and engine match the committed completion.
- Released predecessor: owner/engine are cleared and the original release's attempt decrement matches the recorded claim attempt.
- Active, stale-processing, failed, canceled, expired, never-claimed or exhausted work cannot invent a continuation signal.

It locks only the affected parent, checks current-file failure/attempt gates (while retaining processing locks even for removed files), and selects one admitted eligible queued head from that submission. It returns the existing successor analysis/event identity and does not reset results or create a new attempt. Selection is read-only; it does not re-enter admission while holding the parent, avoiding a parent/analysis lock inversion with simultaneous requests.

The worker invokes this once after successful original completion, verified release, or terminal message redelivery. It publishes the returned exact head **before settling the predecessor delivery**. A callback/publication failure preserves durable state and leaves the predecessor available for broker redelivery. Concurrent callbacks can publish duplicates of the same identity; original exact claims still permit one owner. Repeated old completion callbacks cannot advance while any sibling is processing.

Existing early/duplicate sibling notifications receive `parked`: durable admitted work remains in the database, with completion/release continuation or authorized request/return as its future path. Their old messages are completed promptly, without abandonment. `busy` remains only for short database transaction/row-lock contention. The broker's maxDeliveryCount stays **20**; it was not raised. Healthy predecessor runtime therefore consumes zero sibling redelivery attempts. A queued predecessor whose publication is lost is still subject to the explicitly accepted request/return recovery limitation.

Different submissions lock different parent rows and keep independent eligible heads, retaining five-worker concurrency. Within a submission only the original one-processing-file rule applies. Selection orders the already-admitted queued candidates by file sequence; admission/processing already committed before another request arrives is not preempted.

## Reliability and accepted limits

- Publication interrupted after selection: durable identity remains; predecessor redelivery or exact authorized return can publish the same head.
- Publication succeeds but settlement reply is lost: redelivery repeats safely; ownership/results do not reset.
- Broker lock loss after committed completion: continuation can still publish the authoritative eligible head; the lost delivery is not falsely settled.
- Cooperative shutdown: original release runs; verified queued release may publish the same eligible head before the old message is settled. No claim is transferred without original authority.
- Stale lease: continuation does not discover/recover it; the original exact request/return pathway does so. Stale owners cannot replace the current owner.
- Failure/cancellation/expiry/exhaustion: no inappropriate sibling continuation occurs; failed submissions remain blocked under existing recovery restrictions.

A process crash between committed completion and successor publication can still require the approved request-driven recovery. No new unattended guarantee, timer, scheduled publisher, periodic stale scan, recurring query, or global scheduler was added. Infrastructure outages can still reach broker retry/dead-letter limits; normal sibling serialization does not consume that budget.

## F2: each Manual Proceed has a request cycle

`ManualOperationalWorkspace` stores `analysisRequestCycle` and increments it after each successful explicit document Proceed response. The hook receives that cycle instead of constant 0. Its existing one-shot 30-second scheduler remains unchanged. A new cycle replaces any outstanding prior timer; the same cycle cannot rearm after firing. Terminal/ineligible recovery is rejected by the existing authorized server action, and unmount cancels the timer. Photo, workflow stages, labels, notices, Registered/Guest behavior and authorization are unchanged.

Tests invoke two real Proceed handlers on the same mounted-workspace state and observe cycles 1 and 2. Separate hook lifecycle tests verify first/second 30-second opportunities, same-cycle deduplication, replacement, terminal cleanup and unmount. Manual server tests verify no dispatch after expired/locked drafts and no admission of unrequested files; existing completed/failed and Registered/Guest cases remain.

## Verification results

- Full analyzer suite with six real five-process light/heavy scenarios: **532 passed, 2 failed, 4 skipped**. Both failures are the unchanged legacy Python static assertions previously reproduced from HEAD. Skips are the three opt-in real database tests and the 105-second case; all were executed separately.
- Real PostgreSQL suite on owned v2 clones: **3 passed, 0 failed, 0 skipped**. Covers five independent submissions, duplicate claim ownership, three source-size cases, concurrent continuations, concurrent exact return recovery, original release and stale leases.
- Focused continuation run with the 105-second opt-in: **6 passed, 0 failed, 0 skipped**. An additional shutdown-publication test passes and is included in the full suite. The original Book Binding processor was held at its checkpoint for **105.452 seconds**; A/B/C completed once, with zero abandonment/dead letters, and one active file per submission. Broker/database doubles are explicit in this test; SQL ownership is verified separately.
- Mixed 1/2/3/1/2-file groups: nine files completed once, maximum five active workers, maximum one per submission, zero abandonment/dead letters. Five independent one-file groups also retain five active workers.
- Permanent Test 273: **82 passed, 0 failed, 0 skipped**, complete finish plan and rollback. Includes original 60 assertions plus sibling heads, queued-without-publication, verified continuation provenance, three exact completions, duplicate callbacks, failure/expiry/exhaustion gates, restrictive owner/path, private selector grants and removed terminal-file preservation. Historical Test 272 is unchanged.
- Node: Registered 13/13; Guest 22/22; Manual 21 passed/1 pre-existing accordion failure; timer 3/3; hook 2/2; mounted Manual cycle 1/1; unchanged analyzer-client tests 2/2. Total **64 passed / 1 failed / 0 skipped**.
- TypeScript: **passed**.
- ESLint: **passed**, 0 errors / 1 existing unused-variable warning. Production build: **passed**, exit 0, with synthetic localhost Supabase placeholders; no hosted runtime acceptance.
- `git diff --check`: passed before export.

The full Python suite again includes five separate OS processes and representative exact-50-MB B&W/Colored/Book Binding and mixed files. These remain native-text/color PDFs with metadata padding; they do not prove worst-case raster/DOCX behavior or Azure cgroup capacity. Current per-process raw evidence is exported separately; the original capacity evidence file is preserved.

Real PostgreSQL races: ten simultaneous successor selections return one successor identity; ten duplicate claims give one owner; ten mixed continuation/return requests reconcile the same next identity. Seven files then complete via original completion contracts. A stale owner cannot replace a recovered owner. All mutations occurred only in disposable local databases.

## Database traffic and plan observations

The passing idle test performs **10,000 empty broker receives with zero database discovery or stale-recovery calls**. The 105-second blocked-predecessor interval adds zero claim/discovery calls while existing heartbeats remain active. There is no completion work when idle.

Each actual completion/release/terminal redelivery performs at most one continuation RPC and publishes at most one exact wakeup. The RPC reads only the predecessor/event/affected submission and its queued siblings; no global job scanner is exposed. Original lease/cancellation RPC frequency is preserved. Duplicate signals are bounded by received messages, not a database timer.

Session-local auto_explain traces on rolled-back synthetic fixtures verify the predicates and existing indexes. The pending-sibling callback selected the correct second file in **472.406 ms** with tracing enabled (shared buffer hits 1,147). A separate all-completed callback trace measured 888.722 ms during concurrent regression work. These diagnostic values include existing RLS/helper execution and tracing overhead; they are not production latency promises. PostgreSQL chose some sequential scans on tiny fixture tables; no claim that every physical plan uses an index is made. The logical queries are submission/ID-bound, index-supported, and never run periodically. Full traces are included for independent performance review; no existing policy or unrelated index was changed.

## Protection, deferred issue and deployment prerequisites

All eight processors retain their exact initial/baseline-checkout bytes. Individual baseline blob/checkout/final SHA-256 comparisons are exported. The sorted processor manifest is unchanged:
`ae02632e382c687b7aa0f08af4feb4b7cfcb4490bd9511b0b06be4b3a4abafb2`.
The orchestrator, canonical resolver, validator, shared analyzer-client HTTP 501 mapping, historical migrations/tests, upload/catalog and unrelated business behavior are unchanged.

The prior synthetic oversized API defensive-response observation remains separately recorded. The Human confirmed the ordinary upload path is constrained by Supabase Free Storage's 50 MB limit; reachability of that synthetic oversized request through ordinary validated upload was not established. Per this directive no client mapping, intake, limit or UI change was made. The analyzer retains the exact decimal 50,000,000-byte protective boundary; current API boundary tests still accept 49,999,999/50,000,000 and reject 50,000,001 without publication/processing.

The existing MR-05 historical replay blocker remains visible and unmodified: `20261201140000_six_post_deployment_qa.sql` requires missing local producer column INSERT authority while its policy already exists. Prior reproduction occurs before dispatch is installed. No bypass, manual grant, protected-role repair or complete clean replay is claimed. Candidate v2 installation and its preservation guards passed independently on the available disposable predecessor.

Azure target remains five total General replicas, one active document each, at the inspected planning baseline 1 vCPU/2 GiB each. Interactive is retained for rollback and excluded from the five active target consumers. No hosted app/resource/replica/identity/environment was changed or restarted. Prior quota response was empty; allocation/headroom and worst-case heavy capacity remain unverified. Live Service Bus connectivity and full Azure end-to-end operation were not tested. Human rollout still requires reviewed image/identity roles, quiescing old polling consumers, schema compatibility, quota, capacity and live verification. Retained cost figures are planning estimates, not a verified student-subscription bill.

## Readiness and review archive

- Local F1/F2 implementation: **complete and locally verified within the stated test boundaries**; submitted, not self-approved.
- Independent Architecture source review: **ready with full source/evidence**.
- Git integration: **not approved / not ready pending independent Architecture and Human closure**.
- Production deployment: **not ready / not approved**; historical replay, Azure quota/capacity and hosted end-to-end prerequisites remain.

Review archive: `D:\CAPSTONE\swiftpress-afa-event-dispatch-review-bundle-v2.zip`. It includes all 42 current source files, every new/untracked file, full binary-safe tracked patch, initial/final statuses, source hashes, correction manifest, tests/logs, plans, protected comparisons and inherited blocker evidence. Original relative paths are preserved. Final file count and ZIP SHA-256 are supplied in the final report/checksum sidecar; an archive checksum is not embedded in itself. Secrets, actual .env files, customer documents, database exports, baseline snapshots and dependencies are excluded.

No Git writes, hosted SQL, Azure/Vercel deployment, paid provisioning, hosted worker restart, production data edit, new polling, scheduled job or unrelated feature occurred. The existing local Docker engine was started solely to run the authorized disposable database tests; hosted resources were not accessed for mutation.

## Exact correction files (relative to reviewed v1 package)

- `components/staff/manual-analysis-retry.test.mjs`
- `components/staff/manual-operational-workspace.tsx`
- `lib/order/use-analysis-dispatch-recovery.test.mjs`
- `lib/staff/manual-workflow.test.mjs`
- `services/file-analyzer/app/dispatch.py`
- `services/file-analyzer/app/supabase_gateway.py`
- `services/file-analyzer/app/worker.py`
- `services/file-analyzer/deploy/azure-dispatch/IMPLEMENTATION-HANDOFF.md`
- `services/file-analyzer/deploy/azure-dispatch/README.md`
- `services/file-analyzer/deploy/azure-dispatch/service-bus.plan.json`
- `services/file-analyzer/tests/test_current_rpc_boundary.py`
- `services/file-analyzer/tests/test_dispatch.py`
- `services/file-analyzer/tests/test_dispatch_database.py`
- `services/file-analyzer/tests/test_submission_continuation.py`
- `services/file-analyzer/tests/test_worker.py`
- `supabase/migrations/20261201171000_afa_request_driven_event_dispatch.sql`
- `supabase/tests/database/273_afa_request_driven_dispatch.test.sql`

## Complete current changed/created source manifest

- `app/guest/order/draft/[submissionId]/analysis-actions.test.mjs`
- `app/guest/order/draft/[submissionId]/analysis-actions.ts`
- `app/guest/order/draft/[submissionId]/guest-file-upload.tsx`
- `app/order/draft/[submissionId]/analysis-actions.test.mjs`
- `app/order/draft/[submissionId]/analysis-actions.ts`
- `app/order/draft/[submissionId]/registered-customer-file-upload.tsx`
- `app/staff/orders/create-manual/operational-actions.ts`
- `components/staff/manual-analysis-retry.test.mjs`
- `components/staff/manual-operational-workspace.tsx`
- `lib/order/analysis-dispatch-recovery.test.mjs`
- `lib/order/analysis-dispatch-recovery.ts`
- `lib/order/use-analysis-dispatch-recovery.test.mjs`
- `lib/order/use-analysis-dispatch-recovery.ts`
- `lib/staff/manual-operations.ts`
- `lib/staff/manual-workflow.test.mjs`
- `services/file-analyzer/.env.example`
- `services/file-analyzer/app/dispatch.py`
- `services/file-analyzer/app/main.py`
- `services/file-analyzer/app/service_bus.py`
- `services/file-analyzer/app/settings.py`
- `services/file-analyzer/app/supabase_gateway.py`
- `services/file-analyzer/app/worker.py`
- `services/file-analyzer/app/worker_process.py`
- `services/file-analyzer/deploy/azure-dispatch/IMPLEMENTATION-HANDOFF.md`
- `services/file-analyzer/deploy/azure-dispatch/README.md`
- `services/file-analyzer/deploy/azure-dispatch/container-apps.plan.json`
- `services/file-analyzer/deploy/azure-dispatch/local-capacity-evidence.json`
- `services/file-analyzer/deploy/azure-dispatch/local-five-workers.compose.yml`
- `services/file-analyzer/deploy/azure-dispatch/service-bus.plan.json`
- `services/file-analyzer/requirements.txt`
- `services/file-analyzer/tests/dispatch_fakes.py`
- `services/file-analyzer/tests/test_api.py`
- `services/file-analyzer/tests/test_current_rpc_boundary.py`
- `services/file-analyzer/tests/test_dispatch.py`
- `services/file-analyzer/tests/test_dispatch_database.py`
- `services/file-analyzer/tests/test_execution_engine.py`
- `services/file-analyzer/tests/test_general_capacity.py`
- `services/file-analyzer/tests/test_polling_reliability.py`
- `services/file-analyzer/tests/test_submission_continuation.py`
- `services/file-analyzer/tests/test_worker.py`
- `supabase/migrations/20261201171000_afa_request_driven_event_dispatch.sql`
- `supabase/tests/database/273_afa_request_driven_dispatch.test.sql`

---

Prior handoff history below is retained for context. Current v2 decisions, tests and Human scope above supersede earlier verification status and the previously escalated 501 scope discussion.

# Focused Architecture review pass ? 2026-11-07

**Local correction/verification pass complete to its authorized boundary. Independent source review ready. Functional acceptance remains incomplete; Git integration and production deployment are NOT ready/approved.**

The original five-General-worker architecture and all implementation code are preserved. This pass changed only the newly created dispatch SQL test (renumbering, legitimate fixtures and additional security assertions), its implementation handoff, and the existing new Python database test (boundary verification). No application/runtime code was changed during this focused pass.

## Preflight and numbering

Exact worktree, branch and HEAD were verified: `D:\CAPSTONE\swiftpress-afa-event-dispatch-5-analyzers`, `architecture-afa-event-dispatch-5-analyzers`, `9a35a9438c509d2177b15ad1b0ae1044a31503d2`. The initial 39 files exactly matched the previous handoff. Their initial status and SHA-256 hashes were captured before edits. All existing implementation work remains present; no Git write operation occurred.

Test 273 was verified unoccupied. Only the untracked dispatch test was renamed to `supabase/tests/database/273_afa_request_driven_dispatch.test.sql`; references and synthetic fixture identifiers were updated. The historical `272_claim_release_managed_receipt_visibility.test.sql` is unchanged.

## Permanent dispatch SQL: 60 passed, 0 failed, 0 skipped

The new test now uses the established Test 247 invitation/onboarding sequence: authenticated synthetic Super Admin calls `create_branch_with_invited_admin`; service-role server attests accepted/check_setup/setup/check_finish/signout and login under a distinct subsequent session. Both ordinary API activation and direct privileged activation are tested as denied before that sequence. No guard, role grant, policy or function was disabled or changed. Manual fixtures use the existing `create_manual_order_submission` RPC under the assigned Branch Admin, followed by existing `request_manual_file_analysis` admission.

All Registered, Guest and Manual assertions execute, including exact identity, duplicate owner exclusion, original General eligibility, submission serialization, private dispatch authority, canceled/expired submission exclusion, retry exhaustion, and exact stale-lease recovery. Guest/Manual return recovery preserves both analysis and event identities; non-owners cannot renew their leases. The original completion path rejects an expired submission.

The unchanged additive dispatch migration was reinstalled successfully in a newly owned local clone, `afa_candidate_20261107`, and all 60 assertions passed there. Its own original metadata/membership/policy preservation guards executed successfully. This is independent candidate installation on the available local predecessor, not proof of complete historical replay.

## Migration replay: blocked independently of dispatch

Attempted all pending migrations in order after restoring only the existing local QA schema into owned disposable `afa_replay_20261107` (source history through 20261201122000). The new database was assigned its intended `postgres` owner; no source database or global role was modified. Migrations 20261201130000 and 20261201131000 pass. Exact failure:

- Migration: `20261201140000_six_post_deployment_qa.sql`.
- SQLSTATE: `55000`; message: `Existing MR-05 producer authority required`.
- Existing emitter and `realtime` USAGE: present. Existing `swiftpress_mr05_emitter_insert` policy: present. Required `has_column_privilege(...,'realtime.messages','payload','INSERT')`: **false**.
- The failure occurs with no dispatch schema/RPC installed. The same missing prerequisite exists in the separate candidate test clone. It is not introduced by dispatch.
- Historical MR05-B establishes column INSERT authority and its policy together. Blindly rerunning it is not a legitimate repair because its immutable preflight rejects already/partially installed policy state. No manual grant or guard bypass was performed.

Complete empty-cluster historical replay remains **unverified**. The available schema is an incomplete local authority predecessor, and the shared QA cluster has existing global roles. This pass did not claim a pending-sequence attempt was a clean full replay. A verified predecessor or separately approved baseline authority reconciliation is required. This remains a release blocker even though candidate installation and its 60 dispatch assertions pass independently.

## Three size cases: API boundary passes; Manual integration gap remains

A new opt-in Python test executes the real FastAPI route, actual `SupabaseGateway`, and real PostgreSQL `prepare_file_analysis_dispatch` transaction. Only broker publication is captured. It verifies:

| Uploaded source bytes | HTTP | Publications | Processing created |
| ---: | --- | ---: | ---: |
| 49,999,999 | 202 queued | 1 | 0 before worker claim |
| 50,000,000 | 202 queued | 1 | 0 before worker claim |
| 50,000,001 | 501 unsupported on three explicit requests | 0 | 0 |

Oversized first admission leaves zero analysis rows and zero durable dispatch records because the original queue call rolls back in the rejecting transaction. Existing previously admitted queued work remains byte-for-byte unchanged, is not published and receives 501. No internal SQL error or size exception text reaches the HTTP response. Missing internal authorization receives 401 and publishes nothing. The separate processor/validator fixtures still exercise actual valid exact-size PDFs. Upload policies, catalog limits and validator/canonical algorithms remain unchanged.

**Unresolved application-level integration defect:** the unchanged server-only analyzer client maps a well-formed 501 `unsupported` response to `{available:true}`. A deterministic probe using that actual client and actual Manual operation shows Manual Proceed returns queued files with `notice:null` after rejection. This can appear pending without clear blocked/unavailable feedback, although the API sends no message and starts no processing. Repeated API requests remain rejected; no recovery publisher is created. Registered/Guest paths without a prior attempt subsequently reconcile missing analysis to unavailable, but full customer/staff acceptance is not claimed.

The affected correction path was stopped without changing the existing client, Manual workflow, upload or UI. Minimal amendment needed: explicitly authorize the server-only analyzer-client outcome mapping for HTTP 501/unsupported to the existing unavailable signal, with focused caller regression coverage so Manual uses its existing unavailable notice. No upload maximum, validation algorithm or UI redesign is needed. Architecture must resolve this before approving the package. This is a newly exposed dispatch integration defect, separate from the three pre-existing test failures below.

## Baseline failure reproduction

A temporary snapshot was materialized from `git show HEAD:<path>` under ignored `node_modules/afa-review-pass/baseline`; no checkout, reset or other worktree was modified. It is not included as unrelated source in the review ZIP.

- Baseline Python selected tests: **0 passed, 2 failed, 8 deselected**. Both reported failures reproduce. The legacy RPC-source-line extraction is identical between baseline and current gateway; the old static assertion expects identifiers instead. The `Uncertain` scan catches existing `setUncertain` names in unchanged Manual intake/payment/upload components. The existing static test itself is unchanged.
- Baseline Node Manual test: **14 passed, 1 failed, 0 skipped**. The same collapsed-accordion assertion fails against baseline source, which already lacks that accordion. No existing UI/assertion was altered to obtain a pass.
- Classification for all three: **pre-existing and unrelated**, supported by direct baseline execution and source comparisons. Windows IPC restrictions seen on earlier runs are environment limitations; escalated local execution was used for the final multiprocessing tests.

## Current regression results

- Analyzer suite including all six opt-in real five-process scenarios: **520 passed, 2 failed, 2 skipped**. Failures are the reproduced baseline static tests. Both skipped opt-in database tests were run separately: **2 passed, 0 failed, 0 skipped**.
- Node: Registered 13/13, Guest 22/22, timer 3/3, analyzer-client existing tests 2/2, Manual 19 passed/1 baseline failure. Total: **59 passed, 1 failed, 0 skipped**. The oversized Manual probe is an observed defect, not a passing acceptance test.
- TypeScript `--noEmit`: **passed**.
- ESLint: **passed**, 0 errors / 1 existing unused-variable warning. Production build: **passed**, exit 0, with synthetic localhost Supabase placeholders; no hosted runtime connectivity acceptance.
- `git diff --check`: passed before export.

The five-process rerun completed all light, heavy Book Binding, exact-50-MB B&W, exact-50-MB Colored, mixed, and five exact-50-MB Book Binding scenarios. Five separate processes/submissions were concurrently inside original processors before the barrier was released. Latest process peaks range approximately 98?336 MiB for these representative fixtures. Fresh per-process evidence is in the ZIP's `_review/capacity-rerun.json`; the original `local-capacity-evidence.json` is retained unchanged. Padded native-text PDFs are not worst-case raster/DOCX fixtures. Azure 1-vCPU/2-GiB limits were not enforced.

Real PostgreSQL rerun: five simultaneous exact General claims on independent submissions; ten racing deliveries give one owner; six original completions; zero query failures/timeouts. Five claim subprocesses completed in 0.638 seconds including Docker/psql overhead in that run. The added boundary test verifies the three sizes independently of that ownership test.

Idle polling remains zero: the passing regression performs 10,000 empty broker receives with no database claim/discovery or stale-recovery calls. The immediate dispatch, exact ownership, one-shot 30-second timer/unmount cancellation, return recovery, duplicate notification, broker/lease loss and cancellation tests pass. No scheduler, periodic outbox scan or unattended recovery was introduced.

## Preservation and Azure assessment

All eight processor files retain the initial byte hashes and match baseline checkout bytes. The original orchestrator, validator and canonical resolver remain unchanged. The sorted processor manifest remains `ae02632e382c687b7aa0f08af4feb4b7cfcb4490bd9511b0b06be4b3a4abafb2`. The ZIP includes individual baseline Git-blob, baseline-checkout and final SHA-256 comparisons, with the checkout newline convention explicit.

Read-only Azure inspection again confirms Azure for Students Enabled; General and Interactive each remain min/max 1 at 1 vCPU/2 GiB. Environment quota response is still `{"value":[]}`. No five-replica allocation was attempted, so actual capacity/headroom remains unverified. The target remains five total General replicas (5 vCPU/10 GiB), with Interactive retained for rollback and excluded from the target active pool.

[Azure for Students](https://azure.microsoft.com/en-us/free/students/) offers credit/free amounts, not proof that this subscription can provision this pool. Remaining credits and subscription-specific restrictions are unverified. [Container Apps quotas](https://learn.microsoft.com/en-us/azure/container-apps/quotas) depend on subscription/environment and usage; an empty response is not an unlimited allocation. Retained East Asia compute-only 730-hour list-rate planning remains $394.20 always active / $118.26 always qualifying idle, before grants and excluding other services/fees. This is not a student bill or verified cost credit coverage. Actual five-replica Azure operation and worst-case heavy-file capacity remain deployment blockers.

## Export and decisions

Review ZIP: `D:\CAPSTONE\swiftpress-afa-event-dispatch-review-bundle.zip`. Original relative repository paths are preserved. It contains all 39 current changed/created source files, full binary-safe tracked diff, initial/final statuses and manifests, protected hashes, commands, logs, updated handoff and review assessments. All new/untracked implementation files are included. ZIP file count and final SHA-256 are supplied in the final report and checksum sidecar; a checksum is not embedded inside its own archive.

- Local implementation acceptance: **incomplete**, because oversized Manual rejection feedback is unresolved; the authorized correction pass itself is complete.
- Independent Architecture source review: **ready**, with complete source/evidence and visible blockers.
- Git integration: **not ready / not approved**.
- Production deployment: **not ready / not approved**.

No hosted SQL, Azure/Vercel deployment, resource changes, worker restarts, environment changes, production data edits, or Git writes occurred. All SQL mutations were confined to owned disposable local databases. No protected source or historical migration/test was changed.

---

The following is the original implementation evidence, retained for history. Where it records initial incomplete tests, the focused review results above supersede that verification status.

# Local implementation handoff: five General analyzers

Status: implementation submitted for Architecture review with verification limitations below. This is not independent verification, production acceptance, or authority to deploy.

## Repository and scope

Worktree: `D:\CAPSTONE\swiftpress-afa-event-dispatch-5-analyzers`.
Branch: `architecture-afa-event-dispatch-5-analyzers`.
Approved and final HEAD: `9a35a9438c509d2177b15ad1b0ae1044a31503d2`.
Resume preflight verified the expected worktree, branch and HEAD. The resumed tree already contained the authorized unfinished implementation; its dirty state was preserved. No reset, discard, branch switch, commit, push or merge occurred. Final `git diff --check` passes. Existing migrations and permanent tests remain unchanged; only the new candidate migration and Test 273 are added. No architecture document or AGENTS.md was edited.

## Event dispatch and recovery

The authorized Registered, Guest and Manual server pathways retain their existing admission/authentication checks. The internal analyzer API now atomically reconciles admission and the private durable event identity in PostgreSQL, then immediately publishes a minimal General-lane Service Bus event. An unpublished/ambiguously delivered event remains recoverable by its original analysis identity. Results are never cleared by dispatch.

Every eligible B&W, Colored and Book Binding request routes to General. The target is five total General replicas, each with one document thread, one heartbeat thread and an independently generated worker UUID. Interactive remains a retained rollback application, excluded from this target pool; the deployment plan requires Human-controlled quiescence of its old consumer before cutover. It does not configure an additional active consumer.

The browser owns one 30-second timer for an actively observed pending request. Its authenticated action reads that submission's authoritative files and retries only queued analyses. Processing, completed, failed and unrequested rows are excluded. Unmount cancels the timer; there is no server-side replacement timer. Returning invokes authenticated reconciliation for already-requested queued/processing rows, allowing exact stale-lease recovery. Normal uploads without an admitted analysis cannot start through recovery. Existing failure, cancellation, expiry and authorization restrictions remain authoritative. A closed browser may leave an unpublished request pending until return, as approved.

The worker performs Peek-Lock reception with prefetch zero and one message at a time. It never calls database job discovery or periodic stale recovery. Broker reconnects and lock renewals are transport operations. Existing database lease renewal, cancellation checks, execution, completion, failure, retry limits and cooperative shutdown remain in use. Malformed/forged events dead-letter; transient claim/ownership contention abandons for bounded broker redelivery. PostgreSQL remains the owner even after delivery ambiguity or broker lock loss.

## Database/security review

Candidate: `20261201171000_afa_request_driven_event_dispatch.sql`.
It adds a private dispatch schema/table and two service-role-only public RPCs, with owner-only private helpers. The dispatch record is keyed by analysis ID; repeated sends reuse its event identity. There is no publisher scan or scheduler. The private schema/table are denied to anon, authenticated and service_role; functions run under the existing restrictive analysis owner, fixed search paths and FORCE RLS. Temporary migration membership and public-schema CREATE are revoked. Catalog snapshots assert that existing function metadata, policies and memberships did not change.

Exact claim helpers derive from hash-guarded current lane function bodies, adding only exact analysis identity and source-size predicates. The General branch of the original predicates retains Registered, Guest and Manual eligibility, parent locking, attempt limits and worker leases. Interactive claims are explicitly rejected by the new public RPC. Original claim functions, grants and submission-level serialization are unchanged. A forged event ID cannot select arbitrary work; service callers cannot turn exact claims into queue scans. Claims validate engine, lane, worker identity, envelope and original claim result. Service Bus does not grant business ownership.

The candidate installed successfully in the owned disposable local database `afa_general_fb3b68b33e`. No hosted database was used. This is not a complete clean HEAD replay: replay encountered the existing MR-05 Realtime authority guard at migration 20261201140000. The candidate was evaluated on a clone of the available local QA schema with guarded current Manual lane contracts, preserving that limitation.

Test 273 reached 40 passing assertions, including exact/duplicate claims, source boundaries, lane restrictions, leases, cancellation and private authority. It then stopped at the existing initial branch activation guard: `Initial activation requires verified setup and subsequent password login`. Guest/Manual assertions after that fixture are present but unexecuted. The guard was not disabled or bypassed. A passing complete Test 273 or complete migration replay is not claimed.

A separate real PostgreSQL race test cloned the candidate database to `afa_dispatch_concurrency_f30024a52d`: five concurrent General claims for five independent 50,000,000-byte/11-page Book Binding submission records all acquired distinct owners. Ten racing deliveries for a sixth analysis produced exactly one owner; all six completed through the original completion RPC. Five claim calls took 4.444 seconds including Docker/psql startup (individual subprocess times 3.483?4.421 seconds), with zero query failures or timeouts. This tests authoritative metadata/ownership, separately from real processor fixtures.

## 50 MB boundary audit

The source maximum is decimal 50,000,000 bytes. Existing service configuration defaults and the inspected local database allow 104,857,600 bytes; the database file-registration guard uses the current service maximum. Local Storage configuration allows 100 MiB. Intake uses managed/direct storage upload rather than sending the document body through a Next Server Action. Analyzer dispatch carries IDs, not document bytes; artifact download uses the unchanged trusted storage gateway. No upload/validation limit was raised.

The new dispatch transaction and exact-claim predicates reject source metadata above 50,000,000 bytes. Test 273 accepts exactly 50,000,000 and rejects 50,000,001, including an already-recorded event whose source metadata is oversized. Existing upload behavior remains unchanged and can still accept a larger file under its existing service rules; it will be ineligible for this analyzer boundary.

Real valid 50,000,000-byte, 11-page PDF fixtures pass the unchanged validator inspection for B&W, Colored and Book Binding and the unchanged canonical resolver. A separate generated canonical PDF above 50,000,000 bytes remains accepted by that resolver: canonical size was not conflated with uploaded source size. General eligibility imposes no old Interactive 10-page/10-MiB cutoff. Existing file type/service rules still apply.

These tests cover direct validation/resolution, source admission metadata and real execution separately. They do not establish a full browser-to-hosted-Storage-to-broker-to-worker 50 MB transaction. DOCX conversion remains protected with its existing 60-second conversion and 512-MiB expanded-content safeguard. Arbitrary image-heavy PDFs, high page counts, DOCX expansion/conversion and hosted transport settings remain unverified. No universal worst-case 50 MB capacity claim is made.

## Five-process capacity evidence

Each scenario spawned five independent Windows Python processes, using the original orchestrator and processors, with five unique analysis/submission/worker identities. A barrier inside an original processor cancellation checkpoint proved all five process calls were active before completion. Messaging/database doubles were instrumented; the separate PostgreSQL test above verifies real ownership.

Fixtures contain real native-text/color PDF pages with uncompressed metadata padding to reach exact source sizes. They are representative fixtures, not worst-case content. Light is 12,000 bytes/1 page; heavy is 12,000,000 or 50,000,000 bytes/11 pages. Heavy B&W and Colored each used five exact 50 MB sources. Raw per-process evidence is in `local-capacity-evidence.json`.

| Scenario | Processes completed | Largest process peak MiB | Sum of process peak MiB | Total engine CPU seconds | Largest engine wall seconds |
| --- | ---: | ---: | ---: | ---: | ---: |
| five-exact-50MB | 5 | 332.14 | 1639.02 | 0.0312 | 0.1461 |
| five-heavy-binding | 5 | 153.96 | 769.35 | 0.0 | 0.0014 |
| five-heavy-bw | 5 | 335.17 | 1670.95 | 0.375 | 0.357 |
| five-heavy-colored | 5 | 331.02 | 1596.27 | 4.0468 | 1.3449 |
| five-light | 5 | 94.7 | 465.98 | 0.0 | 0.1295 |
| mixed | 5 | 335.13 | 843.35 | 1.0937 | 0.9654 |

Peaks include fixture construction and are sums of individual high-water marks, not synchronized resident-memory measurements. CPU/wall observations cover the engine interval after the entry barrier and can round to zero for short Book Binding work. No Azure cgroup CPU or memory limits were enforced. These runs do not prove five worst-case heavy documents fit 1 vCPU/2 GiB each.

## Verification results and bounded database traffic

- Full analyzer suite with required Windows IPC permissions: **514 passed, 2 failed, 7 skipped**. The skips are six opt-in capacity scenarios and one opt-in real PostgreSQL test, executed separately. The six capacity scenarios passed, and the real database concurrency test passed. Exact-size validator/canonical tests pass in the full suite.
- Two unchanged legacy static tests fail: the RPC allowlist extracts source lines rather than call identifiers, and an `Uncertain` substring scan catches existing `setUncertain` variables in three unchanged Manual components. The allowlist extraction is identical to HEAD; baseline variables were verified from HEAD. The current AST RPC boundary test includes the two authorized RPCs and passes.
- Focused Node tests: **57 passed, 1 failed** across timer, Registered, Guest and Manual tests. The unchanged Manual accordion assertion already fails against HEAD, whose UI has no such accordion. New recovery assertions pass; no UI assertion was weakened.
- TypeScript: **passed**, direct local compiler `--noEmit`.
- ESLint: **passed**, zero errors and one pre-existing unused `lifecycleEnabled` variable warning. Production build: **passed** (`next build`, exit 0), using nonsecret localhost Supabase placeholders. Bundle compilation, integrated TypeScript, page-data collection and final build output completed; this does not verify hosted runtime connectivity.
- Idle measurement: **10,000 empty broker receives, zero database claim/discovery calls and zero stale-recovery calls**. The production loop has no idle database path. Five idle replicas retain this invariant; no five-replica hosted request measurement is claimed.
- Local immediate-dispatch test requires execution within 0.5 seconds with one prepare call and one exact claim. Six-message capacity test confirms the sixth waits while five consumers are occupied. Duplicate, ambiguous delivery, claim outage, terminal retry exclusion, message lock loss, database lease loss and shutdown tests pass.
- Active database work remains document-bound: one exact claim per notification, the unchanged immediate/30-second heartbeat, existing cancellation checks and terminal completion. Representative 11-page runs recorded 5 cancellation reads for Book Binding, 37 for B&W and 47 for Colored. The separate SQL workload used five parallel claim calls, ten deliberate duplicate-race calls and six completions, with no discovery queries. No end-to-end heavy hosted database load/cost bound is claimed.

## Protected source verification

All eight processor files retain their original on-disk bytes. Initial and final sorted path/SHA256 manifest digests are identical:
`ae02632e382c687b7aa0f08af4feb4b7cfcb4490bd9511b0b06be4b3a4abafb2`.
The orchestrator, canonical resolver and validator match HEAD, accounting only for the existing checkout newline convention. No pricing, configuration, inventory, payment or order module was changed.

## Azure prerequisites and readiness

Read-only Azure inspection found Azure for Students Enabled, East Asia Consumption environment, and current General/Interactive allocations of 1 vCPU/2 GiB each. The local General target is min/max 5, retaining 1 vCPU/2 GiB per replica: 5 vCPU/10 GiB total. The environment usage response was empty (`value: []`), so subscription quota/headroom and actual replica capacity are **not verified**. Resource sufficiency for arbitrary 50 MB content remains unverified; no larger allocation is proposed as approved.

`README.md` documents the read-only Microsoft price lookup: compute-only 730-hour planning is $394.20 always active or $118.26 always qualifying idle, before grants and excluding other services/fees/credit rules. This is not a verified student bill. Queue entities, queue-scoped managed identity permissions, reviewed image, quota, inactive Interactive cutover and live heavy-file verification remain deployment prerequisites. The plans are review overlays, not complete deployable ARM templates.

**No hosted resources changed:** no hosted SQL/migrations, Azure/Vercel deployment, replica changes, resource creation, worker restart, hosted environment edits, live order/payment/inventory mutation or historical analysis edits. Only owned local database clones were mutated. Local code is ready for Architecture review with the stated gaps; full verification and production readiness are not established. Architecture/Human decisions remain required for the next stage.

## Complete changed/created file list

- `app/guest/order/draft/[submissionId]/analysis-actions.test.mjs`
- `app/guest/order/draft/[submissionId]/analysis-actions.ts`
- `app/guest/order/draft/[submissionId]/guest-file-upload.tsx`
- `app/order/draft/[submissionId]/analysis-actions.test.mjs`
- `app/order/draft/[submissionId]/analysis-actions.ts`
- `app/order/draft/[submissionId]/registered-customer-file-upload.tsx`
- `app/staff/orders/create-manual/operational-actions.ts`
- `components/staff/manual-operational-workspace.tsx`
- `lib/order/analysis-dispatch-recovery.test.mjs`
- `lib/order/analysis-dispatch-recovery.ts`
- `lib/order/use-analysis-dispatch-recovery.ts`
- `lib/staff/manual-operations.ts`
- `lib/staff/manual-workflow.test.mjs`
- `services/file-analyzer/.env.example`
- `services/file-analyzer/app/dispatch.py`
- `services/file-analyzer/app/main.py`
- `services/file-analyzer/app/service_bus.py`
- `services/file-analyzer/app/settings.py`
- `services/file-analyzer/app/supabase_gateway.py`
- `services/file-analyzer/app/worker.py`
- `services/file-analyzer/app/worker_process.py`
- `services/file-analyzer/deploy/azure-dispatch/IMPLEMENTATION-HANDOFF.md`
- `services/file-analyzer/deploy/azure-dispatch/README.md`
- `services/file-analyzer/deploy/azure-dispatch/container-apps.plan.json`
- `services/file-analyzer/deploy/azure-dispatch/local-capacity-evidence.json`
- `services/file-analyzer/deploy/azure-dispatch/local-five-workers.compose.yml`
- `services/file-analyzer/deploy/azure-dispatch/service-bus.plan.json`
- `services/file-analyzer/requirements.txt`
- `services/file-analyzer/tests/dispatch_fakes.py`
- `services/file-analyzer/tests/test_api.py`
- `services/file-analyzer/tests/test_current_rpc_boundary.py`
- `services/file-analyzer/tests/test_dispatch.py`
- `services/file-analyzer/tests/test_dispatch_database.py`
- `services/file-analyzer/tests/test_execution_engine.py`
- `services/file-analyzer/tests/test_general_capacity.py`
- `services/file-analyzer/tests/test_polling_reliability.py`
- `services/file-analyzer/tests/test_worker.py`
- `supabase/migrations/20261201171000_afa_request_driven_event_dispatch.sql`
- `supabase/tests/database/273_afa_request_driven_dispatch.test.sql`
