# Correction #2 local implementation and functional QA results

Execution date: **November 12, 2026 (Asia/Manila)**.

**Final functional QA status: BLOCKED — environment, with a completed 308/308 candidate run. Release status: HOLD.** The corrected candidate committed successfully and all six suites passed in fresh local disposable databases. Two additional Branch Admin return-denial assertions were subsequently added; Docker Desktop became unavailable before those two assertions and the final runner revision could be executed. They are **pending**, not PASS. No production-equivalent certification or Architecture approval is claimed.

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
