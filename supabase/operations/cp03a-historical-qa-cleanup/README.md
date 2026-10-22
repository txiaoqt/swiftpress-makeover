# CP-03A bounded historical QA cleanup ? Human-only operation

Local proposal for Architecture review. Installing this policy does not activate it.
It implements the October 22 Human acceptance of residual legacy writer risk for
explicitly reviewed disposable QA data. It supplies operational API absence,
never permanent writer finality or independent physical backend-erasure proof.

The existing coordinator and daily flat Storage scanner remain the sole worker.
The scanner retains its 24-hour cycle, nested discovery, bounded pages, timeout,
backoff and durable cursor. Its existing history feeds a small observation trigger;
observations never authorize a DELETE. No scheduler or new scanning loop is added.

## Supported categories and exclusions

A Human must designate each exact file as disposable QA. The policy supports
terminated, sanitized Guest temporary drafts after the existing 24-hour/later
explicit retention deadline, and expired Registered drafts only with an existing
authoritative CP-03A abandoned-session record. A date or expired token does not
create that record. Original and any preview are separate exact identities.
Registered files without that abandonment record remain excluded.

All order-linked files (including completed orders), any payment, locked or
non-draft/non-expired submissions, shared paths, queued/processing analysis,
pending validation, live participants, known admitted writers, uncertain managed
writers, and an existing managed cleanup queue entry prevent authorization or
dispatch. Legacy provider uncertainty is expressly retained and risk accepted;
it is never turned into a resolved writer, managed orphan or physical-finality
receipt. Unknown objects without authoritative file/lifecycle mappings are excluded.

Approval creates immutable per-file path tombstones and per-generation manifests
with SHA-256 digests. New DB references, lifecycle transitions, analyses and writer
admissions for a retired submission/path are rejected under existing submission
and sorted-path locks. This is intentional for selected abandoned QA only.

## Release and maintenance procedure

1. Obtain Architecture approval of this source delta and additive migration
   20261130130000. Preserve the frozen commit and all eleven original hashes,
   plus the prior 20261130120000 managed correction. Human Git closure must name
   the new reviewed delta; earlier frozen verification does not cover it.
2. Close the existing release recovery and installation/security checkpoints in
   phase2-release-preparation-20261022. A disabled PITR setting/empty backup list
   is not recovery evidence. A DB backup does not restore deleted Storage bytes:
   obtain a separate recoverable copy of the explicitly selected QA objects and
   verify identity/size/checksum, or obtain an explicit Human disposition of their
   irreversible disposal. Do not interpret this runbook as that approval.
3. Deploy the compatible application with every deletion, managed-upload,
   maintenance and scheduling flag disabled. Human verifies CP-01 Azure pinned
   images/configuration and any separately authorized worker restoration using
   the existing Azure/Vercel release plan; no service source changes are required.
4. Human applies only the reviewed pending migration allowlist, in dependency
   order: existing production prerequisites, original CP 010000 through 110000,
   managed operational 120000, then historical QA 130000. Never replay already
   applied history or use the passwordless CLI role-initialization workaround.
   The installer must be direct postgres, preserve owner memberships, and have
   the real authority required to add the narrow provider-table SELECT policy.
   Stop on owner/privilege failure; do not grant broad Storage write privileges.
5. Run POSTFLIGHT-READONLY.sql. Confirm nine private tables with dedicated owner,
   FORCE RLS, no direct browser/service table privileges, narrow service RPCs,
   no browser RPC access, Human-only approval/activation and seven gates FALSE.
   Confirm the historical policy is disabled and no unexpected claims exist.
6. Re-run the evidence folder's CANDIDATES-READONLY.sql and privately inspect the
   exact manifest. The current proposal has 15 Guest originals, no previews;
   every object must still pass installed checks and authenticated Storage info.
   A changed/missing object is a fresh review, never path-only fallback.
7. Human establishes maintenance across ALL admission entry points: block new
   Registered/Guest app upload and validation requests at the actual trusted
   ingress, including alternate/preview origins; verify denied test requests.
   Drain known Validator HTTP/background processing and Analyzer jobs; suspend
   new producers/consumers only under separately authorized operational controls.
   Inspect active leases, analysis/validation states, DB admissions and service
   logs. Record concrete request/job identifiers and observed drain evidence.
   DB tombstones close new admissions/references for reviewed submissions; they
   do not revoke previously issued Storage tokens or stop a provider stream.
8. Do not use elapsed time, session/JWT expiry, client abort, empty job queues or
   repeated 404s as provider closure. Supabase's documented signed-upload URL
   lifetime is not a running-operation cancellation mechanism. Prior pinned
   provider-source/isolated evidence shows late writes can survive app/session
   closure. If maintenance/draining cannot be evidenced, stop. If known work is
   drained but provider work remains unobservable, Human must explicitly accept
   that precise residual risk for these QA objects in the checkpoint.
9. Direct Human postgres creates one checkpoint, expiring within at most one hour:

~~~sql
SELECT public.prepare_historical_qa_checkpoint(
 'ACTUAL Human maintenance decision reference',
 jsonb_build_object('qa_only',true,'admissions_paused',true,
  'known_operations_drained',true,
  'unobservable_provider_writers_risk_accepted',true,
  'maintenance_evidence','ACTUAL ingress denial and per-service drain evidence'),
 clock_timestamp()+interval '30 minutes');
