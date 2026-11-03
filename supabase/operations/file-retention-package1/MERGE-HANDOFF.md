# File Cleaner Package 1: final pre-merge compatibility decision

**SAFE TO MERGE WITH DOCUMENTED NON-BLOCKING LIMITATIONS**, for the Human-specified
base `59791fc8cad3000d087b81c273f60371c7f632fb`, with destructive cleanup disabled.
This is a compatibility finding for Human/Architecture review, not authorization to
perform Git closure, deploy, apply hosted SQL or activate deletion.

This supersedes the previous production-readiness classification in `HANDOFF.md`.
Disposable historical QA cleanup and production writer/provider acceptance are
later operational work, not prerequisites for this disabled code merge. No new
File Cleaner merge-blocking source defect remains in the checks performed.

## Git and target provenance

Worktree: `D:\CAPSTONE\swiftpress-trusted-file-cleaner-retention`.
Branch throughout: `module-trusted-file-cleaner-retention`.
Initial/final HEAD: `59791fc8cad3000d087b81c273f60371c7f632fb`.
Initial delta for this correction was five modified tracked files and 28 untracked
files from the prior implementation/verification. They were preserved.

The actual local `database-architecture` ref resolves to
`a7a681523a7db3ee0348ec5524ce84ddc5618edb`, an older ancestor of HEAD (verified
with `git merge-base --is-ancestor`). It predates CP03A/MR09 and is not a newer
competing target. The supplied base, with its integrated source and all thirteen
later root migrations, is the compatibility target. No remote freshness claim or
fetch was made. No Git write operation, hosted change, deployment, customer-data
operation, unrelated container shutdown or Backend Performance change occurred.

## Correct MR09 source, checksum and dependency finding

The committed adapter artifact and draft agree. The only genuine v2/v3 artifact
discrepancy is `20261201050000_manual_service_adapters.sql`:

* Old sealed hash: `525966bbac407fd0c77772c492e60a6278515d46f93fca2dff0862bc627ebd2f`.
* Committed UTF-8 LF hash: `34ba9bc10114733daa919298b7bd4c7e3352c6b2775a23c1cd72f8997ff301a3`.
* Checkout CRLF hash: `b91b26937e90cbf16ec4ea32a62e7988490486fc70d9936a281103970f759efb`.

History identifies introduction at `511e3fd635c1a693ebd8df16f5e991b4d8360e1b`.
No matching older tracked body or serialization variant recovered the old seal.
No SQL byte was changed to chase it. Independent source/contract review and local
execution validate the intended committed implementation: all **29 adapter
predecessor-body checks**, metadata restoration checks, the counter successor,
and the root GCash predecessor-body check passed. The GCash root migration
requires the counter function and verifies its exact source hash
`c00e45e6bb4c86ae22218e54f3b012d4c9c3e03e09e569110742d02f4e4c47b3`.

Separately reviewable metadata is under
`mr09-drafts/release/review-revisions/`: a v4 **candidate**, its sidecar and
`PROVENANCE.md`. It records exact committed source hashes and artifact
serialization hashes, preserves matching older identities, and corrects the
adapter discrepancy explicitly. `042000` already matches its sealed CRLF artifact;
its distinct LF Git hash is transport provenance, not another semantic mismatch.
All old manifests, sidecars, checksum lists, release SQL and drafts are unchanged.
The candidate is locally verified for explicit Human metadata review. It is not
a signature, old-v3 pass, hosted release approval or automatic replacement.

Canonical order is **256 manifest-ordered historical migrations -> twelve MR09
artifacts -> thirteen committed root migrations -> 160000 retention -> 161000
Manual authority**. Global filename sorting would place dependencies incorrectly.

## Approved Manual expiration implementation

The new additive `20261201161000_manual_absolute_deadline_authority.sql` adds
`expire_manual_submission_at_deadline(uuid,uuid)` and a dedicated NOLOGIN,
NOINHERIT, NOBYPASSRLS owner. It preserves the Human
`close_unpaid_manual_submission` routine and the restrictive
`mr09_owner_manual_service_no_mutation` policy unchanged.

The System RPC requires a genuine service request and enabled maintenance, locks
the canonical submission, verifies Manual attribution/branch lock, permits only
`draft`/`payment_pending` -> `expired` at immutable `created_at + 24 hours`, and
rejects any actual submitted order or file/order linkage. It cannot change a
deadline, price, quotation, payment, actor or order. Only UPDATE(status) and narrow
reads are added to its owner. Browsers/staff/anonymous receive no EXECUTE; service
gets no new blanket table write permission or owner membership.

