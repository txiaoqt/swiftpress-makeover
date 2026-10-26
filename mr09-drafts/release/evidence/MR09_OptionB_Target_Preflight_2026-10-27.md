# SwiftPress MR-09 — Option B target-specific production-state preflight

**Inspection:** 2026-10-27, approximately 01:01 Asia/Manila (2026-10-26T17:01:02Z for the detailed live-function check).  
**Target:** connected SwiftPress Supabase project `ybsxpfqkniikufbxotup`, database `postgres`, PostgreSQL `17.6`.  
**Canonical GitHub baseline:** `OVnicole/swiftpress`, branch `database-architecture`, commit `66acb9100e2d1805c8ce87877590301953c44a6b`.  
**Scope:** read-only metadata/catalog verification; no hosted log searches, SQL writes, migration execution, customer-row reads, Git writes, secrets, or deployment.

## Result

**PASS — inspected hosted current-state prerequisites.**  
**NOT YET A SIGNED, COMPLETE v2 PACKAGE RELEASE PASS:** the actual local Windows `mr09-release-package.v2.json`, its checksum file, `OPTION-B-READONLY-PROBE.sql`, and the 12 prepared release artifacts are not available in this tool environment for byte-level validation. Exact 25-application-path composition also awaits independent local hash verification. No release ticket or distinct Git/migration/deployment authorization was provided. Do not interpret this report as authorizing production writes.

## Migration inventory and aliases

Read-only GitHub tree inventory: 256 canonical migration SQL files, 256 distinct logical migration names. Connected hosted migration ledger: 256 records, 256 distinct logical names. **No missing or extra logical names**, **249 matching timestamp versions**, **exactly seven mismatching timestamp aliases**:

| Logical name | GitHub version | Hosted recorded version | Evidence treatment |
|---|---|---|---|
| extend_managed_guest_eventual_retry | 20261130200000 | 20261026014455 | Historical body equivalence previously reported by independent SOL/LUNA artifacts; not rerun |
| extend_legacy_and_orphan_eventual_cleanup | 20261130210000 | 20261026014505 | Historical body equivalence previously reported; not rerun |
| cp03a_unified_queue_handoff | 20261026110000 | 20261026022757 | Historical body equivalence previously reported; not rerun |
| cp03a_bridge_restricted_columns | 20261026113000 | 20261026023518 | Historical body equivalence previously reported; not rerun |
| cp03a_integrated_legacy_admission | 20261026123000 | 20261026035700 | **Historical body unverified; Option B current-state contract checks applied** |
| cp03a_record_verified_physical_absence | 20261026130000 | 20261026041524 | **Historical body unverified; Option B current-state contract checks applied** |
| cp03a_avoid_repeated_legacy_catalog_scans | 20261026133000 | **20261026042102** | **Historical body unverified; hosted identity established by live migration name, Option B current-state checks applied** |

No historical migration files were reexecuted; filename-ordered replay remains a separate preexisting issue. Do not use generic `supabase db push` on this tree to deploy MR-09.

## Current-state catalog/contract checks