~~~

   These are attestations requiring actual evidence, not a discovery of provider
   finality. No checkpoint was created in hosted Supabase by this implementation.
10. Human reviews the exact JSON manifest and its hash, then uses the evidence
    folder's HUMAN-REVIEW-MANIFEST.sql with checkpoint_id and qa_review_reference
    psql variables. It authorizes all 15 atomically but does not activate or delete.
    Any current protection/identity mismatch rolls back that approval transaction.
    Approvals are limited to 40 object generations per checkpoint and two lifetime
    authorizations per logical path. Same ID/version cannot be reauthorized.
11. A separate Human activation decision calls:

~~~sql
SELECT public.activate_historical_qa_cleanup(
 'ACTUAL checkpoint UUID','ACTUAL activation decision reference',true);
~~~

    Then, under separately approved hosted configuration authority, enable only
    SWIFTPRESS_ABANDONED_DRAFT_CLEANUP_ENABLED,
    SWIFTPRESS_ABANDONED_DRAFT_MAINTENANCE_ENABLED and
    SWIFTPRESS_HISTORICAL_QA_CLEANUP_ENABLED for this supervised window.
    Keep managed/eventual deletion, managed writer/upload and scheduling flags
    off. Keep the seven managed coordinator gates false for this supervised
    historical-only operation. The daily scanner is preserved; starting its
    existing lifecycle/maintenance discovery separately requires Human approval,
    with deletion/scheduling/writer/model gates still disabled.
12. Invoke POST /api/internal/abandoned-drafts once, with no query string and
    an empty body or {}. Use the existing Bearer cleanup secret (at least 32
    characters) through the approved private operator channel; never log it.
    Preserve its existing enabled/authentication controls. It handles at most
    ONE authorized object, with the existing total budget, per-request 5-second
    timeout and one independent bounded recorder. Inspect POSTFLIGHT after each
    invocation before explicitly authorizing the next call; do not automate a
    retry loop or enable CRON. Prefer one file at a time; cap a supervised batch
    at five files, never more than 40 authorized objects in a checkpoint.
13. The executor qualifies private order-files and exact Storage v1.80.2, checks
    fresh info identity/size, then calls a fresh protected SQL dispatch. Dispatch
    durably consumes its only DELETE slot before external I/O. The shared
    transport uses an official versionId-targeted request, records the exact
    provider acknowledgement, and independently requires authorized NoSuchKey
    info absence. Unknown versions, denial, timeout, replacement or ambiguous
    evidence stop without path-only deletion or another DELETE.
14. SQL records immutable service-attested operational evidence. It independently
    rechecks protections/current catalog absence and completes only the separate
    historical operational ledger when every required original/preview has an
    accepted latest-generation absence. It does NOT set order_files.deleted_at,
    rewrite canonical identities, resolve writers, complete the managed finality
    queue, or claim physical erasure. Partial deletion remains incomplete.
15. On rejection/mismatch/uncertainty, stop the batch. On crash/lost response, do
    not repeat DELETE, even if it may not have been sent. Disable the policy,
    stop the known executor, retain its response/logs and inspect exact identity.
    Direct Human may close the unresolved claim for review only:

~~~sql
SELECT public.activate_historical_qa_cleanup(NULL,'ACTUAL stop decision reference',false);
SELECT public.review_historical_qa_claim('ACTUAL authorization UUID',
 'ACTUAL crash investigation and stopped-executor evidence');
~~~

    A checkpoint cannot be extended. Unused authorizations left under an expired
    checkpoint are also fail-closed; there is no same-generation renewal RPC.
    Escalate their disposition instead of rewriting immutable authorizations.
    Approve small batches just before execution to avoid this boundary.
    Only identical evidence recording may be retried without another DELETE.
    A newly observed ID/version requires a new manifest, fresh protection checks,
    a current maintenance checkpoint and separate Human decision. The second
    generation is the last permitted one; a third is blocked for Human review.
    A scanner observation cannot grant either generation. Old absence is a
    historical observation and is not current/permanent absence after reappearance.
16. Finish by disabling the historical policy and all three runtime flags,
    confirming no unresolved claims, checking no protected objects changed,
    reconciling bytes/provider usage and restoring ingress/services only under
    Human operational authority. Preserve evidence and monitor the existing
    daily scan for reappearance; never reactivate deletion from that observation.

## Recovery and failure gates

Version-targeting protects a concurrently replaced generation from the old
DELETE. It does not prove that no later writer can republish a path. There is no
automatic retry after an ambiguous response and no lease stealing. Database
finalization failure leaves the consumed authorization for Human review; physical
recovery must use the previously verified object copy, not a metadata-only DB
restore. Do not roll application code back into an active cleanup window: first
disable policy/flags, stop/drain the executor, preserve the ledger and retain
additive tombstones/migrations. Never delete a migration ledger entry or drop
these tables to retry. Other Azure/recovery/role/MR-05 prerequisites remain the
existing release's Human-controlled gates.

References: [Supabase version-targeted remove](https://supabase.com/docs/reference/javascript/file-buckets-remove),
[signed upload URLs](https://supabase.com/docs/reference/python/storage-from-createsigneduploadurl),
[Storage schema limitations](https://supabase.com/docs/guides/storage/schema/design).
Pinned provider behavior and original isolated tests remain in
phase2-cp03a-deletion-review-20261022 and phase2-historical-compatibility-review-20261022.
