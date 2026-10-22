# CP-01 / CP-02 / CP-03A Git closure and deployment readiness diagnosis

Diagnosis only. No implementation, accepted test rerun, database/Storage write,
staging, commit, push, merge, deployment or activation occurred. This report is
for independent Architecture review, not authorization to perform those actions.

## A. Package readiness

| Package | Implementation | Existing verification | Git closure | Deployment |
|---|---|---|---|---|
| CP-01 | COMPLETE | PASS, accepted source/tests preserved | READY | CONDITIONAL: coordinated Analyzer/Validator rollout and functioning Analyzer workers |
| CP-02 | COMPLETE | PASS, accepted Guest/Walk-in and hours evidence | READY | CONDITIONAL: MR predecessor integration and authorized universal-hours migration |
| CP-03A | PARTIAL overall; supported upload/lifecycle and discovery implementation present | PASS within accepted scope; GAP for remaining native/physical cases | READY for the selective, disabled-capability scope below | CONDITIONAL with automatic deletion disabled; not unrestricted cleanup deployment |

Git readiness means a reproducible, explicitly scoped source commit can be
submitted for Architecture/Human closure. It does not mean merge approval,
production activation, or that incomplete physical-cleanup cohorts have passed.
No new critical source defect was confirmed in this bounded diagnosis.

## B. CP-03A capability readiness

| Capability | Source readiness | Deployment readiness | Activation readiness |
|---|---|---|---|
| Managed upload/lifecycle | Implemented; real Registered/Guest and ten other accepted native results give eleven PASS overall | CONDITIONAL on CP SQL, current Validator image/configuration and compatible Vercel rollout | CONDITIONAL; enable only after exact endpoint, CORS, credentials and corresponding DB gates are configured |
| Daily Storage discovery | Implemented; accepted 36 checks, real ten-object/four-page API listing and rollback SQL qualification | CONDITIONAL on November SQL/security and maintenance configuration; safe to deploy dormant | CONDITIONAL for non-deleting maintenance only; scheduler/Vault, service access and lifecycle authorization must be provisioned separately |
| Automatic physical cleanup | Implemented only for acknowledged, closed, unregistered managed attempts; not complete for all cohorts | May be committed/deployed dormant with every destructive control disabled | NO: not qualified for activation; backend-wide conditional deletion/finality is not proven |

### Confirmed source safety and limitations

Registered and Guest entry points use server/SQL authority, immutable per-attempt
paths, one-use tickets and slot generations. Registration serializes on the
submission, checks the slot generation and existing logical-file occupancy, and
binds current Storage ID/version to the accepted receipt. Different attempts may
produce separate retained objects, but cannot both register conflicting files in
one slot. Cancellation/recovery do not replay ambiguous bytes. Original/preview
provenance and transaction-end checks remain. Browser React state is not the
exclusive authority. #11's historical TimeoutExpired was a harness failure before
arbitration, not a proven application race. Human usability QA remains deferred.

Order existence, ANY payment row, configuration/order locks, active analysis,
registered original/preview references, current participants and uncertain writers
protect the new operational cleanup path. Payments protect independently of an
unproven external provider settlement. #14 canonical native qualification is
still incomplete; source exclusions and accepted SQL evidence do not manufacture
that result. Managed/path safeguards survive feature rollback.

Discovery is server-only through the existing privileged administrator client;
this is not a new bucket-limited credential. No customer/public listing grant is
introduced. Flat list-v2 plus per-object info binds bucket/path/ID/version/size;
unknown objects and replacements are retained. Durable run/cursor leases prevent
competing commits, whole-page failure does not advance a cursor, and the next
full scan starts no sooner than start + 24 hours. Existing 15-minute scheduler
ticks can continue the SAME incomplete scan. Four pages of five objects per
invocation, the request/runtime budget, 10,000-page review ceiling and durable
backoff bound load. This is not a guarantee of an exact daily wall-clock start
when the scheduler is unavailable. Catalogue enumeration is not physical backend
inventory; catalogue-invisible blobs remain outside this guarantee.

Retirement uses the existing cleanup queue, exact manifests and permanent
reference tombstones. Rechecks retain active/protected/uncertain objects.
Acknowledgements remain observations. Ambiguous deletion/result recording and
expired execution leases retain exclusion for review, without automatic replay.
The operational mode does not make legacy Registered files, preview parents,
uncertain writers or replacement versions automatically removable. These retained
cohorts mean universal eventual removal / bounded accumulation is not established.

