# SwiftPress — Revised Correction #2: All physical-package inventory movements

**Human direction, 2026-11-11:** ALL movements causing physical-package inventory to become Unverified must be addressed. Automatic package accounting must apply across movement types. Work **only** on `module-package-provenance-review-20261111`. Do not modify `database-architecture`, hosted Supabase, Vercel, Azure, or immutable previously applied migrations without a separate passed release gate and Human closure.

## Acceptance principle (not a fabricated certification)

Whenever SwiftPress knows the physical configuration, the same authorized stock movement must atomically maintain the quantity ledger **and** the package ledger, including original capacities, unopened counts, and opened contents. A mere total such as "500 sheets" cannot establish "one unopened ream" if opened packages are possible. The system must request exact real-world physical evidence where needed, and must **never** call unknown package contents Verified. An Unverified historical scope remains Unverified until a legitimate full physical count is entered. An observed zero stock can reset to a verifiable empty epoch only if the stock movement itself is authorized.

## Complete inventory transaction matrix

| Type | Required path | Evidence and failure behavior |
| --- | --- | --- |
| `automatic_deduction` | Existing package FIFO/partial deduction integrated with successful authorized print release | On Verified scope, deduct exact used base units and retain batch accounting; if scope is already Unverified, do not create fictional packages or silently certify; preserve existing print-release governance while Architecture resolves the unverified-stock policy |
| `manual_restock` | Protected physical-unit restock, already package-aware for trusted reporting-unit receipts | Append actual unopened packages only when validated reporting unit, conversion and positive whole count prove the physical receipt; loose units or old Unverified scope require exact physical evidence/reconciliation |
| `manual_adjustment` (increase) | Protected evidence-backed adjustment and matching package reconciliation | Actual opened/unopened post-adjustment groups required; both stock and package ledger commit together, or neither does; no quantity-only bypass |
| `manual_adjustment` (decrease) | Protected evidence-backed adjustment and matching package reconciliation | Compute optional proposal from trusted batches; operator verifies real contents; handle all-stock-to-zero as exact empty state; no quantity-only bypass |
| `system_adjustment` | Restrict to documented authorized maintenance operations; account for or explicitly clear any affected physical package groups | Zero resets must leave an empty, traceable epoch; nonzero changes require protected exact package evidence or a specific approved exceptional policy; prevent arbitrary automatic Verified changes |
| `transfer_dispatch` | Source branch records exact selected unopened and opened physical packages | Under one locked atomic stock movement, remove physical packages from source and bind immutable manifest to transfer ID and operation; Unverified source cannot certify itself |
| `transfer_receipt` | Destination branch confirms exact received manifest | No second quantity credit for the atomic-v1 already-settled transfer; move package provenance into destination exactly once; an Unverified destination needs a complete physical count, not just an incoming manifest |
| `transfer_return` | Protected return/exception settlement with exact returned package provenance | Distinguish returned packages from quantities written off or received; prevent double-credit, replays, and synthetic reopened/closed packages; conservatively block Verified claims without evidence |

Other operations (threshold edits, inventory queries, cancellations, notifications and unchanged-quantity reconciliation) must not destroy package verification merely because a UI refresh occurred. Photo-paper has a separate physical sheet/partial-area accounting contract and must be handled without pretending its units are the standard ream schema. Non-package items retain their established stock behavior.

## Source evidence: verified production audit

The live `swiftpress_inventory_packages.observe_ledger()` trigger maintains trusted restocks and automatic deduction. For other movements it has `ELSE s.verified:=false`. Live inventory on November 11 showed 49 Verified of 51 tracked scopes; the two Unverified were A4 Bond Paper at Main Branch and STALL 10. Main Branch held 4,343 base sheets vs 3,843 current-epoch package contents; STALL 10 held 499 vs 1,999. The November 10 500-sheet transfer and STALL 10 1,000-sheet manual decrease explain the current arithmetic divergence. Do not repair those old counts by adding imaginary packages.

## Scope of current branch modifications (post-human expansion)

1. Super Admin ordinary stock-only adjustment path rejects tracked standard packages and separately tracked photo paper. For standard packages that are already Verified, the UI requires actual post-adjustment package evidence and calls the existing protected atomic adjustment + reconciliation RPC. For Unverified stock, it directs the operator to Verify Existing Packages before adjustment. **This is a first safeguard, not complete coverage**.
2. The new read-only protected source-package choices RPC returns `package_tracked` independent of `eligible` so already-Unverified source items cannot bypass checks. The Branch Admin server action blocks legacy stock-only approvals for tracked items. **This is only an application gate; direct calls to the existing `decide_interbranch_stock` RPC remain a release blocker**.
3. The existing protected source-manifest / destination-confirmation candidate remains draft and unmerged. Its SQL changed after the earlier 33/33 pgTAP run; previous 275/275 observations must not be presented as proof of the altered SQL.
4. New regression checks and their CI job cover the application guards and their protected RPC contract. They do not prove real PostgreSQL concurrency or full coverage.

## Mandatory remaining work before full implementation can be called complete

- Enforce no quantity-only bypass for tracked movements **inside protected PostgreSQL authority**, including direct authenticated invocation and legacy transfer APIs, not only in browser/Next.js.
- Handle `transfer_return`, old dispatch/receipt and settlement/exception paths; design exact physical manifest reuse for returned contents and test split/opened/mixed-capacity groups.
- Review all `system_adjustment` producers: preserve trusted empty-reset behavior and resolve nonzero movements without invented packages.
- Cover legacy and new manual adjustment RPCs, all restock paths, customer printing deductions and photo-paper accounting without disturbing existing business correctness.
- Add durable and authorized receipt discrepancy reporting; keep mismatched stock Unverified/pending rather than silently accepting it.
- Prove multi-session isolation, deterministic lock order, idempotency, role/ACL protection, missing/old contracts, stale versions, direct RPC bypass attempts, and exact balance-to-package reconciliation.
- Re-run only the regression/database suites affected by new code and obtain the consolidated Architecture release decision. Historical CI replay blockers remain explicit; do not conceal or rewrite applied migrations.
- No production merge, migration application or deployment before PASS and authorized Human Git/release closure.

**Status:** implementation in progress on dedicated branch. This file defines full acceptance scope; it does not certify that all movements are already implemented or that the branch is production-ready.
