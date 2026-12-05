> Current release update: the Human authorized deployment on December 5. The corrected application/services and twelve migrations are hosted. See [deployment evidence](reliability-deployment-evidence.md). The local-review record below preserves its original checkpoint. A live readiness defect added finding F43 and was corrected in 150e28f.

# System reliability correction: local review handoff

Branch: `system-reliability-correction`. Baseline: `c1fdda16ec88cd0ec6b87903fa76852f5131545e`.

The confirmed-defect corrections and documented local verification are complete. The ledger retains the original 34 findings plus eight defects found during implementation. It distinguishes corrected defects, preserved contracts, historical unknowns and outstanding hosted acceptance. This package is uncommitted, unpushed and undeployed; it does not claim that every possible failure has been eliminated.

## Resulting behavior

- Temporary backend failures no longer masquerade as an ended Guest session, inactive account, expired password link or bad claim PIN. Required identity, scope and malformed-contract checks still fail closed.
- Allowlisted safe reads have bounded recovery. Auth/RPC, upload, validation and payment requests have explicit deadlines. Uncertain writes reconcile authoritative state; financial writes and file bytes are not automatically replayed.
- Guest retry obtains fresh server data. Quotation recovery preserves files/preferences, hides inconsistent prices and blocks payment until current authority is established. Upload controls remain disabled while recovery is unresolved. The reproduced first-artwork Tarpaulin transition now reaches the protected current quotation.
- Shared-cookie account changes hide the previous account's view and resolve the new account's protected destination, including customer-to-admin changes. Foreground authorization checks cover workspaces without live topics. Independent same-account device sessions survive local logout elsewhere.
- The Human retained account-wide cancellation of all unlocked customer drafts on logout. Another device can therefore lose such a draft while retaining its Auth session; this approved business rule was preserved.
- Public branding uses the existing anonymous read authority, avoiding an unrelated authenticated token-refresh dependency. Request caches remain limited to one server render; no cross-request authorization cache was added.
- Staff directory reads use bounded concurrency and retain verified-email recovery authority. Upload limits respect the actual private bucket cap. Manual analysis completion acknowledgement loss uses a narrow service-only state contract.
- Analyzer/Validator readiness distinguishes process liveness from dependency readiness. Closed diagnostic categories avoid credential or arbitrary provider-error leakage. Preflight checks configuration shape without printing secrets.

## Database and performance

Twelve additive migrations retain applied history. The qualified rebuild covers 334 migration definitions and ends at 43 public application tables and 608 public functions. No migration journal entries were fabricated. Fresh rebuild qualification uses pinned historical dependency order, not an assertion that raw filename ordering works.

Queue reads and estimate recalculation materialize the two FIFO lists once. The mutation retains the branch advisory lock, fairness, capacity, processing slots, productive opening calculations and authoritative estimate writes. Dashboard insights avoid computing the complete financial report. Two operational RLS predicates reuse the same branch-access result within a statement only when the helper argument exactly equals the current branch. Other arguments retain their original helper call; policy modes/roles, explicit queue WITH CHECK, grants, memberships and helper bodies remain unchanged.

Balanced local measurements, each with its own scope:

| Operation | Before median | After median | Reduction |
| --- | ---: | ---: | ---: |
| Guest B&W configuration read | 4589.57 ms | 945.37 ms | 79.4% |
| Dashboard schedule read | 840.50 ms | 237.99 ms | 71.7% |
| Isolated counter confirmation | 11005.13 ms | 1493.02 ms | 86.4% |
| Branch dashboard policy evaluation path | 470.56 ms | 107.54 ms | 77.1% |

These are separate local comparisons, not cumulative improvements or hosted latency guarantees. Some successful staff navigations took approximately 13-14 seconds during simultaneous local browser load. Representative hosted load and latency acceptance remain necessary.

## Verification completed