The provider DELETE is path-based: checking ID/version immediately beforehand is
NOT an atomic provider compare-and-delete. Database tombstones prevent legitimate
application reuse, but do not exclude privileged/out-of-protocol Storage writes
between the check and removal. A returned 2xx, 400/404, or catalogue absence does
not prove permanent physical finality. No disabled gate conceals or resolves this
race; automatic physical cleanup must remain OFF.

### Manual hosted cleanup: separate evidence and reconciliation

Accept the Human's report of nineteen expired Registered files removed, including
the first independently SQL-confirmed catalogue absence and eighteen subsequent
exact-path absence reports. The estimated hosted catalogue change is 273 to 254
files and about 1,093.57 to 962.03 MiB (roughly 131.54 MiB difference). It is manual
process evidence, not native CP-03A worker/finality qualification or independent
backend byte-reclamation proof. No manual deletion was repeated here.

The one-time tool performs no SQL writes, so database references must NOT be
assumed reconciled. Remaining order_files/submission/preview/analysis references
can create unavailable previews or stale download links. They are not grounds
for blanket deletion or invented receipts. Minimum separate reconciliation scope:
seal the nineteen exact identities from the candidate export and audit; perform
read-only reference, order/payment/processing/analysis checks; preserve an
external-removal observation; propose only the necessary authoritative missing-file
availability/tombstone updates for approval. Do not cascade-delete historical
business rows, replace receipts, or delete previews. The existing local read-only
query for the first object is a diagnostic, not a completed nineteen-object
reconciliation package. Current hosted row state was not queried or guessed here.
This is a data-availability/reconciliation dependency, not evidence that the new
cleanup worker may be enabled. Protected/active references, if found, require
investigation before exposure in the affected customer workflow.

## C. Migration readiness

Exactly eleven November files exist in the approved release, with accepted SQL
hashes 11/11 MATCH. Original order and SQL bytes are preserved; renamed timestamps
do not require replay or revision of r3's historical installation. Current workspace
contains 226 migration files: 214 at/before the accepted hosted latest, eleven CP
files and ONE excluded later file. No duplicate migration version was found.

Accepted hosted baseline: 214 migrations, latest 20261014130000, version-list MD5
43a4941e12a1bde50d62c2aac7223b47. This is accepted evidence, not a new live privileged
hosted catalogue export. The two latest SQL files retain the exact hashes in the
accepted real PostgreSQL ROLLBACK result. Owner/grant restoration and disabled
postconditions are not proof of a future hosted installation under changed MR
owners/triggers. Preflights must remain intact; do not bypass them to install.

| Order | Approved November SQL file | Accepted SHA-256 |
|---|---|---|
| 1 | `supabase/migrations/20261130010000_correct_universal_branch_operating_hours.sql` | `7e4cc26faca649691c1fc44850bc6de3b0cea4789703a0bb33ade2d5e201686a` |
| 2 | `supabase/migrations/20261130020000_prepare_abandoned_draft_sessions.sql` | `713aff90afcbbf9af5a432a3473b00d61b84d90a76d0ad6f77cc232b5582608b` |
| 3 | `supabase/migrations/20261130030000_prepare_abandoned_draft_cleanup_queue.sql` | `5ba5456c7ecb2d4e9b807a0aea4900003033633fd916f1c954080ec31ee01643` |
| 4 | `supabase/migrations/20261130040000_prepare_exclusive_draft_writers.sql` | `1e0e29c8ac4cb2c046fc007a290741e1eb13e073c1821de8603a5430e7f0c30b` |
| 5 | `supabase/migrations/20261130050000_reconcile_managed_draft_object_identities.sql` | `11648d85eefb3fa3876a35948af8221aef538dcf0c125870a8f9199359c31bf6` |
| 6 | `supabase/migrations/20261130060000_prepare_exact_orphan_attempt_cleanup.sql` | `f0e8475052b4d5a653c103ffdb80592a54e6cfa422a94dacea8cff9a7292c0b4` |
| 7 | `supabase/migrations/20261130070000_prepare_abandoned_draft_reconciliation.sql` | `de839ef71d69cd70b2de4a18ce54e2ae99149c66d575b5283f98a1b2efa44e70` |
| 8 | `supabase/migrations/20261130080000_bind_managed_storage_receipt_versions.sql` | `ffb1e8d260610c14e0084bfeb2d11bb0e7212951f5c1d0f21a8f000936541903` |
| 9 | `supabase/migrations/20261130090000_extend_reconciliation_schedule_readiness.sql` | `8ee1eeb0c9cde5b01901331af6150b70b38704b51368651a0198527609e27f75` |
| 10 | `supabase/migrations/20261130100000_prepare_daily_managed_catalog_scan.sql` | `3cd12867a582d97c03c695d376115883d2e48de24a5866dcd1234aca0d1d774d` |
| 11 | `supabase/migrations/20261130110000_prepare_storage_api_eventual_cleanup.sql` | `36afb5cac729260edf27c961557bffc327e805bbc2514c3dad11b6c3b3153992` |

