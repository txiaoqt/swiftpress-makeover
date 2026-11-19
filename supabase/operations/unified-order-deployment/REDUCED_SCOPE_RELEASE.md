# Reduced-scope release safety decision —20 November2026

**Application compatibility supported; operational retention exception and execution approval REQUIRED. Not an unconditional production GO.** The owner authorized evaluation of a release with physical Photo cleanup disabled. That evaluation is not permission to change live controls, defer unrelated retention indefinitely or reopen customer access.

## Proven boundaries

The original67 paths/1382 source hashes, eight migrations and Photo implementation remain unchanged. The exact-version deletion adapter still rejects1.96.4. Hosted QA supplied10 genuine API prerequisite passes, not full writer or backing-S3 erasure qualification. No allowlist or security bypass is proposed.

Uploads use `services/file-validator/app/exclusive_writer.py` (single admitted immutable path, one upload, exact response identity) and protected writer-boundary/identity-mapping admission. `assert_upload_open` checks those writer controls, actor/draft/branch/deadline/finality and parent locks; it does not require cleanup deletion to be enabled. Logical Photo removal invalidates quotation atomically and retains identity/audit evidence; replacement counts active files and allocates a distinct sequence/attempt. It does not wait for physical removal. Prior genuine Registered/Guest A→removal→B validation/quotation/reload evidence proves these transitions while A still awaited the later cleaner stage. Reuse the accepted integrated317 evidence; do not rerun its browser campaign.

Four new focused tests execute the actual server coordinator in a VM with mocked external ports. They prove: deletion OFF preserves both maintenance paths even if DB ready=true; subordinate flags cannot override the master OFF gate (all eight combinations); retention-only maintenance still works; a full maintenance freeze makes no client/network request. Forbidden deletion/provider/claim paths throw. These are client-coordination tests, not real hosted transactional acceptance. Test file: `reduced-scope.test.mjs`; actual4/4 log in deployment-first-20261120/reduced-scope-tests.log. The initial sandbox worker spawn EPERM was resolved through normal execution approval; no test was skipped or weakened.

## Important limitation: controls are shared

`SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED` is the application deletion master. Both retention and eventual/historical deletion depend on it. `swiftpress_file_retention.control.deletion_enabled` and `swiftpress_abandoned_drafts.coordinator.deletion_enabled` independently gate protected claims/dispatch. Turning these OFF affects all their cohorts, not only Photo. Keep lifecycle/eligibility, writer acceptance/boundary/identity mapping and maintenance enabled outside the cutover freeze. Do not disable or fabricate writer qualification.

Current read-only production snapshot:191 order-files catalog objects,391763258 catalog bytes, zero unknown-size objects, private bucket; retention states ready5/review260/scheduled28/operationally_absent26. This is catalog inventory, NOT measured backing-S3 use or free quota. Source specification23.4/23.5 requires Registered deletion30 days after Completion and Guest deletion at Completion/72-hour fallback. A pause delays these physical obligations; claiming unchanged retention compliance would be false. Owner must explicitly accept a bounded all-cohort physical-deletion deferral, or the reduced-scope path remains NO-GO.

No unlimited or permanent retention exception is proposed. Suggested approval boundary: operator-only maintenance/deployed QA, at most24 hours before an explicit review; customer traffic stays closed pending separate reopening approval. Before accepting uploads the operator must verify actual provider quota/headroom and agree a finite synthetic-upload budget. Record catalog/backing-store usage at start and at least hourly; stop new QA writes if budget/headroom is unknown or exhausted. Preserve all original bytes, private access, immutable object/version/path history and existing uncertainty quarantine. Do not delete to free space, recycle old paths or mark missing objects final. Expiration/eligibility maintenance must continue after cutover so a deletion pause never extends draft or payment authority.

## Exact proposed controls — NOT APPLIED