| Gate | Read-only observation | Result |
|---|---|---|
| Current target identity | Named Supabase connection, DB `postgres`, PostgreSQL 17.6 | PASS for project/DB/version; executor host/endpoint identity must be rechecked |
| All 12 MR-09 migration versions absent | 0 of 12 recorded | PASS |
| Manual private schema/routines absent | 0 `swiftpress_manual` schemas, 0 detected `manual_%`/`mr09_%` protected procedures | PASS within inspected patterns |
| Canonical core tables | order_submissions, order_files, file_analyses, orders, payments, queue_entries, storage.objects | PASS |
| Canonical CP-03A control tables | cleanup_queue, executions, coordinator | PASS |
| RLS | On for all above; FORCE RLS on CP-03A control tables | PASS |
| Walk-in compatibility | `order_type` contains `walk_in`; `queue_lane` contains `standard`; queue_entries UNIQUE(order_id) and order/branch FKs | PASS |
| MR-05 broadcast | `public.swiftpress_mr05_emit(text,text,text)` exists, SECURITY DEFINER, fixed pg_catalog search path, owned by swiftpress_mr05_broadcast_owner; anonymous/authenticated/service-role direct EXECUTE denied | PASS |
| Legacy admission | `legacy_file_proven_due(uuid,text)` and `admit_due_legacy_objects()` exist under swiftpress_function_owner; current function body references exact Storage identity/version and session-dependent Registered/Guest provenance | PASS for inspected predicates |
| Legacy coordination | legacy_path_due and bridge_pending_file_queue call legacy_file_proven_due | PASS |
| Bounded discovery | claim_abandoned_operational_retry includes conditional legacy discovery and next_attempt_at readiness | PASS |
| Verified physical absence | finish_abandoned_operational_retry includes verified-absence and dispatched-write handling | PASS |
| Browser legacy-storage protection | restrictive CP-03A INSERT/UPDATE Storage RLS policies are present for anon/authenticated | PASS |
| Protected execution authority | Critical CP-03A functions owned by swiftpress_function_owner, SECURITY DEFINER, pg_catalog search paths; protected internal helpers deny direct anon/authenticated/service EXECUTE | PASS for inspected functions |
| Temporary privilege restoration | Function owner has no public-schema CREATE; no unexpected directly postgres-granted owner membership | PASS |
| Cleanup coordinator | Seven main switches (lifecycle, eligibility, deletion, schedule, writer boundary, identity mapping, accepted writer model) are TRUE | OBSERVED: **already active**; no changes made |

**Boundaries:** These structural checks do not prove historical byte-identical SQL bodies, every possible negative authorization, or live MR-09 operation. Previously passed MR-09 four-service tests and clean dependency-ordered installation are reused, not rerun. Production live data and hosted logs were not queried.

## Conditions that must be verified before actual release

1. Independently validate actual **local v2 manifest and SHA-256**, exact **12 release artifact hashes**, and all 25 application paths using the original Windows workspace. The v2 manifest SHA-256 reported by SOL is `c99420a10734790cf18c98e8cfec7c7449d067a50938ec3d787f1ddaddde9b56` but could not be independently reproduced here.
2. Run the operator's actual `OPTION-B-READONLY-PROBE.sql` or equivalent approved signed target preflight; compare its complete expected signatures against this observed production state. Record responsible approver, approved Option B exceptions for three unverified historical bodies, target identity, time and release ticket.
3. Combine MR-09 with pinned canonical MR-05 listener/layout; review the exact two overlap hunks (Orders page and route-topic helper), 23 additions, and nine production-gate corrections. Use a focused composed release build.
4. Verify the MR-09-only executor's twelve-file allowlist, dependency order, version absence, exact checksum pinning, stop-on-error, per-migration durable checkpoints and partial-failure recovery. The 256 historic migrations must **never** be replayed by this runner.
5. Arrange separately approved Vercel server-only key provisioning (`SWIFTPRESS_MANUAL_LINK_KEY`: 32 random bytes represented by 64 lowercase hexadecimal characters) and application readiness; keep GCash unavailable.
6. Recheck target state/hash before write and obtain explicit **separate** authorization for Git integration, hosted MR-09-only migration execution and app deployment. No cleanup worker activation or physical deletion.
7. Defer actual Realtime WebSocket and full browser UAT until controlled post-deployment QA, as Human instructed; fail closed on any critical financial/security/cleanup discrepancy before deployment.

## Disposition

**`OPTION B TARGET CURRENT-STATE INSPECTION: PASS FOR INSPECTED CONTRACTS — FINAL v2 PACKAGE/SIGNED PREFLIGHT PENDING`**.

No Git integration, database migration, live app deployment or secret provisioning performed.