The excluded `supabase/migrations/20261016130000_prepare_protected_file_lifecycle.sql`
is still physically present and byte-unchanged, but is outside the release. Its
associated Test 232 and unused legacy route/server preparation are not recommended
for this CP commit. The shared lifecycle-core parser/executor contracts actually
used by CP-03A remain included. Optional `get_file_lifecycle_availability` belongs
to the excluded preparation; none of the eleven migrations creates it. The
application deliberately preserves baseline behavior only for its missing-RPC
codes PGRST202/42883, while malformed/denied present contracts fail closed. Do not
advertise that optional preparation's availability-state feature as installed.

An unrestricted supabase db push from THIS dirty workspace could apply excluded
130000. Do not use it. Apply only the explicit approved release list after the
selected Developer 2 package, with the required controlled installation roles.
Neither the 214 hosted history nor r3's existing installation is to be rewritten.

### Actual Developer 2 dependency, not another CP rename request

Live GitHub `dev2-mr03-mr07-integration` is now
`5772749c7b103f50cd18bdda016fd1dc1cf63fef`, thirteen commits beyond cached local
`origin/dev2-mr03-mr07-integration` at `a779ac9`. No local ref was fetched/updated.
The live `docs/dev2-migration-replacement-manifest.md` explicitly leaves successor
versions and effective MR-04/MR-05 lineage selection to the integration owner.

Known collisions recorded by that current manifest:

- MR03 20261009120000 vs hosted Colored V6 coverage.
- MR03 20261010120000 vs hosted MR02 pricing groups.
- Conditional MR05 20261012120000 vs hosted MR08 capacity.
- Conditional MR05 20261012121000 vs hosted MR08 installment authority.

Unversioned MR03/MR04/MR05 successors and their guarded prerequisite definitions
must be finalized BEFORE installation. This is an upstream release dependency;
CP's November timestamps are complete and are NOT being changed. Final approved
MR versions must be checked against the reserved November range before integration.
No CP November collision currently exists. No assertion is made that unassigned
MR successors are deployable merely because their draft SQL exists. Protected
function source anchors and ownership/grants must be reconciled on the selected
MR lineage; no conflict is silently fixed in this diagnosis.

### Active references and evidence validity

Four active Node source-contract files now load the November names. Current release
inventory and rename record agree. SQL bodies still contain point-in-time comments
using old migration shorthand; those are not executable file references and were
preserved byte-for-byte. Historical sealed manifests, hashes and snapshots still
record the original names and must NOT be rewritten or reused as approval for the
renamed live source. Core implementation hashes match the accepted manifest using
the approved filename mapping; the changed test reference normalizes back exactly
to its accepted bytes. No functional implementation change invalidated the accepted
11 native passes, 36 checks or rollback qualification. No accepted suite was rerun.

## D. Git closure inventory

Current branch/HEAD match the expected baseline; 43 tracked modifications and the
selectively enumerated untracked CP source are present. No files are staged.
GitHub database-architecture and the latest READY production Vercel deployment both
resolve to 0a9a935c2cab36bc40d763b91162cce37cb7c882. The Developer 2 branch has not
been integrated into this worktree. Integration/merge is separate from freezing the
reviewed CP source commit.

Below is the exact recommended staging scope. `M` denotes an existing tracked
modification and `A` a currently untracked addition. Use explicit literal paths
(including bracketed Next route segments), never git add -A or a directory sweep.
The 214 unchanged baseline migrations, package.json/lock, Dockerfiles, requirements
and ordinary unchanged source already belong to HEAD and need no new staging.
The dormant shared Manual compatibility adapters are preserved as existing CP
contracts; no MR09 UI, foundation DDL or speculative MR09 installation is included.
Controlled Tests 238/239 are source artifacts with explicit isolated-test guards:
238 remains unexecuted, 239 retains accepted evidence. Do not run an indiscriminate
all-database-tests command or count Test 238 as passed.

