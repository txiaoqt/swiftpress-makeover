# Deployment-first execution package

Preparation only. Separate owner execution authorization is required for Git writes, hosted changes, provider tests that create/delete objects, promotion or deployment. Original-local-QA rollout is not a production prerequisite and must not be resumed by these instructions.

## Immutable inputs and Git integration

Use `release-manifest.json`: the original67 file paths/hashes are the frozen feature delta from baseline `a9c1c9a5c45431108cd25a6f7a0693f5df1d63c2`. Preserve those bytes, including all eight migrations. Additional release-preparation files are listed separately. Do not include ignored node_modules/.cache evidence, private credentials, .next, Docker volumes or environment files in Git.

Fresh GitHub and Vercel metadata still identify database-architecture at that baseline. The Vercel project is **swiftpress-staging** / `prj_caQG9ZChE032aPXhwqA5CFz6Q2YZ`, production target in team `team_kOOswuDKJonyHCa1Qg7IjHjC`; its name does not make this a disposable environment. Hosted backend is `ybsxpfqkniikufbxotup`.

Suggested integration title: `Unify ordering and preserve authoritative Photo replacement lifecycle`.

Suggested description: Registered, Guest and Manual ordering share the approved continuous workflow. Photo replacement invalidates prior authority, preserves immutable upload generations, and requires fresh protected pricing. Guest admission conflicts return a safe retry state. Includes unchanged guarded database migrations and an independently tested exact predecessor compatibility prerequisite. Integrated local acceptance is preserved; hosted provider qualification and separately authorized production execution remain gates.

Before future staging, compare every candidate file to the manifest, inspect the complete diff including untracked files, confirm the target branch has not advanced, and separately authorize the precise Git operation. A push to a Vercel-connected branch can trigger deployment; do not push/merge as a preparation step. Build a new production-configured artifact from the eventual reviewed commit. Neither the original-QA .next build58381 nor integrated58521 artifacts are deployment artifacts.

## Resolve184000/185000 without editing history

`01_exact_predecessor_line_endings.sql` is an operational prerequisite, deliberately outside `supabase/migrations`. Execute it only under the separately authorized production maintenance/checkpoint described in the root handoff, before the unchanged eight-migration tail. It does not insert migration-history records or claim to be an applied migration.

It accepts only four observed exact raw hashes or their already-exact approved LF predecessors, plus exact owners/ACLs/security attributes. It converts only CRLF to LF in the installed definitions. All four resulting hashes must equal the original184000/185000 guards. Unknown bodies, grants, owners or unsafe private roles fail closed. The existing temporary installer role pattern is fully revoked before commit. It checks function metadata, memberships, schema/table/column ACLs, RLS policies and triggers for equality. No permanent privilege or security change is authorized.

Record the prerequisite's SHA256, preimage definitions/catalog, actual execution transcript and postcondition fingerprints as operational evidence. Then use pinned standard Supabase CLI2.116.0 for the eight genuine migration executions, yielding317 unique records if starting at309. Do not add fake prerequisite history, use migration repair, change the old SQL or skip failing guards. A crash after prerequisite commit but before migrations is a detectable representation-only checkpoint: re-read exact fingerprints/history and stop for the authorized recovery decision. A committed-SQL/missing-history gap requires complete verified checkpoint restore/replay; no backfill or blind retry.

The catalog fixture proves exact hash conversion, negative installer/body/ACL rejection, transaction rollback and metadata preservation. It is not a full309 production-schema replay or an application regression campaign. Local integrated317 evidence remains the functional source. For any hosted drift outside these exact preimages, stop and revise the package before execution.

## Hosted Storage gate — actual1.96.4

One read-only authenticated GET returned200, body `1.96.4`, content-length6. Hosted schema is80. The existing adapter explicitly supports1.80.2/1.84.25/1.89.13; it must continue to reject1.96.4 until qualified. No allowlist expansion is included here. Local1.84.25 filesystem erasure is not hosted S3 qualification.

Before execution, obtain an authorized non-customer qualification scope on the exact provider build/backend, or genuine existing matching evidence. Required evidence: exact `{prefixes:[{path,versionId}]}` DELETE validation; wrong-version no-op preserving the replacement; exact object-ID/path/version/size response; actual managed generation/closure receipts; delayed/interrupted/lost-ACK/duplicate/concurrent/unauthorized behavior; and provider-specific deletion semantics. Test only separately authorized synthetic objects, never customer objects. A version string or source review alone is insufficient.

`storage.objects.version`, the API `versionId` field and an underlying S3 VersionId are different identifiers. Broad public S3-versioning documentation is not a substitute for the actual1.96.4 source/configuration: that source supports version-aware logic, while the hosted private order-files bucket currently has versioning DISABLED. The current application truthfully records `physical_erasure:false`; acknowledged API deletion plus NoSuchKey is operational absence, not proof of backing-store byte erasure. Require a provider-supported mapping/attestation or separately authorized backing-store evidence to claim physical erasure. Never use direct catalog DELETE or replace exact-generation deletion with SDK path-only removal.

`STORAGE_1964_QUALIFICATION.md` binds the outstanding test to official source commit be93bf83a9876a44c85173af96636b769fcee49d and the actual schema80/bucket setting. Connected nonproduction project swiftpress-cp03a-writer-qa is INACTIVE. Resumption or supply of an active equivalent target requires owner/operator action; no cloud activation is implicit in this package.

Keep cleanup/deletion/scheduling disabled during the future release and until target-specific qualification and separate activation are approved. Existing hosted controls are currently ON; they have not been changed in this preparation. The operator must pause/drain actual jobs and capabilities explicitly rather than relying only on a new application's environment flags. Legacy unmanaged capabilities remain quarantined unless genuine finality is established.

References: [Supabase S3 compatibility](https://supabase.com/docs/guides/storage/s3/compatibility), [database backups exclude Storage bytes](https://supabase.com/docs/guides/platform/backups), [Storage API deletion](https://supabase.com/docs/guides/storage/management/delete-objects), [Vercel promotion](https://vercel.com/docs/deployments/promoting-a-deployment).
