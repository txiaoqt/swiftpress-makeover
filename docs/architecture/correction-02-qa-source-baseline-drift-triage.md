# Correction #2 — QA source migration drift triage (2026-11-12)

**Status: HOLD for production-equivalent PostgreSQL QA.** Applies only to `module-package-provenance-review-20261111`. No changes to the source QA database, hosted Supabase, base branch, Vercel, Azure or live inventory are authorized by this report.

## Observed read-only evidence

Operator executed `scripts/diagnose-correction02-qa-source.ps1` at commit `3e2e47dcb93b3a1b7b3f1a1c5f0f925b7d659b4a` in QA worktree `D:\CAPSTONE\swiftpress-c02-db-qa`, against Docker container `swiftpress-three-corrections-qa-20261110`, database `swiftpress_reliability_qa_20261110`. User supplied the full `all-284-migrations.csv` and `summary(3).json` audit results. This is operator-collected local evidence, not a rerun inside GitHub.

- 284/284 migrations recognized; no missing identities, version ambiguity or corrupted evidence.
- 155/284 migration SQL hashes match hosted raw evidence exactly.
- 107/284 normalize to the hosted SQL after CRLF → LF conversion, without any other SQL differences.
- 22/284 remain unmatched and **cannot** be labeled safe or equivalent without additional evidence.

## Group the 22 unmatched migrations; do not conflate missing SQL history with schema absence

### A. Nine QA ledger rows with no recorded migration SQL statements

`20261201130000` seven_corrections_package_tracking;
`20261201131000` seven_corrections_staff_authorization;
`20261201140000` six_post_deployment_qa;
`20261201150000` photo_paper_physical_tracking;
`20261201151000` photo_paper_observed_counts;
`20261201152000` photo_paper_trusted_whole_sheet_restocks;
`20261201160000` trusted_file_retention;
`20261201161000` manual_absolute_deadline_authority;
`20261201162000` backend_performance_reliability.

Local `raw` fingerprint is `md5('NULL')`, and the normalized empty array is `md5('')`. These nine may have been manually executed and stamped; the audit cannot prove either execution or equivalent schema. **Never fill in SQL statements merely to make the ledger pass.**

### B. Ten QA migrations with different SQL statement grouping

| QA version | Migration | QA statements | Hosted statements |
| --- | --- | ---: | ---: |
| 20261026110000 | cp03a_unified_queue_handoff | 16 | 1 |
| 20261026113000 | cp03a_bridge_restricted_columns | 12 | 1 |
| 20261026123000 | cp03a_integrated_legacy_admission | 19 | 1 |
| 20261026130000 | cp03a_record_verified_physical_absence | 14 | 1 |
| 20261026133000 | cp03a_avoid_repeated_legacy_catalog_scans | 14 | 1 |
| 20261130190000 | eventual_abandoned_cleanup_retry | 33 | 1 |
| 20261130200000 | extend_managed_guest_eventual_retry | 12 | 1 |
| 20261130210000 | extend_legacy_and_orphan_eventual_cleanup | 19 | 1 |
| 20261201111000 | repair_notification_trigger_helper_execute | 6 | 1 |
| 20261201111500 | registered_customer_analysis_status_observation | 10 | 1 |

The statement-count mismatch proves text-array inequality, **not** that the final SQL functions/tables differ. A grouped vs monolithic migration requires independent runtime-object and ACL comparison before a controlled exception can be considered.

### C. Three QA migrations with the same statement count but differing hashes

| QA version | Migration | Modified statement positions |
| --- | --- | --- |
| 20260830120000 | fix_registered_customer_colored_result_read_owner | 6 of 14 |
| 20261201100000 | manual_counter_gcash_acceptance | all 5 of 5 |
| 20261201110000 | mr08_bulk_only_order_cancellation | all 5 of 5 |

These represent actual normalized *text* differences; whether they affect behavior cannot be determined from digests alone. Do not presume harmless formatting.

## Deterministic resolution and testing strategy

1. Preserve existing source (`swiftpress_reliability_qa_20261110`) and past QA clones unchanged. Do not modify `supabase_migrations.schema_migrations` to invent SQL evidence, and do not run the existing strict disposable migration runner again without a different approved baseline.
2. Evaluate the **effective database state**, not only migration-log text: all protected C02-relevant function definitions (signature, SQL, owner, SECURITY DEFINER and search_path), protected schemas, tables, constraints, triggers, RLS/policies, grants, and extensions must match pinned hosted baseline. Query production **read-only**; query QA source/clone **read-only**. Missing or mismatched objects are a real baseline blocker, irrespective of ledger format.
3. Historical source has 284 migrations while hosted baseline has 308. A disposable upgrade must apply the additional 24 existing migrations in controlled canonical order and verify the resulting protected runtime state; existing historical replay ordering/owner guards are documented blockers. Do **not** edit previous applied migration files or grant broader privileges to force a green replay.
4. If a production-equivalent schema/ACL baseline cannot be demonstrated from this source, **replace the test baseline** with a freshly and independently verified schema-only snapshot/reconstruction. Keep it as a NEW database in the SAME existing Docker container when possible. Never copy production customer rows just to satisfy these tests.
5. Only after test baseline equivalence is proven, apply the exact candidate migration `20261201182000_protected_interbranch_package_provenance.sql` to the new disposable target and run updated permanent Tests 283/292 plus required regressions. Re-run real concurrent sessions separately before release closure.
6. If executing exploratory tests against the unverified QA source, label their evidence **exploratory only**; a result is not production-equivalent QA and cannot change release HOLD. This must be a separate explicit mode, not a silent relaxation of the guarded production-baseline checks.

**Decision:** The 22 differences are sufficiently classified to stop repeating the line-ending/JSON-parser loop. They are not sufficiently explained to bypass the database baseline gate. The required next artifact is a verified source/production **schema and ACL parity report** or an independently rebuilt production-equivalent QA baseline.