### Tracked modifications to stage

```text
M app/api/files/[fileId]/canonical/route.test.mjs
M app/api/files/[fileId]/canonical/route.ts
M app/api/photo-original/[fileId]/route.test.mjs
M app/api/photo-original/[fileId]/route.ts
M app/api/tarpaulin/[orderId]/revision/route.ts
M app/guest/[branchId]/actions.ts
M app/guest/[branchId]/page.tsx
M app/guest/api/files/[fileId]/canonical/route.ts
M app/guest/api/uploads/authorize/route.ts
M app/guest/api/uploads/process/route.ts
M app/guest/api/uploads/register/route.ts
M app/guest/canonical-preview.tsx
M app/guest/not-found.tsx
M app/guest/order/draft/[submissionId]/guest-file-upload.tsx
M app/guest/order/draft/[submissionId]/page.tsx
M app/guest/order/new/page.tsx
M app/guest/session-ended/page.tsx
M app/order/draft/[submissionId]/cancel-actions.ts
M app/order/draft/[submissionId]/registered-customer-file-upload.tsx
M app/order/new/actions.ts
M app/orders/[orderId]/page.tsx
M app/staff/orders/[orderId]/page.tsx
M app/staff/tarpaulin/[orderId]/page.tsx
M components/order/active-order-exit.tsx
M lib/auth/customer-sign-out.ts
M lib/guest/abandoned-resource-cleanup.test.mjs
M lib/guest/abandoned-resource-cleanup.ts
M lib/guest/guest-workflow-regression.test.mjs
M lib/order/customer-draft-file-removal.test.mjs
M lib/order/customer-draft-file-removal.ts
M lib/order/secure-pdf-viewer-context.ts
M lib/supabase/admin.ts
M services/file-analyzer/app/processors/colored_print.py
M services/file-analyzer/app/processors/colored_print_v8.py
M services/file-validator/.env.example
M services/file-validator/app/main.py
M services/file-validator/app/settings.py
M services/file-validator/app/supabase_gateway.py
M services/file-validator/app/validator.py
M services/file-validator/tests/test_api.py
M services/file-validator/tests/test_gateway.py
M services/file-validator/tests/test_validator.py
M supabase/tests/database/206_branch_operating_hours_standard_etc.test.sql
```

### New application/service/migration/test source to stage

```text
A app/api/internal/abandoned-drafts/route.ts
A app/api/order/draft-participation/route.test.mjs
A app/api/order/draft-participation/route.ts
A app/api/order/draft-upload/route.test.mjs
A app/api/order/draft-upload/route.ts
A app/guest/[branchId]/actions.test.mjs
A app/order/draft/[submissionId]/layout.tsx
A components/order/active-order-exit.test.mjs
A components/order/file-availability.tsx
A components/order/registered-draft-participation.test.mjs
A components/order/registered-draft-participation.tsx
A lib/auth/customer-sign-out.test.mjs
A lib/files/abandoned-draft-contract.ts
A lib/files/abandoned-draft-daily-scan.test.mjs
A lib/files/abandoned-draft-daily-scan.ts
A lib/files/abandoned-draft-eventual-cleanup.ts
A lib/files/abandoned-draft-executor.ts
A lib/files/abandoned-draft-reconciliation.test.mjs
A lib/files/abandoned-draft-reconciliation.ts
A lib/files/abandoned-draft-server.ts
A lib/files/abandoned-draft-storage-discovery.ts
A lib/files/abandoned-draft-storage-eventual.test.mjs
A lib/files/abandoned-draft.test.mjs
A lib/files/availability.test.mjs
A lib/files/availability.ts
A lib/files/draft-object-identity.ts
A lib/files/draft-write-safety.test.mjs
A lib/files/draft-write-safety.ts
A lib/files/lifecycle-core.test.mjs
A lib/files/lifecycle-core.ts
A lib/files/managed-upload-server.ts
A lib/files/managed-upload.test.mjs
A lib/files/managed-upload.ts
A lib/files/manual-compatibility-rpc.ts
A lib/files/manual-compatibility.test.mjs
A lib/files/manual-compatibility.ts
A lib/files/manual-upload-server.ts
A lib/files/receipt-readiness-corrections.test.mjs
A lib/order/registered-customer-logout-cancellation.ts
A services/file-analyzer/tests/test_colored_text_isolation.py
A services/file-validator/app/exclusive_writer.py
A services/file-validator/app/managed_preview.py
A services/file-validator/tests/test_exclusive_writer.py
A services/file-validator/tests/test_exclusive_writer_api.py
A services/file-validator/tests/test_managed_preview.py
A supabase/migrations/20261130010000_correct_universal_branch_operating_hours.sql
A supabase/migrations/20261130020000_prepare_abandoned_draft_sessions.sql
A supabase/migrations/20261130030000_prepare_abandoned_draft_cleanup_queue.sql
A supabase/migrations/20261130040000_prepare_exclusive_draft_writers.sql
A supabase/migrations/20261130050000_reconcile_managed_draft_object_identities.sql
A supabase/migrations/20261130060000_prepare_exact_orphan_attempt_cleanup.sql
A supabase/migrations/20261130070000_prepare_abandoned_draft_reconciliation.sql
A supabase/migrations/20261130080000_bind_managed_storage_receipt_versions.sql
A supabase/migrations/20261130090000_extend_reconciliation_schedule_readiness.sql
A supabase/migrations/20261130100000_prepare_daily_managed_catalog_scan.sql
A supabase/migrations/20261130110000_prepare_storage_api_eventual_cleanup.sql
A supabase/tests/database/231_universal_branch_operating_hours.test.sql
A supabase/tests/database/233_abandoned_draft_session_preparation.test.sql
A supabase/tests/database/234_abandoned_draft_activation_and_exclusion.test.sql
A supabase/tests/database/235_abandoned_draft_cleanup_queue.test.sql
A supabase/tests/database/236_exclusive_draft_writer_protocol.test.sql
A supabase/tests/database/237_guest_retention_and_managed_namespaces.test.sql
A supabase/tests/database/238_reconciliation_and_guest_admission.test.sql
A supabase/tests/database/239_managed_receipt_versions_and_reconciliation_readiness.test.sql
```