Expiration is absolute even when an unsubmitted draft carries payment evidence:
the System receipt marks financial review, all payment rows remain unchanged, and
the existing financial classifier continues to prevent unsafe deletion. Existing
late financial-evidence paths remain available. An actual order always prevents
expiration. This replaces the earlier unapproved proposal's conservative
any-payment status veto; it does not alter the Human abandonment rule.

A separate FORCE-RLS immutable audit table records NULL System actor, real
initiating-staff attribution, prior status, creation/deadline/closure timestamps,
operation UUID and payment-review flag. Same-submission retries return the
original receipt; cross-submission request reuse rolls back. Status, receipt,
capability revocation and existing managed-upload cancellation commit together.
Started Storage requests remain uncertain, with no fabricated closure or finality.

The coordinator delegates Manual locking to that authority; Registered/Guest
selection retains an explicit parent lock and actual-order recheck. Blocked Manual
observations respect bounded retry/backoff. The original MR09 owner needs no
service-context mutation bypass. Installer SET/CREATE grants are restored. Supabase
automatically retains a creator ADMIN-only membership for the new role, with
neither SET nor INHERIT; only the installer has it. It cannot be removed by postgres
acting for the platform grantor, and is checked explicitly. No client or service
gets membership. Existing memberships and protected function metadata are preserved.

The deadline fence takes effect independently of a sweep. Durable terminal status
is written when the bounded maintenance coordinator processes a due row; no timer
refreshes the deadline. Maintenance and deletion default OFF, and merging does not
activate either. Test activation is synthetic and was disabled afterward.

## Actual replay coverage and fixture prerequisites

A new labelled, network-isolated disposable Postgres 17 container independently
executed the entire **281-file baseline** in the above dependency order. See
`merge-replay-result.json` for every source hash. Both File Cleaner migrations
were executed in rollback compatibility tests and then installed for real
multi-session races: **283 source applications including the delta**. The original
256/263-prefix and real Storage proof databases/evidence remain preserved.

Platform-only Auth/Storage/Realtime schemas came from the previously owned local
provider environment; no application snapshot or rows replaced source replay.
Bootstrap corrections are fully recorded in `merge-platform*.json`: exclude early
pure-expression application policies; preserve provider ACL lines in mixed ACL
blocks; and supply local installer grant options needed by historical MR05 source.
Only the precise previously missed source GRANT statements were reapplied. These
are disposable harness prerequisites, not production migration or grant changes.
Root files requiring preexisting installer SET/USAGE received temporary membership
with exact restoration checks. No source guard, predecessor digest or test assertion
was disabled. Old sealed-v3 failure evidence remains intact.

Full-target tests use rollback-only grants for four protected financial helpers to
the fixture installer because synthetic SQL inserts invoke invoker triggers as
postgres. Real application mutations already invoke their protected owners.
These grants do not reach service/browser roles and do not persist. The new audit
owner receives extensions USAGE only inside its rollback test to call pgTAP.

## Verification results and pre-existing failures

| Check | Clean complete baseline | Baseline plus File Cleaner |
|---|---|---|
| Test 239, unchanged | 34/34 | 34/34 |
| Test 243, unchanged old fixture | Aborts before assertions: inactive branch/onboarding | Same failure, before assertions |
| Test 243, current onboarding supplied only by harness | 45/45 | 45/45 |
| Test 256 | Not applicable | 88/88 full target; 89/89 existing installation fixture |
| Test 257 Manual authorization/lifecycle | Not applicable | 49/49 |
| Final Manual/Registered writer/order races | Not applicable | 4/4 real-session scenarios |

The 89th Test 256 assertion specifically verifies migration-time normalization of
a pre-existing 30-day completed deadline. The ordinary full-target test has no
pre-install fixture and therefore 88 assertions. It has no skipped or weakened
assertions. Both now include the approved Manual authority and fourth audit table.

Test 243's current-onboarding harness replaces only its obsolete direct branch
INSERT and seven branch references with an active branch created through the
actual invitation/onboarding contract. Every permanent assertion and original SQL
file remains unchanged. Raw baseline/delta failures are retained separately from
both passing current-fixture results. Test 239 needs no fixture adaptation.

