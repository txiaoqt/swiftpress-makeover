# Correction #2 local implementation and functional QA results

Execution date: **November 12, 2026 (Asia/Manila)**.

**Current final classification: Functional QA PASS — 310/310 current assertions, all six suites exit 0 with explicit final rollback; release remains HOLD.** The final guarded runner completed after storage and PostgreSQL recovery checks. The two Branch Admin denial assertions and the final read-only fingerprint implementation now have actual PostgreSQL execution evidence. No implementation change was needed on this continuation. This is exploratory functional QA, not production-equivalent certification or Architecture approval. The earlier blocked stages below are preserved as historical evidence; the final execution section at the end supplies the current results.

**Resumed recovery finding, November 12:** the shared Docker virtual disk was offlined after write errors; ext4 aborted its journal and entered `emergency_ro`. This is a shared-storage failure, not just an API-version issue. Recovery requiring a shared-engine maintenance window is outside the current non-disruption authorization. See the resumed-execution section below. Earlier passing results remain historical; present database durability/integrity cannot be re-established while storage is unavailable.

**Latest owner-authorized Phase 1 outcome, November 12:** graceful shutdown and both cold VHDX backups are **VERIFIED** by exact sizes and independently read SHA-256 hashes. Docker Desktop and its dedicated WSL distribution remain **stopped**. No restart, repair or PostgreSQL QA was performed. Phase 2 remains separately unapproved; functional QA remains BLOCKED and release HOLD. Exact backup details and the Phase 2 proposal are recorded at the end of this report.

## Git and execution identity

- Repository: `OVnicole/swiftpress`.
- Only changed branch: `module-package-provenance-review-20261111`.
- Fetched handoff HEAD: `4d6dc2d63c6a5745af9e2f03972576762dd31e0b`.
- Implementation commit / HEAD used for final preflight: `b1fab13f0fb8b2ed6074c8693469b3b5295b39e9`.
- Worktree: `D:\CAPSTONE\swiftpress-c02-db-qa`, initially clean/detached; checked out the authorized branch and advanced it to the fetched ref without merging. Commits are local on that branch. No push, merge, deployment, hosted Supabase, Azure or production mutation occurred.
- Container: existing `swiftpress-three-corrections-qa-20261110`; PostgreSQL **17.6**, image `public.ecr.aws/supabase/postgres:17.6.1.165`.
- Original database preserved: `swiftpress_reliability_qa_20261110`.
- Other existing databases inspected read-only and preserved: `swiftpress_three_corrections_qa`, `swiftpress_pkg_c02_disposable_fast1`, `swiftpress_pkg_c02_disposable_test250_v1`.

## Completed database execution

The successful run used these **new** databases:

```text
swiftpress_pkg_c02_disposable_exp_20261112_005940_cf2e1a
swiftpress_pkg_c02_disposable_exp_20261112_005940_cf2e1a_250
```

The second was a fresh clone reserved for Test 250. Its empty branch/profile fixture and inactive physical-ink prerequisite were prepared inside the outer transaction and rolled back. No existing QA database was dropped, reset, truncated or reused as a mutation target. Diagnostic clones from earlier attempts remain preserved.

Exact executed candidate:

```text
supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql
SHA256 of executed local file:
9592ACBBEF246BB6A725A4DC8DC102C3B72A8FAFC81AA8D217A14B5ED71D32B5
```

The reviewed draft and candidate SQL bodies matched after CRLF-to-LF normalization, starting at the top-level `BEGIN`. The actual migration file was copied into the container and executed as the existing non-superuser `postgres`, with `psql -X -At -v ON_ERROR_STOP=1 -v VERBOSITY=verbose`. **Exit 0; `BEGIN` and `COMMIT` captured.** Candidate execution has not changed since this passing run.

| Permanent test | Completed passing assertions | psql exit | Final outer ROLLBACK | Current-tree limitation |
| --- | ---: | ---: | --- | --- |
| 283 evidence-backed adjustments | 19/19 | 0 | Yes | None |
| 292 package provenance | 62/62 at completed run | 0 | Yes | Current file has 64 assertions; two later denial assertions unexecuted |
| 240 transfers | 88/88 | 0 | Yes | None |
| 278 controlled corrections | 37/37 | 0 | Yes | None |
| 282 branch-aware bounds | 20/20 | 0 | Yes | None |
| 250 isolated empty fixture | 82/82 | 0 | Yes | None |
| **Total executed** | **308/308** | **All 0** | **All confirmed** | **Final expected total 310; two pending** |

Every completed suite had one TAP plan, contiguous `ok` numbering, exactly the planned count and zero `not ok`/failure diagnostics. Test 250 uses savepoints, whose PostgreSQL command tags also say `ROLLBACK`; the runner verifies the **final** outer rollback rather than incorrectly requiring exactly one such tag.

Private fixture setup runs under the existing local `supabase_admin`. Permanent tests explicitly switch to `authenticated` for protected RPC assertions. The migration itself runs as non-superuser `postgres`. No private fixture grants were added to postgres or browser roles. Realtime's DEFAULT partition was created in the disposable database under `supabase_realtime_admin` via the existing administrator, preserving protected ownership and core triggers.

## Baseline compatibility and original preservation