### Operator/release documentation and generic tools to stage

```text
A supabase/operations/cp03a_install_disabled_coordinator.sql
A supabase/operations/cp03a-manual-cleanup-verification/SwiftPress_Expired_Draft_Storage_Cleanup.py
A supabase/operations/cp03a-manual-cleanup-verification/test_verification.py
A supabase/operations/cp03a-manual-cleanup-verification/release-migrations.json
A supabase/operations/cp03a-manual-cleanup-verification/migration-renames-20261130.json
A CP01_CP02_CP03A_GIT_DEPLOYMENT_READINESS_DIAGNOSIS.md
```

Total recommended paths: **113** (43 modified tracked files, 64 new release-source files, five selected operator/release files and this report).

### Exact rename/deletion disposition

All eleven old migration filenames were UNTRACKED before renaming. Therefore there
are **zero tracked migration deletions to stage** in this worktree. The new names
are eleven additions. Do not manufacture deletion entries or add the excluded
migration. Historical old-to-new mapping:

| Former untracked filename | New filename |
|---|---|
| `20261016120000_correct_universal_branch_operating_hours.sql` | `20261130010000_correct_universal_branch_operating_hours.sql` |
| `20261016140000_prepare_abandoned_draft_sessions.sql` | `20261130020000_prepare_abandoned_draft_sessions.sql` |
| `20261016150000_prepare_abandoned_draft_cleanup_queue.sql` | `20261130030000_prepare_abandoned_draft_cleanup_queue.sql` |
| `20261016160000_prepare_exclusive_draft_writers.sql` | `20261130040000_prepare_exclusive_draft_writers.sql` |
| `20261016170000_reconcile_managed_draft_object_identities.sql` | `20261130050000_reconcile_managed_draft_object_identities.sql` |
| `20261016180000_prepare_exact_orphan_attempt_cleanup.sql` | `20261130060000_prepare_exact_orphan_attempt_cleanup.sql` |
| `20261017190000_prepare_abandoned_draft_reconciliation.sql` | `20261130070000_prepare_abandoned_draft_reconciliation.sql` |
| `20261018120000_bind_managed_storage_receipt_versions.sql` | `20261130080000_bind_managed_storage_receipt_versions.sql` |
| `20261018121000_extend_reconciliation_schedule_readiness.sql` | `20261130090000_extend_reconciliation_schedule_readiness.sql` |
| `20261019120000_prepare_daily_managed_catalog_scan.sql` | `20261130100000_prepare_daily_managed_catalog_scan.sql` |
| `20261019130000_prepare_storage_api_eventual_cleanup.sql` | `20261130110000_prepare_storage_api_eventual_cleanup.sql` |

### Exact local preparation exclusions