| Check | Result |
| --- | --- |
| Complete Node inventory, including guarded disposable-DB integration | 153 files; 1683 passed, zero failed/skipped |
| Permanent database tests 268, 303-310 | 432 assertions passed in an independent populated clone |
| Fresh qualified lineage tests 304-310 | 352 assertions passed |
| Analyzer default inventory | 576 passed; 10 explicit opt-in cases qualified separately |
| Analyzer qualification across batches | 586 unique cases, including capacity, long continuation and three actual DB races |
| Validator | 139 tests plus 10 subtests passed |
| Final application production build and TypeScript | Passed |
| ESLint on 55 changed/new TS/TSX files | Passed |
| Final concurrent protected browser loads | 81 passed: staff normal tokens, staff forced refresh and Registered Customers |
| Counter cash / counter GCash | Four service confirmations per method; all eight duplicate and stale-request checks passed |

Each final browser run used three independent contexts, nine tabs and three rounds against real local Auth and protected database reads. Checks cover old-view removal, cross-role protected landing, independent logout and token refresh after the final database corrections and synthetic queue growth. Full report reads also passed across three sessions/nine requests. These are headless browser contexts with explicit foreground events, not physical devices.

Earlier recorded production-build checkpoints cover five Registered, four Guest and four Manual service journeys, actual managed uploads/validation and six lost completion acknowledgements across the three document processors. The final eight payment confirmations took 1846-3596 ms. PayMongo was not disabled by this correction. The Human reported that the PayMongo provider was temporarily unavailable, so live PayMongo acceptance was not exercised; no real payment was charged. The integration remains present, with a 15-second checkout request deadline and no automatic financial retry. Test event handoff does not establish real broker delivery.

The original 18 Node failures are retained with current dispositions in [the test disposition](reliability-correction-test-disposition.json). Historical release assertions remain pinned to their approved commits; current contracts have separate checks. No failed test was silently skipped. CI definitions now discover the complete unit inventory; hosted GitHub execution remains pending. Database opt-ins retain explicit private-target guards.

A local fixture-DDL collision caused 55P03/57014 during a payment rerun. The harness was moved to an independent database clone before final testing. The retained upload was authoritatively reconciled with exactly one file and no byte resend. Original failure evidence remains available. A Docker-socket/root harness was rejected by automatic review; the real database race tests instead passed through an isolated native Python environment using the existing host Docker CLI, without changing socket permissions.

## Remaining acceptance and limits

- Architecture review, Human-controlled Git closure, deployment and hosted database application remain separate under AGENTS.md. Applied migrations were not edited.
- Roll out the compatible application first, then additive database contracts in approved dependency order. Verify provider bindings/readiness, active roles, branch scope, recovery, quotations, all enabled payment methods and hosted latency before release acceptance. Review rollback compatibility before applying database changes.
- Hosted preview/provider credentials, Azure cold-start policy, actual broker delivery, provider outages, representative load and physical-device/native browser events are not established by local tests. No hosted configuration or capacity setting was changed.
- The original trigger for the retained dead-letter event and an earlier authorization event cannot be reconstructed from available historical evidence. No queue message was consumed, replayed or deleted.
- Historical expired analysis residue remains a controlled operational disposition, not automatically deleted or labelled active failure.
- Required authority still fails closed during an outage. Existing Photo/Tarpaulin concurrency and payment/security boundaries remain authoritative. Shared browser cookies represent the current account across tabs; this correction recovers safely when that identity changes.

The machine-readable [finding ledger](reliability-correction-status.json) records individual status and scope. Evidence and ignored harnesses are retained under `C:/Users/nicole osorio/AppData/Local/Temp/swiftpress-audit-c1fdda1-20261203` and `qa-local-evidence/system-reliability-correction`. Credential files are excluded from the review package.

All 28 historical QA containers paused for this task were restored to their recorded running state. Task-owned test services and the local production server were stopped; no volume was deleted. Restoration establishes prior running state, not a fresh health certification of historical environments.

A subsequent [read-only hosted configuration verification](reliability-hosted-configuration-verification.md) confirmed current platform access, live baseline, database/storage settings, production CORS and service liveness. Secret equality, hosted Auth settings and full release acceptance remain unverified; no hosted configuration was changed.