The original ledger still contains **284 identities**, maximum `20261201162000`. Inspection established that its effective schema already contains later contracts, including `181000` safe bounds, `181100` evidence adjustments and `181200` authorization fixes. It is not a pristine 284-migration runtime. Blindly replaying the 24 later CREATE/guarded migrations over it would be inappropriate. The exploratory runner selected this effective **pre-candidate** schema, checked the necessary objects/ACLs, then cloned it; it did **not** replay or stamp those 24 migrations.

Both older `fast1`/`test250_v1` clones already contain C02 and were rejected as starting points. The original source lacked C02 provenance/authority objects. All **10 pinned protected runtime function fingerprints, owners and SECURITY DEFINER modes** matched the pinned pre-C02 evidence, allowing only documented line-ending variants. Five additional overload/helper bodies matched committed definitions, including the explicit MR03 dynamic adjustment-authorization patch: **15 runtime routines checked**. Fixed search paths and effective safe-request/adjustment ACL prerequisites were checked before applying C02. This is focused runtime compatibility evidence, **not** complete 308-migration schema/ACL parity.

Successful before/after original-source fingerprints were equal:

| Fingerprint | MD5 |
| --- | --- |
| Sorted application/auth/migration-ledger table content digests | `10f054677bcf6c70ac896046b39f25a5` |
| Application/private function definitions and ACLs | `aae991305ac2f331b2a997a743bdd964` |
| Application/private relation catalog | `89ddc509381a93f068034ecb9f80b8fd` |
| Policies | `b5ac96f19009b0c205ce727d32ab87bd` |
| Triggers | `db1b9c67e0187dcd905fba12353b8580` |
| Cluster memberships | `6c9a3d8cf6d095589ae02d7738f81cf3` |
| Roles | `c6136320dc8df4336136f6e9288bef4c` |

The completed run used a session-local `pg_temp` fingerprint helper; it left no persistent source objects or data changes. The final runner further removes that temporary helper and calculates its content digest entirely inside `BEGIN READ ONLY` using `query_to_xml`. That final implementation parses but its SQL execution remains blocked by Docker availability. Its content digest encoding will differ from the earlier helper; only before/after values produced by the same implementation are comparable.

Final completed catalog inspection confirmed RLS on private provenance/capability tables; dedicated NOLOGIN, non-superuser, non-BYPASSRLS owners; fixed `search_path=pg_catalog` and only owner/authenticated execute ACLs on the five inspected C02 public RPCs. All three private authority tables were empty after tests. The Realtime fixture partition remained owned by `supabase_realtime_admin`. No browser table access was granted.

## Defects corrected and retained coverage

1. **Candidate SQL syntax:** five pasted function definitions lacked the SQL statement terminator after their closing dollar quote. PostgreSQL stopped at line 810 with `42601`, exit 3, no COMMIT. Corrected only the unapplied C02 candidate and its matching review draft. A new source regression checks every dollar-quoted function definition's terminator. Later successful runs committed the corrected SQL in fresh databases.
2. **Super Admin return RLS:** the private inventory owner's transfer-read policy allowed only source/destination Branch Admins. The approved Super Admin return wrapper could not see the request and raised `22023 Eligible physically packaged transfer required`. The policy now also permits `public.is_super_admin()` under that existing private owner. Public RPC role checks and narrow grants remain. Four executed Test 292 assertions cover Super Admin context, stale version rejection, invalid count rollback, and unchanged balance/ledger/capability state after failure. Successful return, exact replay and exactly-once ledger/reconciliation assertions also pass.
3. **Test 292 role boundary:** direct ledger/private authority inspection mistakenly remained under `authenticated`, causing `42501`. Reset to the fixture identity for those assertions and explicitly restore `authenticated` before protected RPC calls. No assertion or privilege was weakened. The permanent fixture and review-only copy remain equivalent.
4. **Test 250 superseded fixtures:** current C02 intentionally rejects the historical bare tracked-package adjustments and unproven legacy approval. Added two rejection assertions. Historical unknown-stock observer regressions now use explicit synthetic pre-C02 ledger fixtures inside rollback; the real transfer/replay checks use C02's protected approval with a real batch from the **current epoch**. Quantity conservation, package invalidation for unknown history, immutable evidence, production release, precision and reconciliation assertions remain. Source verification after a manifest-backed transfer now asserts the approved C02 behavior.
5. **Runner/environment handling:** added separate exploratory runner; strict `verify-correction02-disposable.ps1` remains unchanged. It guards branch/local endpoint/exact container, fresh target names, source activity, absent C02, runtime prerequisites, exact candidate/draft body identity, plans/counts, rollback, and source fingerprints. Native stdout/stderr/exit are separate files; errors do not become hidden PowerShell stderr exceptions. It preserves failed targets and has a 120-second Docker-client timeout. Logs now use ignored workspace-local `qa-local-evidence` on D, after a Windows TEMP write reported insufficient space.
6. **Windows source test portability:** normalize only CRLF before candidate/draft and permanent/draft SQL comparison; meaningful SQL differences still fail.
7. **CI fixture identity:** the existing isolated CI test step now uses the existing QA administrator for private fixture writes, retaining authenticated RPC assertions. Added exploratory-runner parse coverage. No historical replay migration was edited.

