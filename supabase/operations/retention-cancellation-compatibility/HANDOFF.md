# Cancellation and Storage safety compatibility handoff

Local implementation assessment: **SAFE TO MERGE WITH DOCUMENTED LIMITATIONS**, subject to Architecture review and Human-controlled integration. This is not integration or deployment approval. All destructive controls remain disabled. The original Package 1 and previous compatibility implementations are preserved byte for byte. Two Package 2 files have an explicitly inventoried safety correction; its polling, leases, RPC boundaries and performance implementation are preserved.

## Failure and correction

Original unchanged Test 263 had 6 passes and 4 failures. Photo and Tarpaulin cancellation requests succeeded, but assertions 5 and 6 failed with SQLSTATE 55000 inside `guard_absolute_draft_deadline`. The exact failing statement in the old finalizer was `UPDATE public.order_files SET deleted_at=COALESCE(deleted_at,clock_timestamp()), deletion_reason='active_order_canceled', retention_delete_at=NULL WHERE submission_id=p_submission_id AND order_id IS NULL`. The accepted cancellation had expired the parent. Assertions 7 and 8 then failed because the finalization transaction rolled back, leaving file metadata open. These are two direct failures and two consequences, not four independent financial defects. Original evidence remains in ../retention-submission-compatibility/database-tests-263.json.

The old finalizer also erased analysis/page evidence and returned bucket/path deletion instructions. Its application and analyzer callers could execute path-only removal. Merely bypassing the deadline guard would have restored unsafe deletion and erased cleanup evidence. During correction, a second independent CP03A abandonment fence rejected the same logical tombstone; the local intermediate failure is preserved in database-tests-263.json. Both fences now permit only a verified service-only, strictly limited logical tombstone on a durably abandoned Registered parent. They remain active for every other update.

An additional real owned-worker test exposed a terminal transition mismatch: the existing terminal trigger clears worker_id and lease_expires_at, while the CP03A whitelist allowed only status/error/completion updates. The separate 165100 migration permits exactly that canonical canceled transition; the worker release function remains unchanged. Wrong-worker release still fails.

## Separate correction inventory and SQL

The complete file/hash manifest is inventory.json. The complete combined delta is also captured there, partitioned by original package, payment correction, creation correction and this correction. Source changes are:

- `supabase/migrations/20261201165000_retention_cancellation_logical_closure.sql`: guarded logical closure, durable cancellation/protection checks, service-only safe wrapper, narrow logical tombstone exceptions in the existing deadline/CP03A guards.
- `supabase/migrations/20261201165100_retention_cancellation_worker_retirement.sql`: guarded canonical owned canceled-worker retirement only.
- `supabase/migrations/20261201165200_retention_legacy_removal_quarantine.sql`: path-free logical customer removal and quarantine of legacy Guest cleanup claims/staged-upload cleanup.
- `lib/order/registered-customer-active-order-cancellation.ts`: durable exit contract followed by new metadata-only closure; no physical deletion fallback or mutation replay.
- `lib/order/customer-draft-file-removal.ts`: strict protocol-2 logical removal; legacy responses cannot dispatch Storage removal or metadata erasure. Existing unresolved-write protection retained.
- `lib/guest/abandoned-resource-cleanup.ts`: disabled legacy dispatcher for every feature-flag state, without constructing Storage/service clients.
- `app/order/draft/[submissionId]/registered-customer-file-upload.tsx`: ambiguous upload registration stays unresolved in every feature-flag mode; no browser path-only removal or automatic reuse after ambiguity. Successful authoritative registration still reconciles normally. The pre-change source/hash is archived.
- `services/file-analyzer/app/supabase_gateway.py`: strict metadata-only cancellation result; legacy path-bearing responses rejected. All bytes preceding the cancellation method are unchanged (15,676 bytes; gateway-preservation.json).
- Permanent SQL tests 264, 265 and 266; real-session concurrency test 264; application retention-cancellation-safety.test.mjs; Python test_cancellation_storage_safety.py.
- Existing customer-removal, Guest cleanup/workflow and Python gateway tests replace obsolete positive physical-deletion expectations with explicit no-deletion assertions. Originals are archived in baseline-tests. Test 263 and Test 218 assertions and files are unchanged. No test is skipped to obtain a passing result.

