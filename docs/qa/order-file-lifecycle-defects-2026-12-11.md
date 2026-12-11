# Customer testing: file removal, upload recovery and mobile layout

Investigation date: December 11, 2026 (Asia/Manila).
Status: confirmed corrections implemented locally on `system-reliability-correction`;
verification below. No Git closure, deployment, hosted migration or physical deletion
was performed for this package. Architecture review and hosted acceptance remain separate.

## Evidence and causes

1. **Removing an invalid file after saving preferences is falsely protected.**
   The reported B&W draft `bbe72fe4-ecdf-4702-b723-82b0540c365e` remains an
   unlocked draft with 14 quotation lines. Its invalid uploads have no analysis
   rows. The deployed `customer_draft_file_removal_core` rejects any document
   submission with quotation or finishing rows. The application's fallback,
   `prepare_customer_analyzed_file_removal_core`, requires completed analysis for
   the particular file. An invalid file therefore satisfies neither removal
   path, even though the customer never locked the order for payment. The UI
   interprets the generic `protected` result as having moved to the next step.

2. **Successful logical removal produces an indefinitely blocked draft.**
   Draft `ab95a789-b6bf-4f33-a9c8-3ad92c8bd595` has zero active files. File
   `f4220002-b8b9-4921-984c-4f85a3270b55` was logically removed at 16:38:14 PHT
   with reason `customer_removed_before_proceed`. Its managed writer already has
   a resolved registration and a closed writer receipt. The upload-context read
   nevertheless classifies every row with this deletion reason as pending and
   sets the next upload slot to NULL. Database active-file and continuation
   triggers independently block the same reason. The current physical-finality
   contract intentionally retains retired metadata; waiting for row deletion is
   incompatible with that contract. The UI adds a second error by displaying
   "File limit reached" for a removal barrier, including at zero active files.
   Another related restriction allocates non-Photo sequence numbers only from
   1 through maximum_files, while historical rows retain a unique sequence.
   Correct replacement must preserve unique identities and enforce the limit
   on current file/reservation capacity, rather than consuming all future
   replacement opportunities with retained tombstones.

3. **The failed Colored upload encountered database lock contention.**
   Draft `6b50ea52-da47-48d0-97f8-865466aac661` has no active file. Attempt
   `182a8c7e-6623-45b1-b40e-c3b6c8e1b9e9` was admitted at 16:39:31 PHT and
   remains prepared/uncertain, without a writer generation or accepted Storage
   receipt. At 16:39:36.158, PostgreSQL recorded SQLSTATE 55P03 while
   `claim_managed_draft_write` called `assert_upload_open` and tried to lock the
   submission. At 16:39:36.969 it recorded SQLSTATE 57014 in
   `open_customer_order_session -> refresh_customer_draft_compatibility ->
   open_registered_draft_session`, with `current_user_role` in the context.
   Vercel independently recorded the draft GET failing session verification at
   16:39:36.134. The upload gateway erases exception distinctions and returns
   the same admission-unavailable response; the browser catches every managed
   upload failure, sets `operationState='halted'`, and disables selection until
   refresh. The timeout context establishes failed lock admission, but does not
   identify the original blocking transaction or prove every observed timeout
   involved the same row. No successful Storage write was recorded for this
   attempt; catalog absence alone is not a physical-finality claim.

4. **Book Binding controls can exceed their card on mobile.**
   An isolated Chromium harness used the unchanged real React Book Binding form
   and the existing compiled application CSS. At 320px and normal 16px root
   text, a nested fieldset and title/name inputs extend beyond their card.
   At 360px with 20px root text, the card ends at x=346 while those controls
   extend to x=411; enlarged text also reproduces the overflow at 390px.
   The 768px cases did not overflow. Grid children and nested fieldsets need
   explicit shrinkable sizing, with input and control groups bounded by their
   container. This is a layout defect, not a reason to disable accessibility
   text enlargement or hide controls using global horizontal clipping.

5. **The quotation banner exposes internal configuration language.**
   The customer draft page renders "approved provisional configuration" from
   `uses_provisional_configuration`. Removing this presentation must preserve
   the database flag, price snapshots, quotation validation and payment lock.

6. **The rejection reason is hidden for ordinary document uploads.**
   The PUP PDF was rejected as password-protected. The file-list component
   displays a detailed invalid-file reason only for Tarpaulin. Document
   customers see "Invalid" without the actionable reason. Expose only approved
   user-safe validation messages, never arbitrary backend error text.