Two **additional** explicit Branch Admin denial assertions were added after the completed DB run: neither return-context access nor protected physical return may be authorized by the source Branch Admin. They remain in the current 64-assertion Test 292 and matching draft. They are not counted in the 308 PASS evidence.

Implementation commit changed these exact tracked paths:

```text
.github/workflows/verify-correction02-disposable-db.yml
.github/workflows/verify-package-provenance.yml
.gitignore
lib/inventory/package-provenance-sql-review.test.mjs
scripts/tests/correction02-release-artifacts.test.mjs
scripts/verify-correction02-exploratory.ps1
supabase/drafts/correction02_protected_transfer_provenance_REVIEW_ONLY.sql
supabase/drafts/correction02_provenance_disposable_pgtap_REVIEW_ONLY.sql
supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql
supabase/tests/database/250_seven_corrections_packages.test.sql
supabase/tests/database/292_interbranch_package_provenance.test.sql
```

The separate evidence commit adds only this report. Applied baseline migrations, package files, application components and server actions remain unchanged.

## Application and mechanical checks

| Check | Result |
| --- | --- |
| Nine focused application/source test files | **57/57 PASS**, exit 0 |
| `tsc --noEmit` | **PASS**, exit 0 |
| Handoff's focused ESLint paths plus changed artifact test, `--max-warnings 0` | **PASS**, exit 0 |
| Next.js 16.2.10 production build, offline placeholder configuration | **PASS**, exit 0; compiled, TypeScript finished, 57/57 static pages generated |
| PowerShell 5.1 evidence-parser regression script | **PASS**, four reported groups, exit 0 |
| Final exploratory runner PowerShell parse | **PASS** |
| `git diff --check` | **PASS** |

No application component or server-action behavior needed modification. No browser acceptance is claimed. Initial application-check failures came from sandbox worker denial and an incomplete dependency tree, not an identified TypeScript source defect. After recovery the checks above passed. Lockfile/package files were unchanged. Dependencies were recovered by copying the existing local tree whose lockfile SHA256 exactly equals this worktree's: `6B87DA7031E26660CBEB966B947ED1D922EA8B498C09D4FB0ADE0ABAE8185851`. Copy summary: 23,245 files, zero failures/mismatches. npm install attempts and incomplete-tree checks are not counted as passes.

## Evidence locations

Retained successful DB evidence (original copy also remains in Windows TEMP):

```text
D:\CAPSTONE\swiftpress-c02-db-qa\qa-local-evidence\swiftpress-c02-exploratory-20261112_005940_cf2e1a\
  summary.json
  007-source-before.stdout.log
  012-runtime-preflight.stdout.log
  014-candidate.stdout.log / .stderr.log / .exit.txt
  018-test-283.stdout.log / .stderr.log / .exit.txt
  020-test-292.stdout.log / .stderr.log / .exit.txt
  022-test-240.stdout.log / .stderr.log / .exit.txt
  024-test-278.stdout.log / .stderr.log / .exit.txt
  026-test-282.stdout.log / .stderr.log / .exit.txt
  030-test-250.stdout.log / .stderr.log / .exit.txt
  032-source-after.stdout.log
  final-catalog.sql / final-catalog.log
```

Application output and dependency-copy evidence: `qa-local-evidence/application/`; silent successful type/lint exit evidence is recorded in `application/verification-exits.json`. Current final preflight attempt: `qa-local-evidence/swiftpress-c02-exploratory-20261112_011423_c5e5ad/`. Previous guard-only failed attempt: `qa-local-evidence/swiftpress-c02-exploratory-20261112_010702_700470/summary.json`. Earlier troubleshooting logs/clones remain retained; no evidence cleanup was performed. Raw local logs are excluded from Git; this report contains only non-sensitive summaries/digests.

## Genuine blocker and remaining release gates

Docker Desktop subsequently returned HTTP **500** for both API **1.55** and **1.47** on the existing local named pipe. `docker version` could read client metadata but failed its server request; `docker ps` failed. The final preflight at `b1fab13f...` exited **1** at container inspection, before database creation or source access; its `summary.json` records **BLOCKED / HOLD**. The generated `...011423_c5e5ad` target names therefore identify an uncreated attempt, not additional test databases. No service/container restart was attempted because the same Docker Desktop instance hosts unrelated preserved QA stacks.