Keep these files locally, unstaged; do not delete or alter them:

```text
app/api/internal/file-lifecycle/route.ts
lib/files/lifecycle-server.ts
lib/files/lifecycle-server.test.mjs
supabase/migrations/20261016130000_prepare_protected_file_lifecycle.sql
supabase/tests/database/232_protected_file_lifecycle_preparation.test.sql
CP01_CP02_CP03A_FINAL_COMPLETION.md
cp03a_resume_216_220.py
cp03a_resume_216_220_v2.py
cp03a_resume_216_220_v3.py
supabase/operations/cp03a-manual-cleanup-verification/inspect_already_deleted_references.sql
supabase/operations/cp03a-manual-cleanup-verification/completion-integrity.json
```

The final-completion handoff and integrity record above are point-in-time historical
artifacts (including their pre-rename statements/hashes); this diagnosis is the
current release decision. The first-object SQL contains a real hosted target and
belongs to the separate controlled data-reconciliation activity, not deployment.

Also exclude these exact directory categories, retaining all accepted evidence:

- `node_modules/`, `node_modules_cp03a_original_junction_BACKUP/`, service virtual
  environments, all caches/build outputs, browser profiles and dependency links.
- `supabase/diagnostics/**` and all recovery backups, cold archives, SQL dumps,
  generated logs, local captures, raw CSVs and host-specific runtime metadata.
- `supabase/operations/**` EXCEPT the five explicitly allowlisted files above:
  this excludes sealed r2/r3/final-four/R4/recovery packages, consumed locks, source
  snapshots and embedded isolated Next applications. Their historical evidence is
  preserved locally and must be archived by the Human, not bulk-staged as source.
- `.env*` secret files, `.azure/`, `.vercel/`, `.aws/`, service credentials, raw
  bearer/auth logs and unrelated source from other worktrees. The selected tracked
  Validator `.env.example` contains placeholders, not credentials.

The root physical node_modules is ignored; the preserved backup junction is NOT.
Historical 47,302-untracked / 10,000-display-limit findings are point-in-time, not
fresh counts. This diagnosis deliberately did not traverse all dependency links.
Narrow optional ignore additions for the backup junction, isolated-app dependency/
build directories and browser profiles may be reviewed separately; no ignore rule
or cleanup was applied, and no tracked modification was hidden. An explicit
whitelist makes Git closure possible despite the large unrelated local inventory.

### Reproducibility and source integrity

A static local-import closure inspection found no relative TypeScript/JavaScript
module absent from HEAD plus the recommended staging set. The new Python writer
and preview modules are included with the modified gateway/API/Validator. Existing
tracked dependency locks, Dockerfiles and requirements supply the clean checkout;
no node_modules junction or evidence-folder source copy is required by production.
This is source-closure evidence, not a newly executed build or test run. Builds and
accepted checks are reused, not repeated. Historical one-shot native runners are
not clean-checkout runtime dependencies and must not be reused after renaming.

Reviewed existing-file staging-set SHA-256 (sorted path?content-SHA JSON, excluding this self-referential report): `516eee9dd15661eab60c029fa6247680fbb608a7e2d2be59065cd8463ab7619a`.

## E. Deployment readiness and sequence

### Current read-only deployment facts

- Live GitHub database-architecture: `0a9a935c2cab36bc40d763b91162cce37cb7c882`.
- Vercel project `swiftpress-staging`, team `team_kOOswuDKJonyHCa1Qg7IjHjC`,
  production deployment `dpl_AoEHaaCWfqgZDKrBp6JYAMvFQget` is READY at that same
  commit. This production target does not contain the dirty CP changes yet.
- Current Vercel environment metadata exposes the established Supabase URL/public
  key, service-role secret, Analyzer URL/shared secret, Validator URL/shared secret,
  and payment settings. No CP lifecycle/managed-writer/discovery/cleanup activation
  opt-in or upload-origin variable is listed; hidden production env count is zero.
  Names/presence were inspected, NOT secret values or equality/validity.
- Azure read-only query of `rg-swiftpress-staging`: Validator
  `ca-swiftpress-validator-stg--0000002` Running, image
  `swiftpressstgspkntz.azurecr.io/swiftpress-file-validator:db3ac5b`; Analyzer API
  `ca-swiftpress-afa-api-stg--0000004` Running. Interactive worker revision
  `ca-swiftpress-afa-int-stg--0000007` and general worker
  `ca-swiftpress-afa-gen-stg--0000006` are both **Stopped** despite minReplicas=1.
  All Analyzer resources reference image digest
  `sha256:8e61dd0026204c61878f0f5d5e0bfb927ea58b803323d038e270c45852565d6e`.
