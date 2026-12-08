# Order preferences, staff attribution and timestamp correction

Status: local candidate on `system-reliability-correction`; Human/Architecture review and Git/deployment closure remain separate. No hosted migration or deployment is part of this implementation turn.

## Approved behavior

Manual draft detail shows the name associated with the immutable initiating Branch Admin profile ID, including when another administrator handles the draft. It does not substitute the current viewer or a branch's replacement administrator. The additive protected read includes the name; the application also accepts the prior contract during application-first rollout.

Recorded creation instants remain unchanged. Manual drafts, customer order lists/details and Guest tracking use Philippine time (`Asia/Manila`), including seconds. Existing staff order timestamp formatting also includes seconds. UTC storage and draft-creation versus order-creation semantics are preserved; no historical timestamps are rewritten or inferred from a browser clock.

Lamination is unavailable for new Registered, Guest and Manual finishing selections. Application validation and all affected protected setters reject it. Historical order/locked configuration displays, prices, inventory and release evidence remain intact. Photo and Tarpaulin options and analyzers are unchanged.

For B&W, Colored and Book Binding, validated files permit preferences to be selected and saved while analysis is pending. Nine additive preferences-only reads retain existing actor, branch, submission and file checks. Existing costing and payment-lock reads retain complete-analysis requirements. One narrow Book Binding file SELECT policy permits its protected configuration owner to read the requesting customer's own eligible draft files; browser grants and general profile access are not extended.

When complete analysis meets saved preferences, quotation calculation is attempted once for that authoritative scope through the existing protected costing routines. Failure permits explicit retry and does not start a loop. Changed selections/files invalidate the displayed quotation; Manual completion ignores a response superseded by edits or file replacement. Payment remains subject to the existing authoritative quote and locking requirements. Legacy document configuration URLs open the corrected unified workspace after protected access checks.

## Compatibility and rollout

The candidate migration is `20261208160000_document_preferences_and_manual_staff_identity.sql`. Applied migrations are untouched. No public application table is added. Protected ownership, grants, settings and installer memberships are checked/preserved, with bounded installation lock/statement timeouts. Source baselines are pinned to prevent applying over unexpected hosted changes.

Deploy the compatible application first, then apply the additive database migration after review. Only missing-function codes `PGRST202`/`42883` permit fallback to the prior configuration read. Other errors and malformed present responses fail closed. Before migration, the old backend continues to require analysis; the application preserves that limitation rather than claiming early saving succeeded.

PayMongo/provider configuration, payment authority, pricing, queue/release rules, active-order protection and cleanup controls are unchanged.

## Verification evidence

Permanent database Test 313 covers all nine document-service/actor combinations before analysis, creator attribution, retired Lamination, ownership isolation, internal-engine grants, complete-analysis quote/payment gates and latest-choice costing after analysis. All 41 assertions passed in a rollback-only disposable local database.

Existing Test 261 passed 20 assertions with the candidate migration, including Guest finalization and Manual Cash at Counter confirmation. A second rollback-only execution using GCash at Counter passed all 20 assertions.

The focused application tests and actual React/Chromium checks cover Save-state behavior, pending-analysis saves, fail-closed errors, timezone independence, old-contract fallback, legacy links, bounded quotation requests, explicit retries and stale-scope responses. Broader unit, type, lint and build results are recorded in the ignored `qa-local-evidence` artifacts. The broad unit run's unchanged inventory-browser timeout is retained in evidence; its unchanged isolated rerun passed all 17 tests. No live customer order, provider payment or production data was mutated.

Final mechanical results: 1,802/1,802 Node unit tests across 160 files passed in a fresh serial run, with zero failures/cancellations/skips. The unrelated guarded database-worker integration is outside this package. Final TypeScript, focused lint and whitespace checks passed. The isolated Linux Node 22 production build passed compilation, TypeScript and route generation with the locked dependencies and offline placeholders; BUILD_ID and routes-manifest artifacts were captured. All 481 production build input hashes matched the local source. Git merge, hosted migration, deployment and live authenticated acceptance remain separate.
