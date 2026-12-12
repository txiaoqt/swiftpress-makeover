# Order setup reliability corrections - December 12, 2026

Status: implemented and locally verified on `system-reliability-correction`.
The Human subsequently authorized production deployment. Release closure is in
progress; hosted acceptance will be recorded separately after deployment.
Human authorization follows the eight December 12 reports and investigation.

## Baseline and scope

Implementation base: `779a85070597ed7a94c4e55de95f281a49a7e6d8`.
The remote correction branch remains on that commit. The deployed integration
branch remains `12c7e4d649d9fed5156214e1d881e106567778e6`; its tracked tree matches
the implementation baseline. GitHub connector identity still reports OVnicole.

1. Guest B&W, Colored and Book Binding automatically re-observe idle analysis when
   upload reconciliation/validation settles. Uncertain upload recovery blocks
   admission. A page-level canonical-artifact probe no longer becomes a stale
   eligibility gate: the existing protected admission action still verifies it.
2. Guest setup has one Cancel action below Proceed. Other Guest draft routes retain
   their existing layout exit. The service breadcrumb remains.
3. Manual loading, configuration errors and retry controls belong to preferences.
   Leave Draft is below the primary action, equal width and ghost styled.
4. Manual file rows combine name, validation, analysis and page count, wrapping on
   narrow screens instead of repeating each filename in a second list.
5. Manual closure has dedicated dialog feedback, stable request identity and a
   terminal-state reconciliation read after an uncertain response. Closure stops
   background configuration/analysis results from updating the closed workspace.
6. Photo preferences save independently of upload/validation for Registered, Guest
   and Manual actors. A separate bounded completion calculates a trusted quote
   once the validated file and persisted preferences are available.
7. All three Photo flows use the same Package/Loose Print editor and explicit Save.
   Successful Save disables until an edit. The existing Manual counter workflow
   and Registered/Guest payment paths remain authoritative.
8. The optional-editing advisory is removed. Mutual exclusion and required-name
   rules remain enforced. Initial display no longer automatically submits an
   incomplete selection and produces a generic red warning.

## Database boundary and compatibility

Additive migration:
`20261212084115_order_setup_reliability_and_photo_preferences.sql`.

No applied migration is edited. Six additive routines reuse the existing Photo
validation/selection rules, existing columns and `draft_photo_configuration`
snapshot. Read/write facades include a preference revision; writes lock the parent
and reject stale revisions with PT409. The displayed editor does not silently
adopt another tab's revision while local edits are unsaved. File validation changes
are independent of the preference revision. Unquoted saves have zero totals and do
not create orders or deduct inventory. Existing calculators, lock/payment routines,
queue placement and file deletion authority are unchanged.

Registered and Guest pre-upload UPDATE authority is restricted to the private
configuration owner and editable Photo drafts. Guest access still requires the
service-only credential facade; Manual access still requires the active assigned
Branch Admin. New private cores/engine are inaccessible to browser/service roles.
All new definer functions use a fixed pg_catalog search path. Temporary installer
memberships and CREATE privileges are restored transactionally.

Catalog comparison: existing routines, owners and grants unchanged; permanent
role memberships unchanged; 43 public application base tables before and after.
Two concurrent saves with one revision yield exactly one success and one stale
rejection.

Application first, database second. Only missing-function codes PGRST202/42883
permit baseline fallback. Other errors or malformed present contracts fail closed.
Before the migration, existing valid-photo saving/calculation remains available;
pre-validation saving becomes available only with the additive capability.

## Verification

- Changed TypeScript/React lint: passed with no warnings.
- Real Chromium/React: 11 journeys passed, including three Guest analysis timing
  cases, six actor/file-state Photo cases and two Manual closure cases.
- Photo layout: 72 viewport/text-size checks (320/360/390/768 px; 16/20/24 px text).
- SQL 296/297/299/300/301/316/317/318: 184 assertions passed. SQL318 covers all actors
  before upload and with pending/invalid/valid files, stale saves, conflicting
  add-ons, unchanged trusted pricing and blocked non-valid-file quotations.
- SQL316 required a rollback-only fixture adaptation to reuse the existing active
  synthetic Super Admin. Its permanent source and assertions remain unchanged.
- Historical SQL293 still fails its superseded policy-expression hash on both the
  unchanged baseline and corrected clone. Its source is unchanged; the other six
  assertions pass. Catalog comparison establishes that this policy was not changed
  by this package.
- The unchanged inventory browser suite passed 17/17 in isolation after a timeout
  during a concurrent broad run. No timeout or assertion was weakened.
- Application tests: 2,010 passed across split runs (1,989 main, 17 inventory,
  four guarded cleanup-worker tests). Literal bracket route directories were
  explicitly escaped for Node test discovery. Two stale route-test fixtures were
  updated to the current observer and payment facade contracts; their security,
  redaction and error assertions remain enforced.
- TypeScript and the production build passed. Source fingerprint verification
  matched all 461 typed/configuration inputs against the final workspace.
- `git diff --check` passed. No commit, merge, push, hosted migration or deployment
  was performed for this package.

Verification evidence (ignored local artifacts):
`qa-local-evidence/order-setup-20261212/`.
The final build uses a fingerprinted copy of the final application source and
unchanged dependency versions, with a verification-only tracing root in the
isolated copy. The tracked Next configuration is unchanged. It uses synthetic
build-only backend values and authentic cached Inter bytes through Next's offline
font-test adapter because Google Fonts TLS requests failed locally. All seven font
files match the cached bytes. These artifacts are not production deployment artifacts.
No genuine payment, customer upload, inventory release or physical deletion is
claimed by this local package. The previously reported Book Binding draft's durable
abandoned outcome is separate from verification of physical file erasure.
