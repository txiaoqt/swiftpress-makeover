# Logout and cancellation failure investigation — December 9, 2026

Investigation on `system-reliability-correction`, baseline `709daed7b8e6c50795b4d9c91512ac1613a05010`. This report makes no implementation, hosted mutation, deployment or complete-system acceptance claim. The existing local preference-save package is preserved.

## Confirmed logout failure chain

Read-only Supabase logs for project `ybsxpfqkniikufbxotup` show two authenticated `cancel_registered_customer_drafts_for_logout` requests returning HTTP 500 at 09:25:13 and 09:25:34 UTC (17:25 Philippine time). Both have SQLSTATE `57014`, `canceling statement due to statement timeout`. Database context places the failure in the logout function's initial `FOR ... SELECT`, through `customer_order_accepts_exit` and `swiftpress_customer_exit.eligible`; one also records `current_user_role` during startup. This establishes the failing stage, but does not establish the execution plan, individual lock waits or exact distribution of time among nested RLS/helpers.

The screenshot clock is approximately 17:35 PHT. These requests precede it; a browser request/digest identifier was not available to prove that a particular request produced that screenshot. Nevertheless, the deployed source has the exact mechanism that produces this boundary after such a failure:

1. `lib/auth/customer-sign-out.ts` requires cancellation before authentication revocation when the registered lifecycle is enabled.
2. `lib/order/registered-customer-logout-cancellation.ts` throws on an RPC error, malformed response, transport failure, unresolved backlog or authentication failure. It allows three batches of ten, with a five-second per-request deadline and fifteen-second overall deadline.
3. Both customer forms (`components/layout/customer-account-menu.tsx` and `components/layout/customer-header.tsx`) directly invoke the server action, without an action-result recovery state.
4. The rejection reaches the generic `app/error.tsx` page. Its retry rerenders the route; it does not resubmit the failed logout operation.

Keeping authentication while required cancellation is unconfirmed is deliberate protection, consistent with the Human-approved account-wide cancellation rule. Turning that outcome into a generic full-page failure is the recovery defect.

The deployed SQL selects every matching customer/order-type row through an opaque nested eligibility function before its limit; the outer query does not explicitly narrow status to `draft` / `payment_pending`. Its remaining-work query repeats the eligibility predicate. The existing customer/status index is present. Narrowing candidate work is a correction candidate, not a proven performance fix until tested under the actual function owner/RLS context with representative history. Increasing timeouts alone would not establish a fix.

`pg_stat_statements` reported four completed matching RPC executions, mean 400.57 ms and maximum 1189.87 ms. These completed-call statistics do not disprove the failed requests and must not be presented as their durations. A separate Auth logout succeeded at approximately 17:53 PHT; this is not evidence of a universal Auth outage.

## Other established failure/recovery areas

| Area | Evidence and effect | Required correction / verification |
| --- | --- | --- |
| Customer logout recovery | Expected cancellation/auth failures reject the action and replace the page. | Return a safe recoverable result, show it at the logout control, retain necessary authentication, and retry the operation explicitly. Preserve redirect exceptions. |
| Pending/duplicate logout | Neither customer logout form disables submission while pending or presents pending state. | Block duplicate submissions in the same control and test rapid clicks. Database locking/idempotency remains authoritative across tabs/devices. |
| Expired or already-cleared session | Cancellation is attempted before sign-out; `require_customer()` rejects absent customer authority. | Verify already-signed-out and expired-session handling without treating transient verification failure as permission to skip required cancellation. No live user was signed out for this investigation. |
| Staff logout | Branch Admin and Super Admin actions ignore the returned `auth.signOut` error and always redirect. | Check the returned result, expose retry on failure, and verify that redirect does not falsely imply successful revocation. |
| Bounded cancellation continuation | A backlog beyond three batches, or non-progressing response, deliberately rejects the action. | Retain truthful completion semantics; verify recoverable continuation rather than throwing into the page boundary. Do not silently skip account-wide cancellation. |
| Cancellation versus older cleanup tombstones | 42 database failures in the inspected window: `55000`, `Abandoned cleanup identity permanently retired`. The stack identifies `finish_customer_order_cancellation` updating `order_submissions.status='expired'`, rejected by `cp03a_guard_cleanup_tombstone`. | Add narrowly authorized compatibility between terminal cancellation and existing retirement authority, with paid-order protection, immutable identity, cleanup ownership and no resurrection preserved. Reproduce overlap before changing the guard. |
| Verification gap | All 14 existing logout tests pass. They explicitly assert rejection for provider, backlog and Auth failures; they do not render the logout forms/error boundary. | Add real form recovery and duplicate-submit coverage, plus realistic query/RLS and retirement-overlap fixtures. Preserve existing security assertions. |

Read-only state inspection found 20 Guest (`walk_in`) exit sessions with existing older cleanup tombstones, all still attached to submissions whose status is `draft`: 19 exit sessions were `active`, one `reconciling`. These are 20 overlapping records, not 42 distinct affected orders. The 42 logged failures are attempts. This evidence establishes a state-machine compatibility defect; it does not establish that files remain physically stored, because no storage-object existence/deletion audit was performed here. No records, files, sessions or provider settings were changed.

## Other database errors reviewed

Window: December 9, 2026, 00:00–10:30 UTC (08:00–18:30 PHT), based on retained Supabase logs.

- Three `P0002` B&W preview-unavailable errors. The Registered review route throws on any preview RPC error, so unavailable/stale preview can reach a generic boundary. The reason those three previews were unavailable is not established from these logs.
- Two Manual closure `PT409` errors, `Terminal request meaning is immutable`. The Manual action wrapper returns an operation error result. The database rejection protects request identity; whether the caller reused an identifier incorrectly needs a specific reproduction and is not classified here as a database defect.
- One `55000`, `Validated document files are required`. This is an intentional validated-file contract rejection. The separate, already completed local prevalidation preference-save package addresses early Save through an additive contract; it is not deployed.
- Two SQL syntax/column errors originated in `supabase/dashboard-query-editor`, not application requests. Excluded from application-defect counts.

Supabase issue checks reported complete security/performance/health coverage, including generic existing security-definer and multiple-permissive-policy advisories. These advisories alone neither explain the logout incident nor authorize changing protected ownership/RLS. Vercel's queried error/fatal production window (09:32–10:22 UTC) returned no entries; it excludes the confirmed 09:25 failures and is not evidence that no failure occurred. A first exact-one-hour request was rejected by retention validation and was not counted as a clean log result.

## Remaining verification boundary

The logout failure stage and recovery defect, staff error handling gap, and cleanup-tombstone conflict are established. Exact performance correction, cross-tab/session-expiry reproduction, storage reclamation confirmation and resolution of every other logged business rejection remain open. No claim is made that every possible system error has been found. Investigation queries were read-only, and the production cancellation function was never invoked against a real customer by this investigation.

Focused local check: `node --test lib/auth/customer-sign-out.test.mjs` — 14/14 passed. The first sandbox attempt was blocked by child-process `EPERM`; the authorized retry completed successfully. No source patch was needed or made for that test result.
