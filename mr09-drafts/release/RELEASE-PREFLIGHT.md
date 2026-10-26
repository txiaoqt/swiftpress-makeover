# MR-09 release reconciliation proposal

**HISTORICAL V1 PROPOSAL — NOT THE CURRENT EXECUTION INSTRUCTION.** This file records the older strict applied-body equivalence proposal. Human approved Option B current-state inspection after it was written. The current proposed package is `mr09-release-package.v3.json` with `OPTION-B-PREFLIGHT.md` and `CONTROLLED-ROLLOUT.md`. Under Option B, the seventh hosted identity is `20261026042102`; three historical applied bodies remain UNVERIFIED. The old requirements below are retained solely as provenance and must not be used as a deployment gate or migration allowlist.

Status: preparation only. No deployment, hosted history change, SQL execution, or Git integration is authorized by these artifacts.

## Pinned inputs and integrity

`mr09-release-manifest.v1.json` is the immutable proposed release input. Validate its exact bytes against `mr09-release-manifest.v1.sha256` before use. Any source, mapping, baseline, or approval change requires a new manifest revision and review; do not silently update the sealed v1 artifact.

- Repository: `OVnicole/swiftpress`.
- Canonical commit: `66acb9100e2d1805c8ce87877590301953c44a6b`; 256 SQL files.
- MR-09 base: `0a9a935c2cab36bc40d763b91162cce37cb7c882`, branch `module-mr09-manual-order`.
- Every canonical entry includes the committed Git blob identity and SHA-256 of the exact matching source bytes, including original BOM/line endings. Retained verification copies were accepted only when recovered bytes matched the pinned Git blob; unmatched copies were replaced for manifest calculation by a read-only fetch of the pinned source. Verification-copy hashes and line-ending-normalized hashes are not substituted for committed source hashes.
- Canonical dependency order comes from the retained successful clean-install manifest, not filename sorting. No migration replay was performed for this correction.
- MR-09 has **12** ordered drafts after the addition of `20261201090000`. The foundation and continuity files retain their accepted filenames and map provisionally to `20261201010000` and `20261201020000`. All exact paths/hashes are in `mr09_forward_order`; these remain drafts outside automatic migration discovery.

## All seven migration identities

Exact filenames and SHA-256 values are recorded in `hosted_version_aliases`.

| GitHub version | Previously observed hosted version | Body equivalence |
| --- | --- | --- |
| 20261130200000 | 20261026014455 | VERIFIED — retained independent comparison |
| 20261130210000 | 20261026014505 | VERIFIED — retained independent comparison |
| 20261026110000 | 20261026022757 | VERIFIED — retained independent comparison |
| 20261026113000 | 20261026023518 | VERIFIED — retained independent comparison |
| 20261026123000 | 20261026035700 | UNVERIFIED |
| 20261026130000 | 20261026041524 | UNVERIFIED |
| 20261026133000 | UNKNOWN | UNVERIFIED |

The first four reuse the retained authenticated comparison of exact GitHub text with applied SQL statements joined by LF. Its artifact hash is pinned in each entry. That evidence is not a new hosted ledger observation. The three unresolved entries require an independently authenticated applied identity and complete ordered SQL body. Names, similar timestamps, equivalent function fingerprints, and apparently matching database effects are insufficient. No hosted queries or hosted log queries were made for this preparation.

## Read-only production preflight proposal

This procedure must be reviewed and separately authorized before a production release. Its output is a signed/approved PASS or a fail-closed STOP; it never repairs a ledger or executes migration SQL.

1. Authenticate the intended project/database identity through an approved read-only connection. Record project identifier, database/server identity, canonical commit, manifest checksum, observation time, and authorized operator. Never include passwords, tokens, server encryption keys, or customer data in evidence.
2. Pin the source checkout to the approved canonical commit and MR-09 source inventory. Recalculate every raw SHA-256 and compare with the manifest. Reject unknown added prerequisites, changed bodies, duplicate source versions, or a different canonical HEAD pending a new reviewed manifest.
3. Obtain a consistent read-only snapshot of the applied migration ledger, including complete ordered SQL statements where available. A candidate extraction, to be executed only under separate authorization, is:

   ```sql
   BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
   SELECT version, name, statements
   FROM supabase_migrations.schema_migrations
   ORDER BY version;
   COMMIT;
   ```

   If access is denied, the ledger schema differs, or applied SQL is absent/truncated, STOP and request an authenticated platform-supported migration-history export. Do not grant more privileges or infer missing SQL from current objects. Store this migration-only evidence privately; redact any unexpected secret literals from human-facing output and stop pending secure handling.