## Required coordinated correction

- Distinguish saved preferences/quotes from a locked or submitted order. Permit
  owner-authorized removal of invalid files in editable drafts, preserving
  selected preferences and invalidating/recalculating authoritative costs as
  needed. Handle completed versus in-progress analyses explicitly.
- Separate logical removal from background physical cleanup in both context
  reads and protected continuation/admission checks. Keep original paths,
  generation fences, pending writer protections and cleanup evidence intact.
  Do not clear all pending-removal records, reuse historical identities, or
  enable a legacy destructive cleanup path as a workaround.
- Extend replacement allocation consistently across database contexts, capacity
  reservations, registration guards and strict application parsers. Keep
  Registered/Guest ownership and per-service active-file limits authoritative.
  Legacy uncertain writes require their existing conservative protection.
- Review the upload/session transaction lock scope and repeated compatibility
  reopening. Preserve authentication, activity protection and expiry rules while
  avoiding unnecessarily long competing submission locks.
- Give admission failures a closed, safe classification. Retry only proven
  rolled-back pre-write failures within a bound; reconcile durable state before
  any uncertain replay. Never replay an already claimed Storage writer, issue
  duplicate writes, or bypass generation checks to recover the UI.
- Present actual capacity, pending removal and uncertain upload as different
  states. Preserve validation/analysis/quote/payment blocking when authority is
  genuinely unresolved, with a useful recovery action.
- Correct responsive Book Binding controls in shared and role-specific paths;
  remove internal provisional text from customer presentation while preserving
  backend pricing semantics; display a safe invalid-file reason.

This requires application changes and a new additive database migration. Applied
migrations must remain immutable. Confirm the exact protected routine metadata,
grants and trigger scope during package review. No new application table is
inherently required by these findings.

## Verification required for closure

- Registered and Guest B&W, Colored and Book Binding: save before upload, save
  after a valid file, add an invalid file, remove only that invalid file, replace
  it, recalculate, and reach payment with the remaining valid files.
- Remove the only invalid file, then upload a valid replacement; repeat beyond
  ten lifetime attempts while maintaining the service's active-file limit.
- Preserve preferences, correct quote invalidation, analysis/file-set isolation,
  cross-account denial, multi-tab concurrency, active writer fences, paid/order
  locks, expiry and repeated/idempotent removal.
- Exercise Photo/Tarpaulin existing behavior and Manual paths touched by any
  shared transaction or component; do not silently broaden their contracts.
- Force the recorded admission/session contention and pre-write failures, plus
  lost responses after receiving/write start. Verify bounded safe recovery and
  no duplicate physical write or customer-triggered destructive deletion.
- Check 320/360/390px and desktop layouts, normal and enlarged text, keyboard
  controls, and readable totals/actions. Include both pre-validation and saved
  configuration forms.
- Run focused application/Validator/database tests and required compatibility
  checks, then review application-first/database-second rollout against the
  existing production schema. Live reproduction must use disposable fixtures,
  not alter the customer's retained test drafts.

Ignored local reproduction:
`qa-local-evidence/order-upload-removal-20261211/mobile-baseline.mjs`.


## Local correction and verification

The Human's instruction to solve/fix these confirmed defects authorizes this local
package. The additive migration is
`20261211100000_customer_document_file_lifecycle_recovery.sql`.
It preserves existing routine owners, signatures, grants, security settings and
role memberships; no application table, provider configuration, payment rule or
physical deletion capability is added. All seven predecessor routine signatures
matched hosted production in a read-only check on December 11.

- Unlocked invalid/unanalysed document files can use the protected logical-removal
  path after a quote/preferences exist. Removal invalidates stale costs, totals
  and calculation snapshots. Independent finishing preferences remain; completed
  analyzed-file removal retains its existing finishing invalidation semantics.
- Registered/Guest B&W, Colored and Book Binding contexts distinguish retired
  modern closed receipts from unresolved removal. The private helper requires
  exact registered identity, closed admission/writer/capability and the current
  approved managed-writer model. Unknown/legacy/uncertain receipts remain barriers.
  This is continuation eligibility, never physical-deletion authority.
- Document replacement identities increase monotonically across retained file and
  writer history. Contexts, managed registration and the file-limit trigger enforce
  the service's active-file limit. Existing parent-row serialization is retained.
  An optional document capability lets the compatible application read both the
  existing and corrected contexts. Photo and Tarpaulin branches retain their rules.