Full final SQL is in the three separately reviewable migrations, not in generator/prototype artifacts. The migrations verify portable exact predecessor definitions, owners, ACLs, execution metadata, relevant helpers, triggers, column privileges, RLS/policies and owner security properties before installation. Runtime postchecks reject unexpected function metadata, trigger, policy, relation/column/schema ACL or membership drift. Temporary installer authority is restored. No new table, table-wide UPDATE, Storage schema privilege, RLS bypass or destructive grant is introduced. All predecessor negative tests reject drift: 16/16; each valid chain installs and each duplicate application is rejected. Only final candidates were replayed into the acceptance database (acceptance-replay.json); intermediate prototypes are evidence, not migrations to apply.

Nine existing function bodies change: exit, request, finalizer, deadline guard, CP03A guard, removal core, two legacy Guest claim functions and Guest staged-upload claim. One new service-only wrapper is added. Existing owners and ACLs remain identical. The intentional metadata exception is the request RPC changing SECURITY DEFINER to SECURITY INVOKER: it delegates to the already authorized authenticated exit RPC and reduces execution authority. Its signature/owner/ACL/search path remain intact. No pricing/payment/release formula, inventory, protected expiration function, parent-lock policy or creation policy is changed. catalog-final.json includes before/after definition hashes and metadata evidence; 13 protected dependencies remain exactly unchanged.

## Authority and physical deletion

Cancellation acceptance is an authenticated, parent-locked CP03A abandonment transition with durable audit. Actual orders, payments, locks and non-draft states remain protected. Repeated cancellation returns the existing durable result after protected-state checks. The new service closure is a separate logical action. It retains paths, Storage identities/generations, deadline, page/analysis evidence, signed capabilities and writer ledger; only deleted_at/deletion_reason/updated_at can change. The metadata response explicitly says cleanup_pending=true, physical_deleted=false, cleanup_ready=false, objects=[]. A failed/missing closure RPC leaves the accepted abandonment durable and cleanup pending; it does not falsely claim the file metadata or physical object was removed.

Only the existing independently qualified exact-generation retention authority may physically delete. Cancellation is not cleanup qualification. Pending analyses/validators, unresolved writers, signed capabilities, payment evidence, live references and replaced/ambiguous generations still require that authority's independent checks. No finality is fabricated and no signed capability is revoked by assertion. Cleanup stays disabled, so canceled bytes are retained intentionally.

Final audit additionally found a flag-off browser upload reconciliation `.remove([objectName])` fallback. It is removed; unknown registration now stays unresolved regardless of flag, and the immutable path cannot be treated as physically absent/reusable. All native path-only calls found in the corrected workflow are removed or unreachable (PATH-AUDIT.md). New application and captured legacy clients cannot get a path-bearing removal claim from the corrected database, even with old feature flags. Legacy Guest claims return zero rows; unknown staged-upload state returns pending/retryable without granting Storage catalog access or adopting ambiguous bytes. Legacy finalize never erases file records after a catalog 404. The existing Package 1 coordinator's legacy port remains unchanged behind a hard false verification gate, independent of flags. The generic testable executor has no production caller. The exact-version provider and CP03A protections remain unchanged.

## Authorization and workflow matrix

| Actor/state | Verified outcome |
|---|---|
| Active owning Registered Customer, eligible unlocked/unsubmitted draft | Durable cancellation accepted; repeat idempotent; new upload admission rejected |
| Other Registered Customer | Rejected 42501 |
| Branch Admin / Super Admin through customer cancellation contract | Rejected 42501; existing Manual/business authority unchanged |
| Service with verified service-role context | May close already accepted eligible cancellation logically; receives no deletion authority |
| Locked, paid, actual active/completed order or linked file | Protected; state/evidence retained |
| Guest / Manual | Current Guest/Manual workflow/retention tests pass; legacy Guest physical dispatch quarantined |
| Owned processing analyzer | Canonical canceled release allowed once; wrong worker rejected; no financial/claim replay |
| Shared object reference, unresolved writer, historical upload capability | Evidence retained; shared-reference classification fails closed; no deletion |

All five actual service identities are covered: B&W, Colored, Book Binding, Photo and Tarpaulin. Coverage includes empty draft cancellation, accepted upload, completed analysis, queued/processing analysis, Tarpaulin DOCX/generated preview, repeated closure, protected active/completed orders and retained cross-role shared references. Real independent PostgreSQL sessions verify cancellation blocks competing upload admission (55P03 while locked, 55000 afterward) and payment blocks cancellation (55P03 while locked, protected afterward). No duplicate payment and no financial mutation replay occurred. Existing exact-generation/replacement/ambiguity tests run within the retention suite and application/Python safety tests. There was no real Storage DELETE or provider call.