Test 257 covers service-only invocation, owner flags/membership, column grants,
disabled maintenance, young drafts, four Manual services, real clock crossing,
genuine Human abandonment, immutable System audit, retries/request collisions,
rollback, locked quotations, all financial rows unchanged, payment-review flags,
submitted-order protection, portal revocation and unresolved started writers.
Four real session races verify Manual and Registered writer/order admissions:
55P03 while the parent lock is held; 55000 after expiry; no order created. Manual
receiving work is canceled through the existing no-write path; started work is
separately proven to remain uncertain by the permanent test. No Storage requests
occurred in these races.

The prior **106/106 application tests**, TypeScript and scoped ESLint results are
reused: none of their application source changed in this correction. New replay
scripts passed Node syntax checks; both SQL migrations executed on Postgres 17;
final whitespace and evidence parsing checks passed. No broad unrelated suite ran.

Additional MR09 draft application suites produced 27 passing leaf checks and one
failing leaf, `production remains unavailable` (Node reports 27 pass / 2 fail,
counting its parent). The same failure was reproduced using exact committed TS
bytes through a read-only preload; source hashes are in
`merge-manual-app-baseline.json`. That provisional assertion predates the committed
production-capable server contract. No File Cleaner source is involved. It was
reported, not disabled or weakened, and is a separate test-maintenance task.

## Protected contracts and reused Storage proof

Registered/Guest absolute creation deadlines, all five services' one-hour completed
retention, actual orders, payments/late receipts, analyzer termination, shared
references, signed capabilities and immutable one-shot deletion remain protected.
No applied SQL, pricing, inventory, reporting or UI behavior was changed outside
the approved File Cleaner delta. The additive Manual role changes only its new
authority. Existing CP03A queue/dispatch exclusion and its seven activation gates
remain intact; Test 239 and actual Test 243 Storage RLS assertions pass.

Reused pinned Storage v1.80.2 evidence: four real-provider groups and three integrated
SQL -> production executor -> provider -> independent backend-file groups passed.
Atomic bucket/name/version deletion preserves replacements, and stale duplicate
requests cannot remove a new generation. A lost successful response remains durable
review, without redispatch or a physical-erasure claim. A valid signed token can
recreate a path after deletion, so version checking alone never establishes writer
finality. The final authority change does not alter the executor/provider contract.
No expensive Storage one-shot fixture was repeated unnecessarily.

The original Package 1 local replay recorded a one-minute cadence adjustment.
The later Storage 1.84.25/free-tier compatibility correction intentionally removes
that adjustment: the updated candidate preserves the existing CP03A schedule
(currently every 15 minutes) and retains its original command and active state.
The replay fixture now asserts unchanged cadence; its updated full disposable
replay still requires re-execution before Architecture merge approval. The new
fresh baseline has no cron.job catalog; the migration creates no scheduler.
An authenticated first bounded invocation at release handles immediate startup.
Scheduler activation and hosted invocation remain separate operational work. Final merge database catalog
(`merge-catalog-result.json`) shows both retention controls OFF, all seven CP03A
gates OFF, zero physical claims, narrow RPC grants and no hosted-acceptance claim.

## Non-blocking QA and later operational work

The Human's disposable-QA designation does not create automatic deletion authority.
Unqualified legacy originals/previews and signed Tarpaulin revisions stay
review-required; qualified managed originals are independently considered.

Reuse `supabase/operations/cp03a-historical-qa-cleanup/README.md` for its supported
unlinked Guest/Registered cohorts: exact per-file review, authoritative abandonment
where required, bounded generation manifest, Human checkpoint/activation, tombstones,
fresh reference/payment/writer checks, one-shot dispatch and visible uncertainty.
Its documented residual-risk acceptance is operational API absence, not permanent
writer finality or backend erasure. No checkpoint, approval, activation or hosted
cleanup was executed here.

That existing procedure explicitly excludes **all order-linked objects**, including
completed orders. Any extension for identified order-linked disposable QA must be
a separately reviewed bounded operation with exact identities and fresh protection
checks; this package adds no bypass or unrestricted age rule. These later QA tasks,
provider/writer qualification, scheduler enablement and Human deployment decisions
are non-blocking for the disabled merge. The candidate MR09 metadata still needs
the explicit separate Human review requested; no old release seal is silently fixed.

## Evidence and complete changed-file inventory

Machine-readable results are alongside this report. The inventory below includes
the preserved prior delta, new authority/tests/harnesses, historical checkpoint
artifacts and separately reviewable MR09 candidate metadata. It is generated from
tracked differences and all untracked files, not just `git diff --stat`.

Modified tracked files (5):