- Validator environment names include SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY,
  SWIFTPRESS_VALIDATOR_SHARED_SECRET and LIBREOFFICE_BINARY. Managed-writer enablement,
  tracking and allowed-origin settings are absent. Analyzer names include its
  Supabase credentials, AFA shared secret, engine version and worker tuning.
- Running/Succeeded management status is not HTTP/worker functionality proof.
  Earlier health timeouts were not repeated. Existing cloud images were not
  demonstrated to contain this uncommitted CP source. Separate reviewed, source-
  pinned images and coordinated rollout remain required. No Azure service changed.

The hosted Supabase 214-history baseline and Sequence 2/3 safety findings are
accepted. No fresh privileged hosted catalogue/grant export was available through
these read-only connectors. Actual post-MR function definitions, memberships,
Storage policies and installer authority therefore require the integration owner's
existing deployment preflight; local r3 is not asserted identical to hosted.
Vercel/Azure service-secret values, URL equality, CORS/ingress/file-size limits and
current installed LibreOffice availability were not revalidated here. These are
configuration/deployment dependencies, not newly failing CP feature tests.

### Dependency-safe controlled rollout

1. Finalize and approve the effective Developer 2 MR03?MR07 source/SQL lineage,
   successor versions and protected function/Realtime prerequisites; integrate and
   deploy that package in its own approved order. Do not blindly merge old collision
   versions. CP retains its approved November range.
2. Apply ONLY the eleven reviewed CP migrations in order after that predecessor.
   CP-02 intentionally updates all existing branch hours and the default to
   Mon?Sat 06:00?19:00, Sunday closed. The three hosted branches are approved;
   this is not an unresolved business requirement. Its branch lock and trigger/
   function guards may fail closed on a changed predecessor; never bypass them.
   CP-03A creates restricted ledgers/RPCs and installs disabled. No HTTP Storage
   request, cron activation or physical removal occurs merely by applying them.
3. Roll out the source-pinned Azure Analyzer/Validator images and required process
   roles. Restore functioning interactive/general Analyzer consumers under separate
   operator authority; current Stopped status blocks an unconditional coordinated
   Analyzer release. Preserve canonical-artifact, analysis and shared-secret contracts.
   Keep optional managed-writer settings OFF until database contracts exist.
4. Deploy the compatible Vercel source at the approved release commit with destructive
   cleanup OFF. Missing optional contracts retain only the explicit accepted fallback;
   present malformed/permission errors fail closed. Existing legacy paths remain
   available while managed flags are disabled. Do not enable a new browser upload
   route before its real Validator PUT endpoint and CORS configuration are ready.
5. Enable only the separately approved managed/lifecycle capability after its paired
   database and Validator/Vercel configuration, then perform Human usability QA.
   Browser bytes go directly to the Validator; no Vercel whole-file buffering or
   service credentials in the browser are required.
6. Optionally authorize non-deleting maintenance/discovery separately after SQL,
   private-bucket access, Vault and inactive-job provisioning. A generic existing
   coordinator serves the scan; no extra worker is needed. Maintenance is not a
   zero-write dry run: lifecycle coordination can expire/sanitize sessions, close
   unused capabilities and append observations. Keep eligibility and deletion OFF.
7. Automatic physical cleanup activation is a separate, currently unqualified step.
   Do not activate it as part of Git closure, migration installation or app rollout.

The proposed SQL?Azure?Vercel sequence is safe only with optional flags/gates OFF
and current compatible legacy behavior preserved. The source also permits a
compatible dormant application-first rollout, but managed admission requires its
SQL RPCs and live writer before activation. No mandatory reverse-order activation
is inferred from merely having deployed a route.

### Required configuration / OFF-by-default controls

Vercel/application managed capability:
`SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED`,
`SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED`,
`SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED`, and HTTPS
`SWIFTPRESS_DRAFT_UPLOAD_ORIGIN`. The Registered layout rejects exclusive enablement
without lifecycle enablement. Existing service URLs/shared secrets must match the
intended hosted Supabase and Azure services; do not mix r3 or b72f credentials.