4. Resolve every source entry to **exactly one** applied logical identity. For the seven aliases, only independently verified complete body evidence can authorize equivalence. Reauthenticate the three unresolved entries and attach the exact comparison evidence in a new reviewed manifest revision. Do not treat v1's proposed aliases as confirmed.
5. STOP if both source and alias versions exist, the same logical body appears under multiple identities, an unknown hosted version exists, a version has a mismatched body, an alias is unresolved, or required applied evidence is missing. Do not apply the SQL again to resolve uncertainty. Do not execute `migration repair`, ledger INSERT/UPDATE/DELETE, relabel migrations, or use ordinary `supabase db push`.
6. Verify that every one of the 256 canonical logical prerequisites is already satisfied on the existing production target. The migration order in the manifest is the required dependency order for reconstruction. Existing alias timestamps do not establish execution dependency order; reuse the authenticated applied-history/dependency evidence. Inspect only necessary protected owner, schema, function-signature, grants/RLS, CP-03A writer/finality, and MR-05 emitter prerequisites with approved read-only catalog access. A missing prerequisite stops this MR-09 release; it does not authorize canonical SQL reapplication.
7. Before a first MR-09 installation, require every provisional MR-09 version to be absent and no known equivalent installation under another identity. Any existing/partial MR-09 history requires a separately reviewed resume plan. Validate the 12 exact draft hashes and dependency chain; require each predecessor to commit and its restoration guard to pass before its successor is admitted. Stop on the first error and retain the exact SQLSTATE and migration identity. Do not retry or patch during release.
8. Produce an immutable dry-run plan listing each canonical logical identity as `ALREADY_APPLIED_VERIFIED`, and each new MR-09 draft as `PROPOSED_PENDING_APPROVAL` in manifest order. Only a separately approved runner may later execute that exact plan. It must recheck project identity, source hashes, and ledger state immediately before any authorized write.

## Duplicate prevention and fresh installations

For an existing hosted database, recognize each authenticated equivalent hosted alias as the already-applied canonical logical migration. Never execute the corresponding GitHub filename as a new migration merely because its timestamp is absent. Unknown identities fail closed. The release runner must maintain a reviewed logical-identity plan without silently changing hosted migration records.

For a fresh database, use `canonical_dependency_order` exactly once, followed by `mr09_forward_order` exactly once. In particular, the November CP-03A writer/lifecycle/retry predecessors precede the October-named unified queue handoff and restricted-column bridge; the three later CP successors follow those. Standard filename sorting is not the proven fresh-install procedure. Do not duplicate the separately integrated CP migrations.

Architecture/Human must approve the dependency-aware installation/release artifact and its migration-ledger representation before execution. This proposal does not select or implement a hosted-history repair. It does not rename or rewrite any applied migration.

## Application composition and activation prerequisites

The MR-09 local branch predates committed MR-05 application integration. The release composition must retain canonical `app/staff/layout.tsx` and `components/b3-broadcast-route.tsx`, including current authentication and protected refresh. Apply the Manual route additions to the existing `lib/sync/b3-route-topics.ts`; do not replace the canonical layout with the old local layout or install a second listener. Manual creation uses the current branch topic; the UUID draft detail also receives the existing configuration topic.

The approved server-only AES-GCM key must be provisioned separately by the Human using the established configuration contract; no production secret is created by this preparation. GCash remains unavailable without an authentic approved shop QR. CP-03A physical cleanup activation is not part of this release proposal.

Live WebSocket delivery and comprehensive browser acceptance remain post-deployment Human QA. Their deferral does not waive source/ledger equivalence, authorization, financial atomicity, unresolved-write protection, or source-hash checks.

## Decisions still required

- Authenticate complete applied SQL for hosted `20261026035700` and `20261026041524` and compare it to the exact pinned source bodies.
- Establish the actual hosted identity and complete applied SQL corresponding to GitHub `20261026133000`.
- Approve a new sealed manifest with all seven equivalences independently verified, an explicit duplicate-prevention plan, and the dependency-aware runner/ledger representation for existing and fresh targets.
- Approve the final application composition against canonical MR-05 and subsequent controlled deployment separately. No Git closure or deployment authority is implied here.