* `app/api/internal/abandoned-drafts/route.ts`
* `app/api/staff/tarpaulin/[orderId]/revision-upload/finalize/route.ts`
* `app/order/draft/[submissionId]/layout.tsx`
* `lib/files/abandoned-draft-server.ts`
* `lib/files/abandoned-draft.test.mjs`

New files (58):

* `lib/files/draft-retention-state.ts`
* `lib/files/file-retention-cleanup.test.mjs`
* `lib/files/file-retention-cleanup.ts`
* `mr09-drafts/release/review-revisions/PROVENANCE.md`
* `mr09-drafts/release/review-revisions/mr09-release-package.v4.candidate.json`
* `mr09-drafts/release/review-revisions/mr09-release-package.v4.candidate.json.sha256`
* `supabase/migrations/20261201160000_trusted_file_retention.sql`
* `supabase/migrations/20261201161000_manual_absolute_deadline_authority.sql`
* `supabase/operations/file-retention-package1/ADAPTER-MISMATCH.md`
* `supabase/operations/file-retention-package1/HANDOFF.md`
* `supabase/operations/file-retention-package1/HISTORICAL-FINALITY-PROPOSAL.md`
* `supabase/operations/file-retention-package1/MANUAL-AUTHORITY-PROPOSAL.md`
* `supabase/operations/file-retention-package1/MERGE-HANDOFF.md`
* `supabase/operations/file-retention-package1/canonical-replay-result.json`
* `supabase/operations/file-retention-package1/canonical-test-239-baseline.json`
* `supabase/operations/file-retention-package1/canonical-test-239-retention.json`
* `supabase/operations/file-retention-package1/canonical-test-243-baseline.json`
* `supabase/operations/file-retention-package1/canonical-test-243-retention.json`
* `supabase/operations/file-retention-package1/concurrency-result.json`
* `supabase/operations/file-retention-package1/manual-expiration.sql.proposal`
* `supabase/operations/file-retention-package1/merge-catalog-result.json`
* `supabase/operations/file-retention-package1/merge-changed-files.json`
* `supabase/operations/file-retention-package1/merge-concurrency-result.json`
* `supabase/operations/file-retention-package1/merge-manual-app-baseline.json`
* `supabase/operations/file-retention-package1/merge-platform-acl-repair.json`
* `supabase/operations/file-retention-package1/merge-platform-mr05-repair.json`
* `supabase/operations/file-retention-package1/merge-platform-repair.json`
* `supabase/operations/file-retention-package1/merge-platform-result.json`
* `supabase/operations/file-retention-package1/merge-replay-result.json`
* `supabase/operations/file-retention-package1/merge-test-239-baseline.json`
* `supabase/operations/file-retention-package1/merge-test-239-retention.json`
* `supabase/operations/file-retention-package1/merge-test-243-baseline-current-fixture.json`
* `supabase/operations/file-retention-package1/merge-test-243-baseline.json`
* `supabase/operations/file-retention-package1/merge-test-243-retention-current-fixture.json`
* `supabase/operations/file-retention-package1/merge-test-243-retention.json`
* `supabase/operations/file-retention-package1/merge-test-256-retention.json`
* `supabase/operations/file-retention-package1/merge-test-257-retention.json`
* `supabase/operations/file-retention-package1/merge-verification-result.json`
* `supabase/operations/file-retention-package1/realtime-platform-result.json`
* `supabase/operations/file-retention-package1/storage-provider-result.json`
* `supabase/operations/file-retention-package1/storage-retention-result.json`
* `supabase/operations/file-retention-package1/verification-result.json`
* `supabase/tests/database/256_trusted_file_retention.test.sql`
* `supabase/tests/database/257_manual_absolute_expiration.test.sql`
* `supabase/tests/replay/256_canonical_compatibility.mjs`
* `supabase/tests/replay/256_canonical_retention.mjs`
* `supabase/tests/replay/256_file_retention.mjs`
* `supabase/tests/replay/256_local_environment.mjs`
* `supabase/tests/replay/256_realtime_platform.mjs`
* `supabase/tests/replay/256_retention_races.mjs`
* `supabase/tests/replay/256_storage_provider.mjs`
* `supabase/tests/replay/256_storage_retention.mjs`
* `supabase/tests/replay/257_committed_app_baseline.cjs`
* `supabase/tests/replay/257_merge_compatibility.mjs`
* `supabase/tests/replay/257_merge_environment.mjs`
* `supabase/tests/replay/257_merge_platform.mjs`
* `supabase/tests/replay/257_merge_races.mjs`
* `supabase/tests/replay/257_merge_replay.mjs`