Validator: existing SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY,
SWIFTPRESS_VALIDATOR_SHARED_SECRET, LIBREOFFICE_BINARY; optional exclusive/tracking
flags plus `SWIFTPRESS_DRAFT_UPLOAD_ORIGINS` as exact allowed HTTPS origins. CORS
allows the managed PUT/Authorization/Content-Type contract; service tickets do not
convey Storage credentials. Production needs the pinned dependencies, writable
bounded temporary disk and real LibreOffice for DOCX conversion.

Analyzer: SUPABASE_URL/service key, AFA shared secret, engine version, HTTP service
and the appropriate interactive/general consumer processes. Dependency versions
and baseline Docker build source remain tracked; a READY frontend cannot substitute
for stopped queue consumers.

Discovery/cleanup opt-ins: `SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED`,
`SWIFTPRESS_ABANDONED_DRAFT_DAILY_SCAN_ENABLED`,
`SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED`,
`SWIFTPRESS_ABANDONED_DRAFT_EVENTUAL_CLEANUP_ENABLED`, plus a strong server-only
`SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_SECRET`. Keep these absent/false until separately
authorized. Keep legacy `SWIFTPRESS_FILE_LIFECYCLE_ENABLED` OFF as well; its original
SQL preparation is explicitly excluded.

Database coordinator gates currently have accepted FALSE preservation evidence:
lifecycle_enabled, writer_boundary_enabled, identity_mapping_ready,
eligibility_enabled, deletion_enabled, schedule_enabled, writer_model_accepted.
No gate was changed/retested in this diagnosis. Future discovery can be considered
with lifecycle/schedule authorization while destructive gates remain FALSE; it
still requires reviewed session-maintenance effects. New operational cleanup would
need explicit eligibility/deletion authority and is NOT currently approved.

Scheduler: pg_cron + pg_net + Vault and the protected HTTPS coordinator endpoint,
with Vault names `cp03a_coordinator_endpoint` / `cp03a_coordinator_secret`. The
operator script creates one INACTIVE 15-minute job only when explicitly executed.
The database 24-hour scan-start guard supplies daily cadence. No migration, route
or Git commit automatically installs/activates the job.

### What cannot be tested here

**CANNOT BE TESTED:** unrestricted automatic deletion/finality or the entire
coordinator?retirement?provider removal?backend absence/reappearance lifecycle.
No exact-object DELETE/fixture/gate execution is authorized here; hosted Storage
backend inventory and an atomic backend-wide writer/compare-and-delete guarantee
are not demonstrated. Local rollback SQL and nineteen manual removals do not fill
that gap. Unknown, legacy Registered, uncertain and replacement cohorts remain
protected. No new large native batch or environment is requested.

Pending browser usability belongs to Human QA. Current cloud endpoint health,
secret equality and financial-provider settlement are not established by this
source diagnosis; none is mislabeled a native PASS.

## F. Final decisions

**1. CP_PACKAGES_READY_FOR_GIT_CLOSURE: YES** ? for the exact selective scope above,
including documented dormant/partial cleanup support. Accepted implementation
source is preserved, November SQL integrity is 11/11, and no unresolved local
import dependency or newly confirmed critical source defect prevents that commit.
Architecture/Human authorization, literal-path staging and review of the actual
index remain required; this diagnosis performs none of them. Git closure does not
need automatic cleanup activation or resolution of upstream deployment lineage.

**2. CP_PACKAGES_READY_FOR_DEPLOYMENT: CONDITIONAL** ? Developer 2's effective SQL
lineage/version allocation and protected prerequisites must be finalized; install
only the eleven CP migrations; deploy compatible Azure/Vercel artifacts and
configuration; functioning Analyzer consumers must replace the current Stopped
state. Unrelated completed features may deploy with physical cleanup disabled.
This is not an unconditional production deployment approval.

**3. CP03A_MANAGED_LIFECYCLE_READY: CONDITIONAL** ? implementation and eleven native
passes support the intended path, but activation depends on the hosted SQL,
matching live Validator/CORS/origin/credentials, paired flags/gates and Human QA.
This decision is independent of unavailable physical-deletion finality.

**4. CP03A_AUTOMATIC_DELETION_READY: NO** ? legacy/uncertain/replacement cohorts,
provider path-delete races and missing complete provider-backed lifecycle evidence
prevent unrestricted activation. Keep the executor and destructive gates OFF.

Only this diagnosis document was created. No source, SQL, environment setting,
accepted test/evidence, recovery lock, database/Storage object, cloud service or
Git index was changed. No accepted suite, migration replay, browser QA or native
upload/delete qualification ran. Stop after Architecture handoff.
