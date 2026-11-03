# Storage 1.84.25 / low-usage correction — November 3, 2026

Architecture assessment: **BLOCKED for unconditional merge; targeted correction ready for Architecture review.** This is local implementation evidence, not Architecture approval or RELEASE READY. No Git writes, production Storage operations, live QA, hosted migrations, deployments, configuration changes or cleanup activation were performed.

## Verified baseline and scope

HEAD remains `59791fc8cad3000d087b81c273f60371c7f632fb` on `module-trusted-file-cleaner-retention`, the supplied `database-architecture` baseline. The index remains empty. The ZIP SHA-256 is `3be27af410073191ccb66876c08c2e6f3681d12d6c1762e0de41456828c87554`. All five patch preconditions matched the kit's normalized hashes; `git apply --check --ignore-space-change` succeeded before application. All five postconditions matched afterward. The kit's documents were reviewed as proposals; the Human's latest operational-absence and 15-minute instructions govern this correction.

The exact kit changes qualify only Storage `1.80.2` and `1.84.25`, retain version-pair deletion and strict response identity, remove the unhosted 160000 migration's one-minute schedule rewrite, update its cadence assertion/handoff, and add 14 operational compatibility tests. No applied migration was edited.

Additional changes required by the Human's limits and isolation requirements are separately reviewable: production limit parsing defaults/caps at one file, one object and 30,000 ms; invalid saved limits visibly fail closed; the coordinator reserves its final five seconds for a recorder bounded by the same overall deadline; the route declares a matching 30-second platform maximum; retention maintenance prevents legacy EVENTUAL dispatch. New low-usage tests exercise those behaviors. The unsupported-version test now accepts the expressly qualified 1.84.25 while rejecting future versions. Historical-only test mocks were completed without changing assertions. A provider harness runs the actual adapter/executor with the actual Supabase SDK against isolated tagged Storage fixtures.

The correction changes no payment, order, grant, owner, policy or RLS implementation. Its only SQL delta relative to the frozen integration candidate removes `cron.alter_job` cadence code from the not-yet-hosted 160000 migration. The remaining seven migration sources are byte-for-byte preserved. The larger original integration candidate already contains separately reviewed ordering/payment compatibility work; that work was neither restarted nor reinterpreted here.

## Storage safety and repeated-error mechanisms

