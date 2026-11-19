# Storage1.96.4 — exact outstanding predeployment qualification

Status: **10 GENUINE HOSTED API PREREQUISITES PASS; COMPLETE WRITER/S3 QUALIFICATION REMAINS BLOCKED.** The owner authorized resumption and normal plan charges for `oiujzfliwrcuqlaoxnpv`; it is now ACTIVE_HEALTHY. No adapter allowlist, Photo implementation, production object or control was changed.

## Latest execution checkpoint —20 November2026

Actual GET on the resumed QA endpoint returned Storage1.96.4, HTTP200, content-length6 in982ms. Read-only catalog inspection found112 migration records (tail20261024114551), Storage schema81, private buckets with versioning DISABLED, a1MiB limit and application/octet-stream-only MIME restrictions. Production's observed schema is80 and its application ledger309. This QA project is suitable for isolated API prerequisite probes; it is not the current complete application/writer qualification environment.

The first synthetic PNG upload was rejected before object creation: HTTP400, embedded415 InvalidMimeType. A read-only catalog count confirmed zero objects under that attempted namespace. The preserved second probe used the existing permitted octet-stream MIME type, without changing any bucket setting, policy, grant or writer gate. Ten actual checks passed: exact provider version, private bucket, real immutable upload identity, non-upsert replay rejection, anonymous overwrite rejection, concurrent single winner, distinct replacement version, stale-version deletion preserving replacement, unchanged downloaded replacement bytes and exact-version operational deletion. The stale generation returned no deleted identity; the matching generation returned its exact identity and subsequent NoSuchKey. These are genuine API results, not mocks or Photo validation acceptance.

Evidence: `node_modules/.cache/unified-order-acceptance-20261115/deployment-first-20261120/qa-version-readonly.json`, `qa-provider-prerequisites.json` (initial failure), `qa-upload-rejection.json` (exact cause), and `qa-provider-prerequisites-v2.json` (10/10). The latter records all synthetic paths, requests, timings and immutable identities. One concurrent-winner synthetic object remains intentionally identified for follow-up; no customer object was touched. API credentials remain in ignored private files and are excluded from release manifests.

No managed-writer acceptance was copied or created. No delayed/lost-acknowledgement or backing-store failure was fabricated. Physical erasure remains unproven: the connection does not expose backing-S3 version mappings, deletion outcomes or controlled backend fault injection. Required next input is provider/operator evidence or supported access for those cases, plus an authorized application-equivalent writer/validator qualification target. The explicit owner request is pending. Resumption alone does not close these gates. A cleanup-disabled reduced-scope release needs explicit owner approval and a safety review; none is assumed here.

The older inactive-project statements below are historical pre-resumption findings and are superseded by this checkpoint.

## Established evidence

- Hosted project ybsxpfqkniikufbxotup reports Storage1.96.4 (authenticated read-only GET200, content-length6), Storage schema80; private order-files bucket has versioning_status DISABLED. Objects expose version, archived_at, is_delete_marker and is_versioned. This supersedes any blanket assumption that current provider schema has no versioning capability.
- Official tagv1.96.4 resolves to commit be93bf83a9876a44c85173af96636b769fcee49d. Its deleteObjects route accepts exact objects containing path and versionId. Its ObjectStorage.deleteObjects locks keys, selects exact version targets, performs RLS authorization probes, deletes metadata transactionally, then calls cleanupDeletedObjects.
- object-cleanup.ts calls physical backend deletion after metadata commit. If it fails, it schedules ObjectAdminDeleteBatch and can return after successful scheduling. Thus acknowledged API metadata deletion can precede physical deletion; source compatibility does not prove completion of physical cleanup.
- The frozen application refuses1.96.4 before claim/dispatch/DELETE, and the existing21-test run proves that fail-closed result. No adapter change is included in this package.
- Read-only connected-project inventory found a genuine existing QA project **swiftpress-cp03a-writer-qa / oiujzfliwrcuqlaoxnpv**, ap-southeast-1, currently **INACTIVE**. The active SwiftPress project is production. Neither project was resumed/reconfigured. No active provider-equivalent nonproduction endpoint is currently available through this connection.
- Local image inventory contains1.70.3,1.77.5,1.80.2,1.84.19,1.84.25, with no1.96.4 or S3 emulator image. Pulling a new filesystem-only container would not establish hosted-S3 equivalence. An emulator alone also cannot prove the hosted operator's backing-store lifecycle or erasure guarantees.