Latest inspected remote HEAD `4d6dc2d...` has green package application push/PR checks and supplier PR checks. Its database replay CI is **red before C02**: [run 43059928275](https://github.com/OVnicole/swiftpress/actions/runs/43059928275), migration `20261201100000_manual_counter_gcash_acceptance.sql`, `42501 Existing Manual confirmation owner authority required; no privileges are changed`. This is an existing baseline replay gate, not hidden or fixed by changing historical SQL. Application [run 43059928173](https://github.com/OVnicole/swiftpress/actions/runs/43059928173) passed. The local implementation/report commits have not been pushed, so **no fresh GitHub CI result** is claimed for them.

The known **22 migration-history provenance differences remain unresolved**: nine empty SQL recordings, ten statement-grouping differences and three differing-text cases. Their historical investigation was not repeated. Ten matching runtime routines do not establish complete production baseline parity. The strict release-baseline runner was neither relaxed nor rerun.

Still deferred: non-covered System adjustments, extra photo-paper movements, discrepancy resolution, legacy-pathway/concurrency verification, production-equivalent baseline reconciliation/replay, and Human browser QA. The tested discrepancy reporter only records evidence; it does not prove discrepancy resolution. Single-session stale/idempotency/rollback tests do not prove concurrent-session behavior.

**Next action:** restore health of the existing Docker Desktop engine without deleting QA evidence, then run `scripts/verify-correction02-exploratory.ps1` on this branch. It automatically creates fresh targets and must produce **310/310**, including Test 292 **64/64**, plus equal source fingerprints. Codex can perform that rerun; no repetitive manual SQL blocks are required. Architecture should review the two candidate fixes, updated Test 250 fixtures, final runner and the pending assertion evidence. Until that rerun, the appropriate review classification to consider is **NOT VERIFIED — ENVIRONMENT BLOCKER**. This report does not issue Architecture approval or authorize Human Git/deployment closure.

## Resumed final QA — storage diagnosis and authorization boundary

Resume HEAD: **`32bb65855cf50afa026b8e129de7518e82a03017`**, clean worktree on the same authorized branch. The existing implementation was preserved. No migration-history investigation was repeated and no source correction was needed during this continuation. The commit containing this section changes only this report; its exact resulting SHA is reported in the final handoff.

### Stage 1: specific diagnosis

Read-only Windows/WSL inspection established:

1. Docker Desktop's Windows backend remains alive, but its API proxy repeatedly cannot reach **`192.168.65.7:2376`**, reporting `connect tcp ... no route to host`. A fresh `docker ps` again returned HTTP 500.
2. `wsl --list --verbose` reports `docker-desktop` Running, version 2. A read-only shell in that distribution works. Its visible processes contain only the WSL initialization/bridge and diagnostic commands; the engine is unavailable.
3. The kernel records Hyper-V storage write failures with host status `0xc0000001`, followed by **`Device offlined - not ready after error recovery`** for **`/dev/sdd`**. This is the 1 TiB virtual disk (2,147,483,648 sectors), not the small immutable CLI/kernel images.
4. The same kernel log records **`Aborting journal on device sdd-8`**, **`comm .postgres-wrapp: Detected aborted journal`**, lost writes, **`I/O error while writing superblock`**, and **`Remounting filesystem read-only`**. Its current mount entry is `/dev/sdd /mnt/docker-desktop-disk ext4 rw,relatime,emergency_ro`. The printed `rw` does not negate ext4's explicit `emergency_ro` state. The mount currently exposes no Docker data directory.
5. Existing backing file remains present: `C:\Users\nicole osorio\AppData\Local\Docker\wsl\disk\docker_data.vhdx`, **49,835,671,552 bytes**. The smaller `main\ext4.vhdx` also remains present. Neither file was modified, moved, detached, compacted or deleted by this recovery investigation.
6. C: had approximately **2.0 GiB free**, while D: had approximately **593 GiB free**. Host space pressure is a plausible contributor, consistent with the earlier TEMP write failure, but the captured storage status does **not** prove ENOSPC as the underlying cause. No disk cleanup was performed and no unrelated files/evidence were deleted.

This evidence explains the HTTP 500 chain: **virtual-disk I/O failure → offline disk/aborted ext4 journal → unavailable engine → Desktop API proxy failure**. Changing API version or application SQL cannot repair that storage condition. A persisted VHDX file alone does not prove that every database remains internally consistent after the failed writes.

Only read-only diagnostic commands were attempted. No Docker restart, container stop/start, filesystem remount/check/repair, factory reset, volume/container deletion, VHD modification or system-wide WSL shutdown was performed. The authorized container and database identities were not changed. Current source contents could not be queried; **no fresh source-unchanged or database-integrity PASS is claimed**.

**Action requiring Human authorization:** a maintenance window for the **shared Docker Desktop engine and data disk**, beginning with a Docker Desktop-only stop so its existing VHDX can be preserved as a cold backup on D before attempting a normal Desktop start/reattachment. This affects all Docker stacks sharing that engine and therefore crosses the user's Stage 1 non-disruption boundary. No system-wide WSL shutdown is proposed. Filesystem repair, disk relocation, space reclamation or other write operations would need a separately scoped decision after the backup and diagnosis; none is pre-authorized by this report.

### Stage 2: not executed on this continuation

No fresh disposable database was created. No candidate migration, pgTAP test, source fingerprint or live ACL query was executed against the damaged/unavailable engine. The required **310/310 remains pending**. The earlier 308/308 and its database identifiers/logs above are retained without relabeling them as current verification. In particular the two new Branch Admin assertions and the read-only fingerprint SQL revision are still unexecuted in PostgreSQL.

After authorized storage recovery, first establish database accessibility and assess the storage/database recovery outcome before cloning. Then execute the guarded runner with new disposable names in the same preserved container; require all six exact plans, final rollback, zero PostgreSQL exit codes and equal source fingerprints. Prior source fingerprints remain available as additional recovery comparison evidence; their content encoding differs from the new fingerprint implementation as documented above.

### Stage 3: independent source/application rechecks

The actual candidate diff was reviewed again. It still contains only the one private-owner RLS predicate extension and five function terminator corrections described above. Candidate local SHA256 remains **`9592ACBBEF246BB6A725A4DC8DC102C3B72A8FAFC81AA8D217A14B5ED71D32B5`**. No new table grants, role memberships or function privilege changes were introduced on this continuation.

The RLS addition is restricted to `swiftpress_super_admin_inventory_owner` on the existing transfer table. Both return RPCs check `public.is_super_admin()` before reading/mutating transfer state; the existing dedicated owner, fixed search paths, narrow authenticated execute ACLs and revoked browser access remain in source. The prior captured catalog is historical corroboration, not a new live ACL check. The two additional assertions correctly run under `SET LOCAL ROLE authenticated` with the source Branch Admin JWT, expect SQLSTATE `42501`, and reset role before privileged fixture inspection. Source review found no additional defect; it cannot replace their pending database execution.

The runner's exact evidence validator was exercised mechanically using its actual parsed `Test-Tap` function and retained logs, without invoking Docker or SQL. **8/8 cases passed**: it accepts complete recorded Test 283 and Test 250 output, including savepoint rollback tags; rejects the old 62-assertion Test 292 log against the required 64; and rejects missing final rollback, nonzero PostgreSQL exit, `not ok`, duplicate numbering and a wrong plan. This is a validator regression check only, **not another database PASS**.

Fresh application results at resume HEAD:

| Recheck | Result |
| --- | --- |
| Focused application/source tests | **57/57 PASS**, exit 0 |
| TypeScript `--noEmit` | **PASS**, exit 0 |
| Focused ESLint, `--max-warnings 0` | **PASS**, exit 0 |
| Production build with offline placeholders | **PASS**, exit 0; compiled in 34 seconds, TypeScript completed, 57/57 static pages generated |
| PowerShell evidence-parser script | **PASS**, four groups, exit 0 |
| Current exploratory runner parse | **PASS** |
| Evidence-validator mechanical replay | **8/8 PASS**; no database execution |
| `git diff --check` | **PASS** |

New local evidence directory: `D:\CAPSTONE\swiftpress-c02-db-qa\qa-local-evidence\recovery-20261112\`. It retains `vm-diagnostics.log`, `storage-context.log`, `backend-excerpt.log`, `host-disk-space.json`, `vhd-metadata.json`, `candidate-review.diff`, `runner-validator.log`, `application-tests.log`, `typescript.log`/`typescript.exit.txt`, `eslint.log`/`eslint.exit.txt`, `build.log`/`build.exit.txt` and `powershell-tests.log`. All previous evidence remains preserved. Only non-sensitive summaries are committed.

**Architecture handoff:** genuine, specifically diagnosed **shared-storage environment blocker**. Consider **NOT VERIFIED — ENVIRONMENT BLOCKER**; release remains **HOLD**. No protected authorization/inventory-integrity regression was found in source or the completed earlier run, but a fresh database integrity/security verification cannot be claimed. Historical 22-provenance discrepancies, baseline CI replay failure and explicitly deferred features remain separate and unchanged. No push, merge, deployment, hosted Supabase, Azure or Vercel action was performed.

## Owner-authorized Docker recovery Phase 1 — completed

**Phase 1 status: VERIFIED. Phase 2: NOT EXECUTED / NOT AUTHORIZED.** Execution resumed from `83a5b3b0118b235bcd787d4afe5d6ab77af20ff5`, with a clean worktree on `module-package-provenance-review-20261111`. This continuation changes only this evidence report. All dates/times below use **Asia/Manila, November 12, 2026** unless marked UTC.

### Recorded initial state and exact shutdown actions

1. Recorded Windows Docker/WSL process IDs and command lines, WSL distribution states, source file metadata and C:/D: capacity. At this phase's start Docker Desktop was already running again and its inventory API responded; **this task did not start or restart it**. That newer initial state does not establish storage or PostgreSQL integrity.
2. Captured the full existing inventory: **159 containers** — 122 exited, 35 running, two restarting — and **44 volumes**. `swiftpress-three-corrections-qa-20261110` was present as container `267fd90061bdd11b9a7955d258c5f1a9e12590fec74711c99e6a8e7fe67570b2`, already **exited with code 255**. Its only listed bind mounts are the existing migration/test directories; it has no named Docker data volume, so preserving the entire Docker data image also preserves its writable container storage. No container or volume was deleted or recreated.
3. Executed the supported graceful command **`docker desktop stop --timeout 60`**, without `--force`. It returned **exit 0**. Docker Desktop and backend processes were confirmed absent, and `wsl --list --verbose` reported `docker-desktop` **Stopped**. Shutdown confirmation was recorded at **01:57:42 +08:00**.
4. **No WSL termination was needed.** Neither `wsl --terminate` nor a system-wide WSL shutdown was executed. No unrelated distribution was stopped; the recorded WSL inventory contained only `docker-desktop`.
5. Queried both source VHDX files with Windows `Get-DiskImage`: **Attached=false**, no query errors. Then successfully opened both with `FileMode.Open`, `FileAccess.Read`, **`FileShare.None`**. Those exclusive read-only handles were held for the entire copy/verification operation, preventing writers or VM reattachment during the cold backup.
6. Created new timestamped destination directories on D:, using `FileMode.CreateNew` for each backup. Streamed each entire source into its destination while computing source SHA-256; flushed and closed each destination; independently reread the entire destination under an exclusive read handle and computed its SHA-256. Exact lengths and hashes matched. Original cold file lengths and last-write timestamps were unchanged after verification.
7. Rechecked stopped Desktop/backend/WSL state, then released the source handles. A final audit at **02:14:58 +08:00** again confirmed **Attached=false** and successful exclusive read-only probes for both originals. Desktop remained stopped. **No restart followed.**

The initial hot data file measured 49,936,334,848 bytes; the cold file after shutdown measured **49,977,229,312 bytes**, with last write **01:57:31.2808747 +08:00**. This change occurred in the pre-stop-to-cold interval, while Desktop was active until shutdown; the backup operation opened originals read-only and did not write, replace, relocate or compact them. The main image's cold last write was **01:57:28.7385382 +08:00**.

### Verified backup details

Backup root:

```text
D:\CAPSTONE\swiftpress-docker-cold-backups\phase1-20261112_015909-9b2df4
```

| Image | Preserved original | New cold backup | Source and backup bytes |
| --- | --- | --- | ---: |
| Docker data | `C:\Users\nicole osorio\AppData\Local\Docker\wsl\disk\docker_data.vhdx` | `data\docker_data.vhdx` under the backup root | **49,977,229,312** |
| Docker main | `C:\Users\nicole osorio\AppData\Local\Docker\wsl\main\ext4.vhdx` | `main\ext4.vhdx` under the backup root | **100,663,296** |

**Data image — source SHA-256 = independently reread backup SHA-256:**

```text
D061457EBA79C2802549E16B7D3CF0C88BD2D32084BD293063E159F6E18EF706
```

**Main image — source SHA-256 = independently reread backup SHA-256:**

```text
B4F7C5F92A66FC833BABCEE85AB0A1CD1196FDDC584333CB38E9BB4CC5BDDDF0
```

Copy/verification began at **01:59:09 +08:00** and completed at **02:13:53 +08:00**. The data image's copy plus independent verification took 877 seconds; the main image took two seconds. The cold-backup command exited **0**. Both manifest file results are `Verified=true`, with `OriginalColdMetadataUnchanged=true`.

| Storage | Free bytes immediately before copying | Free bytes after verified copies |
| --- | ---: | ---: |
| C: | 8,567,795,712 | 8,657,014,784 |
| D: | 637,103,697,920 | 587,025,752,064 |

No space reclamation or cleanup was performed. Destination capacity was checked before copying with a five-GiB reserve beyond both source lengths. No lock, attachment, read/write I/O, size or checksum error occurred during shutdown/release/copy/verification. The previously diagnosed storage failure and target container exit 255 remain pre-existing recovery concerns; they were not repaired or treated as cleared by a successful file copy.

### Retained evidence and preservation limits

Local evidence directory:

```text
D:\CAPSTONE\swiftpress-c02-db-qa\qa-local-evidence\docker-phase1-20261112_015521
```

It contains `processes-before.json`, `storage-before.json`, `vhd-before.json`, initial Desktop/WSL status, complete `workloads-before.stdout.log` plus CSV, `volumes-before.stdout.log`, target state/mounts, Docker context, graceful stop stdout/stderr/exit, `desktop-stop-confirmed.json`, attachment/exclusive-handle probes, stopped-state checks, the exact maintenance scripts, `phase1-actions-summary.json`, **`backup-manifest.json`** and **`phase1-final-audit.json`**. Native calls have separate stdout/stderr/exit records. The backup root also contains copies of the final manifest and audit. Raw evidence and VHDX files are not committed to Git.

The verified cold copies preserve the bytes of both released source images, including the existing Docker storage state. All originals, host bind-mount sources, prior QA evidence and previous disposable databases were left in place. **Matching hashes do not certify ext4 or PostgreSQL consistency after the earlier I/O failure.** No SQL, migration, database test, repair, remount, formatting, VHD compaction/replacement/relocation, factory reset, reinstall, deletion, push, merge or production action was performed.

### Proposed Phase 2 — requires separate authorization

1. Review these verified backups and host capacity; authorize a controlled **normal Docker Desktop start using the existing originals**, without restoring over them or changing filesystem/storage configuration. Phase 1 has stopped before this action.
2. Observe startup/storage diagnostics and attachment state. Stop if I/O failures, emergency read-only state, missing storage or recovery errors recur. Do not force remount or run filesystem repair; those would require a separate, specific decision.
3. If storage is healthy, compare existing container IDs, volumes and mounts with the captured inventory. Under an explicitly scoped database-integrity authorization, assess the preserved PostgreSQL container's startup/crash-recovery logs and perform read-only database/catalog/ledger checks, comparing available pre-failure evidence. No migration or pgTAP run should precede that assessment.
4. Return the storage/database integrity evidence to Architecture. Only after recovery and integrity are established should the final guarded **310-assertion** disposable functional QA be resumed under its applicable approval.

**Boundary reached:** Phase 1 backup preservation is verified; Docker Desktop and `docker-desktop` remain stopped. Storage recovery, database integrity and final functional QA remain unverified. The existing release **HOLD** and historical/deferred gates remain unchanged.

## Final authorized recovery and C02 functional QA — PASS

**Functional QA PASS. Production release HOLD pending Architecture approval.** Execution resumed from clean HEAD **`347dfc4a64b8a8d4780447db07e8448d3c779b37`** on `module-package-provenance-review-20261111`. The completed runner records that exact HEAD. This continuation modifies only this report; the final evidence commit SHA is supplied in the task handoff. All earlier unsuccessful attempts and backup evidence remain preserved.

### Storage and existing-workload recovery

At the beginning of this task, Desktop/backend processes and the `docker-desktop` WSL distribution were **already running**, before any startup action by this task. Therefore **zero Docker Desktop startup commands and zero restart attempts were issued**; stopping and restarting a running engine would have needlessly disrupted workloads. The single-start authorization was not used to cycle the engine. C: had **8,316,375,040 free bytes** at the initial check. Both verified cold backups still existed on D: at their recorded lengths; their Phase 1 hashes/manifests were retained without rewriting or replacing them.

Engine/API checks exited 0 (Docker Engine **29.7.2**, API **1.55**). Inventory comparison found **159/159 prior container IDs and 44/44 prior volumes**, with no missing identities. The authorized QA container retained ID **`267fd90061bdd11b9a7955d258c5f1a9e12590fec74711c99e6a8e7fe67570b2`** and was still exited with code 255. No unrelated container was stopped, restarted, deleted or recreated by this task.

Current-boot kernel diagnostics recorded **`EXT4-fs (sdd): recovery complete`**, followed by a normal **read/write** mount with ordered data mode. Read-only boot/CLI images were not mistaken for the Docker data filesystem. Both before and after QA, current-boot diagnostics contained **no disk I/O error, aborted-journal error, emergency read-only condition, ext4 error or no-space error**. No filesystem repair/remount, VHD replacement/relocation, Docker reset or data cleanup was performed.

### Existing PostgreSQL and source preservation

Executed **one `docker start swiftpress-three-corrections-qa-20261110`**, exit 0, to start the existing container. Its entrypoint detected the existing database directory and skipped initialization. PostgreSQL **17.6** completed ordinary automatic WAL recovery, an end-of-recovery checkpoint, and became ready for connections at **02:24:11 +08:00 on November 12**. The readiness probes were initially rejected while startup/recovery was in progress; these were transient startup connection failures, not ignored SQL test failures.

The captured recovery sequence includes a zero-length WAL-record marker (`expected at least 24, got 0`), immediately followed by `redo done`, completed recovery checkpoint and readiness. In this observed sequence it is consistent with end-of-WAL, not by itself an unresolved corruption finding; see the [PostgreSQL developer discussion of this marker](https://www.postgresql.org/message-id/674af9dc.050a0220.268e1c.4048%40mx.google.com). Post-readiness logs were checked separately and contained no unresolved PANIC, ERROR, FATAL, invalid-page, checksum-mismatch, I/O or corruption diagnostics.

All **21 existing databases** accepted read-only connections and catalog reads before C02 execution. No existing database was reset, restored, recreated or deleted. In `swiftpress_reliability_qa_20261110`, a `BEGIN READ ONLY` inspection read and digested all **110 application/private/auth/migration-ledger tables** and reproduced the **exact pre-failure** seven source fingerprints:

| Component | Pre-failure and recovered MD5 |
| --- | --- |
| Full row-content fingerprint, legacy-compatible encoding | `10f054677bcf6c70ac896046b39f25a5` |
| Function definitions/ACLs | `aae991305ac2f331b2a997a743bdd964` |
| Relation catalog | `89ddc509381a93f068034ecb9f80b8fd` |
| Policies | `b5ac96f19009b0c205ce727d32ab87bd` |
| Triggers | `db1b9c67e0187dcd905fba12353b8580` |
| Cluster memberships | `6c9a3d8cf6d095589ae02d7738f81cf3` |
| Roles | `c6136320dc8df4336136f6e9288bef4c` |

The legacy-compatible digest was calculated using read-only `query_to_xml`/`XMLTABLE`, without creating the earlier temporary helper. The source ledger still has **284** entries through `20261201162000`, the expected evidence-adjustment routine exists, and C02 provenance is absent from the original. The original database was **28,036,243 bytes**; the available C: space exceeded two fresh clones plus a two-GiB reserve.

**Integrity scope:** PostgreSQL data checksums are configured **off**, and `amcheck` is not installed in the source database. No extension was installed or checksum configuration changed there. The evidence establishes successful recovery, accessibility, unchanged complete logical row contents and schema/security fingerprints, and passing focused functional/security regression. It does not claim exhaustive physical validation of every unused page or every index in every historical QA database, nor production certification.

### Exact final disposable execution

Executed unchanged **`scripts/verify-correction02-exploratory.ps1`**, process **exit 0**, against the existing container, producing **Functional=PASS**, **Release=HOLD** and **SourceUnchanged=true**.

Fresh databases, retained for inspection:

```text
swiftpress_pkg_c02_disposable_exp_20261112_022623_e75062
swiftpress_pkg_c02_disposable_exp_20261112_022623_e75062_250
```

The second database is the separate empty Test 250 fixture. Existing QA databases and prior evidence were not reused as mutation targets. The runner verified ten pinned runtime function fingerprints/owners/security modes and five additional committed routine bodies, selected the existing effective pre-candidate schema, and did not rewrite the 284-entry source ledger or repeat the 22-case historical provenance investigation.

Candidate executed as the existing non-superuser `postgres`:

```text
supabase/migrations/20261201182000_protected_interbranch_package_provenance.sql
SHA256: 9592ACBBEF246BB6A725A4DC8DC102C3B72A8FAFC81AA8D217A14B5ED71D32B5
```

Candidate/draft SQL bodies matched after CRLF normalization. **Migration psql exit 0; explicit BEGIN and COMMIT captured.** No source correction or candidate change was necessary.

| Current permanent test | Assertions | PostgreSQL exit | Final outer ROLLBACK | Result |
| --- | ---: | ---: | --- | --- |
| 283 evidence-backed adjustments | **19/19** | 0 | Yes | PASS |
| 292 package provenance/authorization | **64/64** | 0 | Yes | PASS |
| 240 interbranch transfers | **88/88** | 0 | Yes | PASS |
| 278 controlled corrections | **37/37** | 0 | Yes | PASS |
| 282 branch-aware bounds | **20/20** | 0 | Yes | PASS |
| 250 separate empty fixture | **82/82** | 0 | Yes | PASS |
| **Total** | **310/310** | **All 0** | **All confirmed** | **PASS** |

All plans and contiguous assertion numbers matched exactly; no `not ok`, failed-plan output or unhandled SQL ERROR/FATAL/PANIC occurred in any suite. Expected rejected operations were exercised inside passing pgTAP assertions. In particular Test 292's formerly pending checks now executed successfully:

```text
ok 52 - source Branch Admin cannot read Super Admin return context
ok 53 - source Branch Admin cannot authorize protected physical return
1..64
ROLLBACK
```

The final runner's revised source fingerprint implementation now has real read-only PostgreSQL execution evidence. Its full-content digest was **`59dda54d64743675e4a67c79565cd626`** both before and after the run; the different value from the legacy digest is solely the separately documented encoding. Functions, relation catalog, policies, triggers, memberships and roles also matched before/after. The pre-failure legacy-compatible comparison above separately established recovery preservation.

Final live catalog inspection of the new C02 database confirmed RLS on the provenance/capability tables; protected NOLOGIN, non-superuser, non-BYPASSRLS owners; fixed `search_path=pg_catalog`; narrow owner/authenticated execute ACLs on the inspected public C02 RPCs; and no direct browser table grants. The private-owner transfer-read policy includes the intended Super Admin predicate and source/destination Branch Admin predicates. **All three private authority tables were empty after tests.** The disposable Realtime partition remains owned by `supabase_realtime_admin`. No protected authorization or inventory-integrity regression was found in the covered paths.

### Application verification and Git scope

No code changed since the previously passing application checks at `32bb65855cf50afa026b8e129de7518e82a03017`; `git diff --name-only` from that HEAD to the executed HEAD lists only this report. In accordance with the current task's instruction, focused source tests, TypeScript, lint and production build were **not rerun unnecessarily**. Their retained results remain **57/57 source/application tests, TypeScript exit 0, focused lint exit 0 and production build exit 0**, plus the previously executed eight-case runner validator and PowerShell checks. No such checks are mislabeled as new executions.

Only this report changes in the final evidence commit. The branch remains `module-package-provenance-review-20261111`; commits remain local. `git diff --check` passed. No push, merge, deployment, hosted Supabase, Azure or Vercel mutation occurred.

### Final evidence and remaining release gates

Recovery/integrity evidence:

```text
D:\CAPSTONE\swiftpress-c02-db-qa\qa-local-evidence\docker-final-20261112_022218\
```

This directory retains initial backup/space/running-state checks, engine version, inventory comparison, current-boot storage logs before/after QA, PostgreSQL prior/recovery/post-readiness logs, all 21 database accessibility results, `source-integrity.sql` and stdout/stderr/exit, `source-preservation-comparison.json`, space budget, final catalog stdout/stderr/exit, unchanged-code evidence and **`final-recovery-qa-summary.json`**. After QA, C: had **8,237,215,744 bytes free** and D: **587,024,273,408 bytes free**; no new storage errors were found.

Complete migration/test output:

```text
D:\CAPSTONE\swiftpress-c02-db-qa\qa-local-evidence\swiftpress-c02-exploratory-20261112_022623_e75062\
  summary.json
  007-source-before.stdout.log
  012-runtime-preflight.stdout.log
  014-candidate.stdout.log / .stderr.log / .exit.txt
  018-test-283.stdout.log / .stderr.log / .exit.txt
  020-test-292.stdout.log / .stderr.log / .exit.txt
  022-test-240.stdout.log / .stderr.log / .exit.txt
  024-test-278.stdout.log / .stderr.log / .exit.txt
  026-test-282.stdout.log / .stderr.log / .exit.txt
  030-test-250.stdout.log / .stderr.log / .exit.txt
  032-source-after.stdout.log
```

**No functional QA blocker remains for the authorized current test package.** The earlier local storage/recovery blocker is cleared for this observed run. Production release nevertheless remains **HOLD**: Architecture must review this evidence and the candidate; the known 22 historical provenance differences/full production baseline parity and pre-C02 full-replay CI gate remain unresolved; explicit deferred System/photo/discrepancy-resolution/legacy/concurrency work and Human browser acceptance remain separate. No new GitHub result is claimed for unpushed commits. Functional PASS does not approve a merge or deployment, certify production parity, or convert those deferrals into PASS.