## Verification

Acceptance database: `swiftpress_retention_cancellation_acceptance`, cloned from the untouched isolated Package 2 template, Docker network none. Only the final payment, creation and three cancellation migrations were applied: 5/5. Tests roll back; final profile/file/payment/claim counts are zero. All seven CP03A gates and both retention controls are false.

| Permanent database test | Passed | Failed |
|---|---:|---:|
| 216 / 239 | 38 / 34 | 0 |
| 256 / 257 / 258 | 88 / 49 / 21 | 0 |
| 259 / 260 / 261 / 262 | 43 / 30 / 20 / 23 | 0 |
| 263 unchanged | 10 | 0 |
| 264 cancellation safety | 58 | 0 |
| 265 current collection fixture | 24 | 0 |
| 266 legacy quarantine | 15 | 0 |
| Required/current total | **453** | **0** |
| Additional unchanged 233 | 38 | 0 |

Clock-sensitive 257 ran serially against the final chain. verification-summary.json selects the final result for each test; earlier failing attempts are retained rather than overwritten or counted as final passes. Python: 153 passed, no failures/skips. Application: 162 passed, 1 unchanged baseline failure, no skips (163 total). New application safety coverage is 19/19 (the final rerun includes two flag-state upload reconciliation cases; upload-safety-tests.txt) and new Python cancellation coverage is 8/8. TypeScript, scoped ESLint and git diff --check passed; final-checks.json records exit codes. Real-session concurrency and all 16 migration drift guards pass.

Test 218 remains unchanged at 17 passes / 6 failures. Investigation confirms that its collection fixture is Confirmed, whereas the existing authority permits collection at Ready for Claiming. With only the fixture brought to Ready in a rolled-back comparison, all original 23 assertions pass. Permanent 265 preserves those financial assertions and adds explicit pre-Ready rejection: 24/24. Deposit 500.01 + remainder 500.00 = total 1000.01 and receipt idempotency remain correct. No financial implementation changed. This is an obsolete fixture, not evidence that collection should be allowed earlier.

Historical tests 180, 213, 234�238 are not claimed passing: some abort due to raw unonboarded/inactive Guest branches or post-expiry writer fixtures; 180 additionally has four fixture/parent-visibility failures. Their complete output remains in database-tests-180-213-233-234-235-236-237-238.json and verification-summary.json. Current onboarding/workflow equivalents are exercised by 260�264. After the final browser fallback removal, the affected upload-context/removal/Guest suites were rerun: 54/54, no failures or skips (affected-application-final.txt). These overlap the broader application run and are not added to its total. The final 19/19 safety run also overlaps it, with two new upload-mode cases.

The application failure is the unchanged Manual accordion source-regex assertion at manual-workflow.test.mjs:203; neither that test nor component was modified. This remains a documented baseline limitation, not a waived new assertion.

## Performance and remaining limits

Package 2's seeded idle simulation remains 23,040 to 9,600�9,604 database requests/day across two workers (58.3% reduction), simulated pickup below 30 seconds and recovery below 60 seconds after lease expiry. This is NOT measured production improvement. Worker polling, recovery, heartbeat and lease source are unchanged by cancellation. No read policy, claim function, index or financial-read body changes in these three migrations; they add no polling or successful-path Storage calls. Existing Package 2 read/recovery EXPLAIN ANALYZE/BUFFERS evidence remains unchanged in ../backend-package2/read-plans.json and recovery-plans*.json. Existing creation correction counterbalanced performance evidence also remains unchanged. No new claim of production latency improvement or statistical cancellation latency neutrality is made; end-to-end hosted latency and region/memory hypotheses remain unverified.

The isolated current baseline has **43 public base tables**, and the final database also has 43. This corrects the older 41-table handoff statement without rewriting its historical evidence: committed MR04 already adds interbranch_stock_requests and interbranch_stock_events. This correction adds zero tables.

Limitations: legacy unregistered Guest staged bytes remain pending independent discovery/qualification; an ambiguous path is deliberately not adopted or deleted. Physical cleanup/provider integration, live browser QA and production performance are not accepted by this local work. Baseline Manual UI and obsolete historical fixtures remain as above. No new destructive authority is proposed. Architecture must review the service-only logical exception, authority reduction and deliberate legacy-dispatch quarantine before Human integration. Destructive cleanup must stay disabled through that review.

No staging, commits, pushes, merges, rebases, hosted changes, deployments, live QA, Azure configuration changes or cleanup activation were performed.