| Control | Current observed | During full maintenance | After operator smoke, limited reduced-scope QA |
|---|---|---|---|
| Vercel/direct API/upload/worker ingress | Existing live services | Closed/drained using verified operator barrier | Operator-only synthetic access |
| Cron swiftpress-cp03a-coordinator job1 | Active, */15 * * * * | Inactive; no competing invocation | Resume only maintenance under the explicit approval below |
| DB coordinator schedule_enabled | true | false | true for maintenance-only coordination |
| DB coordinator deletion_enabled | true | false | false |
| DB retention deletion_enabled | true | false | false |
| DB lifecycle/eligibility/writer model/boundary/mapping | true | Preserve genuine acceptance; drain executing writes | Preserve true; do not copy/forge acceptance |
| DB retention maintenance_enabled | true | Preserve state; ingress/schedule drained | true |
| App SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED | Present on production | false in new release environment | false |
| App SWIFTPRESS_FILE_RETENTION_CLEANUP_ENABLED | Present on production | false | false |
| App SWIFTPRESS_ABANDONED_DRAFT_EVENTUAL_CLEANUP_ENABLED | Present on production | false | false |
| App SWIFTPRESS_HISTORICAL_QA_CLEANUP_ENABLED | Present on production | false | false |
| App both MAINTENANCE_ENABLED flags | Present on production | No execution while fully frozen | true; preserve existing bounded limits/authentication |
| Physical S3 erasure / customer reopening | Not established here | Not authorized | Not authorized |

The env metadata read did not decrypt/print sensitive production settings. Re-read actual non-secret boolean values under cutover preflight and stop on drift. Do not set broad deletion flags ON later as an implicit rollback. Full-checkpoint recovery restores the matched baseline set only under the accepted recovery procedure.

## Consolidated execution approval must identify

1. Exact frozen candidate plus preparation manifest and the resulting reviewed Git commit; permission to stage/commit ONLY those files, then the exact protected push/integration route. Keep production-connected auto-deployment contained until DB/maintenance readiness. No Git write has occurred.
2. Production targets Vercel swiftpress-staging/prj_caQG9ZChE032aPXhwqA5CFz6Q2YZ and Supabase ybsxpfqkniikufbxotup; maintenance window/operator and direct-write/capability drain including workers/cleaner/cron. Preserve genuine payment callbacks and reconciliation.
3. Explicit bounded all-cohort physical-retention deferral and the precise control changes above. Approving Photo cleanup OFF alone is insufficient to approve unrelated retention delays. Operator supplies quota/headroom, finite QA budget and monitoring/stop responsibility before writes.
4. Fresh complete DB/roles/data/security/settings/history checkpoint AND separately restorable Storage bytes/mappings/config/secret recovery references, with an independent restore verification. Operator must supply a supported production recovery/backup access method. Neither PITR nor DB dump alone restores Storage bytes. Failure prevents migration/deployment.
5. The exact guarded CRLF prerequisite, then eight unchanged migrations183000/184000/185000/190000/191000/191100/192000/193100 through pinned CLI2.116.0 to317; no manual history changes. Stop/recover on unknown drift or SQL/history mismatch.
6. Exact reviewed application deployed behind maintenance only after DB and dependency checks, using production binding and cleanup-OFF environment. The local build passed but is not an approved runtime-secret/deployment artifact. No old-app/new-DB mixed traffic.
7. Operator smoke and deployed synthetic QA before any owner reopening decision. Required critical checks include Registered/Guest upload→validation→quote→remove→replacement→fresh quote, stale Proceed/other-tab safety and busy409/retry, plus maintenance still expiring ineligible drafts. Full deployed QA uses genuine available integrations, no fake payment/analyzer acceptance. Keep cleanup OFF and customer access closed on any critical failure.

## Decision

Software deletion isolation is demonstrated by source,4 focused tests and reused actual lifecycle evidence. Existing retention timing and capacity are NOT automatically satisfied by turning deletion OFF. **Do not execute a reduced-scope production cutover without the explicit exception, complete recovery prerequisites and consolidated operational approval.** If the owner requires physical retention deadlines to remain unchanged, this path is blocked until genuine1.96.4/S3 qualification becomes available.