Exact upstream provenance remains the separately preserved qualification evidence: 1.80.2 commit `db42280506a07a165376219b2d6ac7bc92ccdfcc`; 1.84.25 commit `3a88e1f74b7082d83a456449806a222e3e6c3bfa`, image digest `sha256:7cc78da6ce01cc0c9af21e1196d2e2b28d145ab9e5b8200733215d1744b31647`. See the [tagged delete route](https://github.com/supabase/storage/blob/3a88e1f74b7082d83a456449806a222e3e6c3bfa/src/http/routes/object/deleteObjects.ts), [object orchestration](https://github.com/supabase/storage/blob/3a88e1f74b7082d83a456449806a222e3e6c3bfa/src/storage/object.ts#L551), [PostgreSQL implementation](https://github.com/supabase/storage/blob/3a88e1f74b7082d83a456449806a222e3e6c3bfa/src/storage/database/pg.ts#L1814) and [S3 adapter](https://github.com/supabase/storage/blob/3a88e1f74b7082d83a456449806a222e3e6c3bfa/src/storage/backend/s3/adapter.ts#L486).

Both providers accept `{path, versionId}`. Tagged 1.84.25 locks keys/rows, probes caller deletion authorization, and deletes only matching generations. The response must match the claimed object id, private bucket, path, version and size. Independent authenticated `NoSuchKey` is additionally required. Replacement, changed identity, archived-version promotion, permission denial and ambiguous responses never qualify through a path-only fallback. Database eligibility, writer finality, payment protection and one-shot dispatch remain authoritative.

The Human now accepts **operational absence only**. Successful S3 bulk requests can contain per-key errors or omit acknowledgements while Storage commits catalog deletion. Exact acknowledgement plus catalog `NoSuchKey` can therefore coexist with retained backing bytes. The new actual-adapter test reproduces and labels that outcome `physical_erasure:false`. Storage's internal generation is not native S3 VersionId; backing-bucket versioning can retain older bytes/delete markers. No confirmed physical erasure or storage-cost recovery is claimed. The earlier qualification report's stronger physical-erasure blocker is historical under this amended standard, and is preserved unchanged.

An ambiguous/lost response remains durable review work, never immediate application DELETE replay. The upstream SDK's lost-response case made three backend attempts, all scoped to the same internal generation; application one-shot deletion does not disable provider-internal retries. Lease/result-recording failures remain unavailable/recovery work. Repeated scheduled 503s can result from invalid saved limits (e.g. file limit 5), unsupported/malformed version qualification, absent/denied database contracts, expired dispatch authority or failed durable observation. They are not converted to idle/success. The existing 15-minute schedule bounds recurring invocation frequency; no one-minute or duplicate job is introduced. A full bucket discovery page is distinct from a one-object deletion limit; this correction does not promise zero egress, zero errors or a monetary ceiling.

## Executed validation

| Check | Exact result |
| --- | --- |
| Relevant application regression | 208 passed, 0 failed, 0 skipped |
| Focused application subset (overlaps above) | 108 passed, 0 failed, 0 skipped |
| Database-backed legacy worker, separate isolated clone | 4 passed, 0 failed, 0 skipped; deterministic Storage double |
| Actual adapter + actual SDK + tagged providers | 3/3 passed: 1.80.2 file, 1.84.25 file, 1.84.25 S3 per-key-error fixture; DB eligibility mocked, not an end-to-end hosted test |
| Real concurrent signed-upload/replacement races | 2/2 passed, one for each supported version |
| S3 fault characterization | 3/3 reproduced: per-key denial, omitted ack, lost response/HTTP 500 uncertainty; old `qualified:false` denotes physical-erasure standard |
| Permanent database suites 216,239,256–266 | Initial run: 404 assertions passed in 12 suites; 257 failed during eight-second fixture setup, before assertions. Unchanged serial rerun: 257 passed 49/49. Combined passing coverage: 453 assertions; original failed run retained |
| Real database concurrency | 259 payment lock PASS; 260 payment/deadline setup PASS and creation/cleanup PASS; 264 cancellation/upload/payment PASS; no provider deletion |
| TypeScript | `tsc --noEmit --incremental false`: exit 0 |
| Final scoped ESLint | Ten changed source/test paths: exit 0 |
| Analyzer full suite | 477 passed, 2 failed, 1 skipped (480 collected) |
| Analyzer baseline reproduction | Both failures reproduced against exact HEAD source: static gateway RPC-string parser; customer UI scan includes staff `setUncertain` identifiers |
| Analyzer skipped simulation, supplementary run | 1/1 passed after exporting exact HEAD worker for its required before/after input; seeded virtual-time simulation, not live usage measurement |
| Whitespace | CRLF-aware `git -c core.whitespace=cr-at-eol diff --check`: exit 0; default check reports existing CRLF blob conventions as trailing CRs |
| Fresh predecessor replay | All 281 recorded predecessor sources passed in a fresh network-none fixture |
| Fresh eight-migration replay | 160000,161000,162000,163000,164000 passed; 165000 BLOCKED; 165100/165200 not attempted in this fresh chain |
| Preserved-reference installation | Immutable 165000/165100/165200 passed on a clone of the previously accepted exact predecessor, after 163000/164000; this is not fresh full-chain replay |
| Cancellation migration guard, serial reference clone | 8/8 altered-predecessor cases rejected; valid reference installation passed; reapplication rejected. Earlier parallel run's installation lock timeout retained |
| Cadence readback after five fresh migrations | Exactly the original synthetic job, `*/15 * * * *`, inactive `SELECT 1`; no new scheduled worker |

The prior 10/10 and 14/14 full file-provider groups are historical qualification runs, not newly rerun counts. Fresh results above include actual-adapter, signed-race and S3 fault checks. No assertion was skipped to manufacture a green result. Initial missing test mocks, wrong harness info-envelope assumptions, inherited S3 fault mode, incomplete analyzer mount, Windows SQL transport newline conversion, and local role-lock contention are retained in the external audit alongside corrected reruns.

## Exact migration blocker and review disposition

Migration `20261201165000_retention_cancellation_logical_closure.sql` rejects fresh replay with `Cancellation predecessor requires Architecture review`. Expected fingerprint: `fbaf22b889496a3096c0fd2da033506a`; observed: `c7b8fa0bf190a6f8d4212e115d4d38a8`. Its fingerprint includes generated internal FK trigger names (`RI_ConstraintTrigger_*_<oid>`) and relation ACL textual representation. Fresh reconstruction changes generated OIDs; one relation also represents implicit owner privileges explicitly instead of NULL. This is not the original Windows newline transport failure.

A separate read-only semantic comparison that canonicalizes generated names/sorting and expands NULL to implicit owner ACL found no remaining different sections. That comparison is diagnostic only: no SQL guard, permission or trigger was altered, bypassed or retuned. Architecture must approve a portable, equally strict predecessor guard and require fresh eight-migration replay afterward. Reference-fixture regression passes cannot resolve this blocker. The two baseline analyzer static failures also require an explicit Architecture disposition before an unconditional all-checks-pass claim.

Exact order remains `160000 -> 161000 -> 162000 -> 163000 -> 164000 -> 165000 -> 165100 -> 165200` on 2026-12-01. Source-only postconditions are insufficient to approve production sequencing. The all-writer traffic barrier, exact hosted predecessors/ACLs, coordinator authentication, Vercel Git-trigger suppression, immutable matching Azure revisions, and final coordinated-release authorization remain separate mandatory gates. No unresolved hosted-grant difference was 'fixed' by broadening access in a local fixture.

The proposed [release profile](release-profile.json) isolates legacy EVENTUAL in the eventual matching deployment while preserving the seven observed CP03A database gates, keeps the existing 15-minute job, and requires a separately authorized authenticated first bounded invocation. Its values are documentation, not applied configuration. Cleanup activation has not been verified and release is not complete.

## Audit and preservation

Current evidence is under `%TEMP%\SwiftPress-Storage-LowUsage-Correction-20261103`; the original controlled-release and provider-qualification audits remain separate. The original 76-file source ZIP, original manifest and 326 excluded-file archive are preserved. The [new complete 90-file manifest](integration-allowlist.json) uses raw Windows-worktree SHA-256 (with separately labeled LF hashes), adds 14 necessary source/tests/report/profile paths, and does not silently reuse the original frozen hashes. Its own hash is a companion file to avoid self-reference; manifest/companion are packaging metadata outside the 90 source-entry count. All 326 excluded evidence/prototype paths were rehashed unchanged, remain outside the integration allowlist, and their separate ZIP still matches SHA-256 `9cda23b6b7a02efb063c6791663bbfa928e9db38b45ef51085d5b579924f88cd`.

Local fixtures contain synthetic data only, are network-isolated with no published ports, and are preserved rather than deleted/pruned. Runtime verification redirects historical fixed database names to fresh owned clones and evidence writes to the current external audit; permanent SQL/concurrency assertions remain unchanged. Fresh replay failure and every non-green result remain part of the evidence. This assessment does not authorize merge, release, destructive activation or pre-release live QA.