- Validator admission retries at most three times only for explicit PostgREST
  database rollback codes 55P03/57014, before acquiring the writer. Transport
  failures, malformed claims, authority failures and lost acknowledgments are not
  retried. Storage execution and the single-PUT browser contract are unchanged.
  Registered/Guest session opening similarly allows only one bounded retry of
  explicit rolled-back calls. Missing-contract fallback classifications remain.
- Upload UI offers an explicit status recheck after an uncertain failure and avoids
  claiming a capacity limit when removal is what blocks continuation. Document
  invalid reasons use a closed safe vocabulary. Customer provisional-configuration
  text is removed without changing quotation amounts/snapshots or staff disclosures.
- Nested Book Binding fieldsets, grid children and inputs shrink within their
  containers in Registered, Guest, pending-preferences and Manual forms. No global
  clipping, zoom restriction or hidden control is used.

Final checks:

| Check | Result |
| --- | --- |
| Complete Node unit inventory | 1,888 passed, 0 failed |
| Complete pinned Validator container suite | 149 passed, 10 subtests passed |
| SQL Tests 295/296/297/300/301/315/316/317 | 220 assertions passed |
| Concurrent replacement inserts with one slot left | One accepted, one rejected; ten active files retained |
| Real Registered/Guest React components + rebuilt production CSS | 24 width/text-size combinations; no control/document overflow |
| TypeScript, touched-file ESLint, production webpack build | Passed |
| Additive migration replay from unchanged local baseline | Passed after replaying the six already-deployed prerequisite migrations |
| Existing routine metadata, schema grants, installer memberships | Preserved by migration assertions |
| Hosted predecessor signatures | Seven checked; all matched |

Test 317 requires explicit disposable-local opt-in and rolls back synthetic
identities, receipts, model settings and temporary installer authority. Its receipts
are test fixtures, not physical-writer or erasure evidence. Test 297's capacity
expectation is updated for the explicitly changed document-service contract; its
security, exact-receipt, generation and cleanup assertions remain. The broad/narrow
policy optimization trial was rejected after regression detection. No RLS policy
rewrite remains in the correction.

## Remaining release and investigation limits

Application first, database second remains required; the application accepts the
pre-correction upload context. Deploying only the application does not activate the
new database lifecycle behavior. The Validator change is a separate Azure release:
its existing exclusive-writer image/model approval procedure must preserve existing
receipts and active uploads. Do not overwrite the coordinator's accepted digest or
mark historical writers safe merely to make a new image pass. No provider approval,
coordinator configuration or Azure image has been changed here.

The captured historical lock timeouts establish contention but do not identify the
original blocking transaction. Bounded recovery and concurrency tests verify this
package's behavior; they do not prove production load, provider outages or every
future lock holder cannot cause a failure. Hosted end-to-end acceptance, including
real file upload/validation/analysis/requotation/payment handoff, remains after
review and deployment. No claim of all system defects or all slow queries being
closed is made by these local results.

Ignored evidence: `qa-local-evidence/order-upload-removal-20261211/` (SQL TAP,
unit/Validator/build/lint logs, migration builder, concurrent-insert result and
mobile measurements). No customer's retained draft was altered by verification.


## Human-authorized production release review ? December 11

The Human explicitly authorized production deployment after the local results.
Release review verified production still uses source `d6b0728`, with all seven
predecessor routine signatures matching. No upstream code drift was found.

The deployed Validator is immutable image
`sha256:246b033dadc916864d29daa4a49c2a8bc954c9e311d41788f167d2d0db61dda9`.
The coordinator's pre-existing qualified-model digest is independently
`sha256:5f51c592368152de7707a757b863bce5d1b72dec787b024d5974eb12cf96bf85`;
those values already differ before this release. No runtime-image equality claim
is made. The deployed image and this source have byte-identical
`exclusive_writer.py` (SHA256
`ff707dbcfb0b19f822a272ea065a31345e5087e5c10c77e973c9f5a8bcf610c6`).
Only `main.py` and `supabase_gateway.py` differ from the live app directory.
The release image will derive from that exact deployed image, preserving its OS,
Python, dependencies and writer transport. Exact-image verification must pass
before Azure rollout. Writer model approval/digest/reference and historical
receipts must remain unchanged. Release results are recorded separately below.