## Smallest resource/authorization request

Owner authorizes resumption/use of the existing INACTIVE QA project, or supplies a distinct active authorized QA project. Operator confirms exact1.96.4 build/digest, schema80, matching private bucket/versioning DISABLED, region/residency and relevant lifecycle/object-prefix settings. Supply QA-only Auth/service credentials through the approved secret store, a writer/validator bound ONLY to that backend, and access to provider cleanup-job outcomes/backing-store evidence (or a supported operator attestation). No production key, queue, customer object or acceptance receipt may be reused. Resuming the inactive hosted project is a separate control-plane action and was not done implicitly.

## Bounded genuine qualification, once target is available

1. Verify target identity/isolation, provider build, schema and private bucket settings; capture clean controls and exact source hashes. Keep general scheduling and deletion OFF.
2. Adapt the existing provider/writer qualification harness only to this owned target; do not start a competing cleanup implementation. Use new synthetic identities and real distinctA/B bytes. Bind actual managed generation, writer closure, object ID/path/version/size and registration/validation receipts.
3. Prove one-shot/replay rejection, concurrent ticket behavior, overwrite refusal, wrong token/account/branch and RLS rejection. Prove interrupted body/no-write, delayed completion and actual lost acknowledgement/uncertain quarantine. Do not manufacture receipts or mark uncertain writes final.
4. For controlled retired managedA, test exact-version DELETE. A stale version must remove nothing and preserve currentB. Record HTTP response identity and independently downloaded B bytes/version/hash. Deleting A must not affect B or reactivate retired attempts.
5. Inject a backing-store deletion failure in the isolated environment. Correlate metadata commit, actual backend failure, queued cleanup identity, retry and eventual backend outcome. Preserve the distinction between operational absence and physical erasure. Do not represent catalog404 or successful enqueue as erasure.
6. Obtain provider-supported evidence of the exact backing-object result, including delayed writes, multipart/retained versions and any lifecycle/replication/retention behavior. The application Storage version and backend S3 VersionId are not interchangeable. Never bypass the Storage service by SQL catalog deletion or path-only fallback.
7. If all API/authorization/finality cases pass, prepare the smallest reviewed1.96.4 adapter allowlist change with focused tests and real evidence. No source change is justified before that evidence. Formal writer acceptance must use the new target's evidence and existing acceptance process. Production control activation requires separate authorization and target verification.

Required output: environment/build fingerprint, real request and database receipts, A/B immutable identities, negative authorization results, stale-version preservation, actual backend failure/retry evidence, scoped fresh acceptance and precise physical-erasure limitations. Preserve legacy unmanaged quarantine. This is the necessary provider qualification subset, not a repeat of full Photo/UI or13-service acceptance.

## Sources and limitations

- [Tagged exact-delete route](https://github.com/supabase/storage/blob/be93bf83a9876a44c85173af96636b769fcee49d/src/http/routes/object/deleteObjects.ts)
- [Tagged version-aware object deletion](https://github.com/supabase/storage/blob/be93bf83a9876a44c85173af96636b769fcee49d/src/storage/object.ts)
- [Tagged post-commit backend cleanup/fallback](https://github.com/supabase/storage/blob/be93bf83a9876a44c85173af96636b769fcee49d/src/storage/object-cleanup.ts)
- [Tagged S3 backend](https://github.com/supabase/storage/blob/be93bf83a9876a44c85173af96636b769fcee49d/src/storage/backend/s3/adapter.ts)
- [Supabase backup limitations](https://supabase.com/docs/guides/platform/backups)

Public documentation's broad S3-versioning statement is not a substitute for the inspected1.96.4 source or actual bucket configuration. The exact hosted binary/backend identity and real deletion behavior still require provider-equivalent evidence. No production mutation, new cloud provisioning, payment operation, local-QA rollout or automatic activation occurred.
