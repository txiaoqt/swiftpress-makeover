# Analysis attempt reconciliation correction ? December 5, 2026

## Observed failure and source evidence

The reported Registered Colored Print draft retained a valid uploaded file. A read-only hosted query showed its sole analysis completed on December 5 at 08:03:57 UTC (16:03:57 Philippine time), attempt count 1, without an analysis error. This establishes successful processing, not the precise ordering of browser callbacks in the screenshot.

The source allowed automatic admission from initial/local idle state before the protected observer read completed. Encountering a stored attempt marker scheduled a recovery warning in a microtask; that callback could outlive a newer observation. Successful action acknowledgements also assigned queued locally even if the observer had already seen completed. These browser transitions were not evidence of a failed backend job.

## Correction

- Automatic Registered admission starts only from a protected idle observation for the matching draft/file set, including the existing validation handoff. Local idle state alone no longer initiates it.
- A saved attempt marker requests bounded, owner-checked reconciliation through the existing idempotent recovery gate. It does not declare failure or force the user to restart successful analysis.
- Registered attempt keys include the verified customer identity supplied by the server, draft, service and exact file set. Workflow/component identities also include that customer. The customer identity is a consistency fence, never an authorization grant.
- Registered readiness, admission and recovery actions optionally check the originating customer against the currently verified customer before accessing the draft or Analyzer. The corrected uploader supplies that identity, including scheduled recovery calls. Existing database ownership checks remain in place.
- Manual-order attempt keys include the initiating staff identity, draft and exact pending file set. A retained Manual marker first reads protected live status; completed/queued work is adopted without another admission. Automatic Manual requests discard replies after their effect is replaced or unmounted.
- Unmounted/replaced uploaders invalidate pending analysis continuations. Late action replies do not regress verified completion to queued or display a stale failure. Verified progress/completion clears earlier analysis errors while retaining unrelated upload/removal errors. Guest completion/progress clears earlier recovery messages too; an explicit expired Guest session still redirects to the session-ended page.
- A legacy Colored reconciliation-pending marker is moved only for the server-authorized current draft into its account-scoped key. Pending semantic calibration reconciliation remains fail-closed; an ordinary old pending marker is not imported.
- Existing finite dispatch-recovery budgets remain. An idle request whose recovery budget is exhausted retains an explicit Retry action. There is no new background polling loop.

## Preserved contracts

This is an application correction with no database migration, table, grant, provider configuration, queue/worker change, payment change or account-isolation redesign. Same-profile Chrome tabs still share the signed-in account. Every backend analysis retains its existing file/analysis identity. Account-wide draft cancellation on logout remains unchanged.

## Verification

The focused executable component/action/observer tests cover successful completion with old markers for Registered and Guest B&W, Colored and Book Binding; late ready/unavailable acknowledgements; late failed reconciliation; unmount while readiness is pending; distinct account keys; rejection of mismatched account actions before draft RPC/Analyzer access; idempotent admission; and preservation of pending Colored reconciliation. The existing Colored fixture now emits its authoritative initial observer projection before expecting automatic admission, matching the corrected trigger; its protected assertions remain.

- Complete Node unit/browser-fixture inventory: 1,702 passed, zero failures, cancellations or skips across 153 files. The pre-existing guarded disposable-database integration file remains a separately reported suite; no database implementation changed here.
- Focused component/action/observer/session-boundary batch: 42 passed. Manual workflow/retry batch: 25 passed, including retained completion, unmount and initiator-isolation assertions. Existing automatic-handoff and pending Colored-reconciliation selection: 8 passed.
- Focused ESLint: zero errors and zero warnings across all six changed application files. Final standalone TypeScript (`tsc --noEmit`): exit 0.
- Final production build, completed December 7: native exit 0, with BUILD_ID and routes manifest present; compilation, TypeScript and all 58 static pages completed. Before building, SHA-256 verification matched all 1,489 reviewed source files in the workspace and isolated same-drive build copy. The build used offline provider placeholders and fixture fonts, so this verifies compilation and rendering compatibility, not live provider availability. A temporary-copy workspace-root warning does not indicate an application failure.
- `git diff --check`: passed. Test, lint, build and TypeScript evidence is retained locally under `qa-local-evidence/system-reliability-correction/`. The task-owned build copy is archived outside the workspace after verification so it cannot enter future workspace TypeScript scans.

No hosted deployment is claimed by this document.
