# SwiftPress Vertical Implementation Plan

## Current Approved Notifications Amendment ? October 5, 2026

**CONTROLLED LOCAL INTEGRATION - AWAITING ARCHITECTURE REVIEW.** The source
Notifications delta and camera commit `5296cf6aedfda75fad90ffb2c0ec402b1cbf1a07`
are preserved in `D:\CAPSTONE\swiftpress-notifications-camera-integration`.
The October 6 integration uses a new worktree,
`D:\CAPSTONE\swiftpress-notifications-camera-post-retry-safety`, on
`integration-notifications-camera-post-retry-safety`, based exactly on canonical
`685ed598bb108ecfa31ac674b6d3473a654d6b12`. Camera behavior is ported as a local
delta; no integration commit or hosted acceptance is claimed.

Migration `20261005190000_eliminate_application_40001_retry_hazards.sql` remains
immutable. Application routines must never manually raise SQLSTATE `40001`;
business stale/concurrency conflicts use `PT409`. Notifications migration
`20261005201000` starts from the final post-190000 configuration definitions,
adds transactional events, and preserves protected function metadata and grants.
Temporary owner authority preserves existing ADMIN-only Supabase memberships.
Permanent Test 202 remains unchanged and applies after Notifications.

The Human-approved current public application contract is exactly **41 base
tables**. The sole new application table, **Table 41**, is
`public.staff_notifications`, shared by Branch Admin and Super Admin recipients.
Customer notifications continue to use `public.notifications`. Historical
40-table checkpoints and archival Version 3.2 material remain point-in-time records.
No separate Branch Admin/Super Admin notification table is introduced.

Registered Customers receive exactly one persistent notification per actual
Confirmed, Processing, Ready for Claiming or Completed lifecycle transition.
The existing Confirmed/Ready/Completed producers and Walk-in suppression remain;
a narrow status-update observer supplies only missing Processing generation.
Guest/Walk-in customers receive no persistent customer rows in this package.

Branch Admin events are customer Tarpaulin revision approval/change request,
affected-branch Low Stock/Out of Stock entry, and approved Super Admin operational
global configuration changes. Tarpaulin/inventory events reach active Branch
Admins assigned to the affected active branch; configuration events reach every
active Branch Admin assigned to an active branch, with the recipient's assigned
branch recorded. Super Admin events are Low Stock/Out of Stock entry in any active
branch, with explicit branch identity. Each logical staff event shares one
`event_id` across recipients. Zero staff recipients never block a customer action.

Generation stays in the authoritative database transaction. Inventory observes
updates to quantity/threshold and emits only entry into a different Low Stock or
Out of Stock state; initial inserts and same-state updates emit nothing.
Configuration RPCs compare authoritative operational values and emit one event
containing every typed old/new change. Failed, stale, no-op and provisional-only
changes emit nothing. Branding/display-only Shop Settings, staff/branch management,
reports, physical ink calibration and Inventory Units are excluded from these
configuration events; threshold edits follow only the inventory transition rule.

There is no polling, timer, Realtime subscription, notification worker, push,
email or SMS. Indexed bounded reads occur during normal rendering/navigation or
an explicit notification opening. The customer, Branch Admin and Super Admin UI
provides a bell, unread badge, compact panel, full notification page and own-row
mark-read control. Configuration full views display every structured change.
Protected RPCs enforce active role/profile, recipient ownership and the current
active assigned branch for Branch Admins. Normal authenticated users have no
staff-table access or arbitrary content mutation. Dedicated NOLOGIN ownership,
fixed search paths, RLS and narrow RPC grants retain database authority.

Application-first/database-second compatibility remains mandatory. Only missing
RPC codes `PGRST202`/`42883` produce a temporary missing-contract state; other
errors and malformed present responses fail closed. Mark-read absence returns a
user-safe unavailable result. These additive integration migrations are for disposable local replay only:

- `20261005200000_notification_read_contracts_and_staff_notifications.sql`
- `20261005201000_notification_event_generation.sql`

Permanent Tests 200/201 cover read/security and event generation. The October 5
Architecture completion decision authorizes Test 019's appended Processing enum
expectation and Test 154's current-schema count, four captured pre-Notifications
release hashes and rollback-safe existing-Super-Admin fixture reuse. The release
hash assertions/signatures and 84-assertion plan remain; no release/claim function
is changed. Final mechanical evidence is reported separately; Architecture
review and Human browser QA/Git/deployment closure remain pending.

## Inventory Physical Units and Printer Ink Correction - October 3, 2026

**LOCAL IMPLEMENTATION - AWAITING ARCHITECTURE REVIEW.** This Human-approved
package starts at `47a724fd91d356a7f5d9e2f2b73fba06017648a2` on
`module-inventory-physical-units-correction`. Git closure, independent verification,
Vercel deployment, hosted Supabase migration and production acceptance are separate.

The additive migrations are `20261003120000_extend_inventory_meter_unit.sql`
(enum first) and `20261003121000_correct_physical_inventory_units.sql`. The public
application contract remains exactly 40 base tables. Applied migrations are immutable.
Permanent Test 196 adds physical-unit, calibration, stock, ledger and authority checks;
Test 195 changes only superseded metadata/calibration fixtures and service scopes.
Tests 075, 193 and 194 retain their existing protected assertions and source.

Physical semantics are item-specific. Whole-sheet cleanup targets only Short, Long
and A4 Bond plus the six A4/A5 C2S document-paper identities. It does **not** select
all `sheet` items. Photo's A4 Matte/Glossy stock and fractional deterministic
A4-equivalent coefficients remain unchanged, including 0.6000 consumption and a
99.4000 balance from 100.0000 in Test 075. Human selected-unit magnitudes stay whole;
automatic Photo paper, ink and Hem Tape consumption can be decimal.

Document paper retains its trusted item-specific ream conversions. Lamination
supersedes the October 2 piece metadata with sheet/ream and an initial configurable
100 sheets per ream; one selected physical Lamination unit still consumes one sheet.
Six finishing identities use piece/piece/1 without duplicate restock choices. Eyelets
use piece/pack (staff label Package), initially 100 pieces per configurable package.
Vinyl stays square-foot-only with NULL reporting unit. No vinyl Roll is introduced.

The original `tarpaulin_hem_tape` identity and ledger retain linear feet and become
inactive. `tarpaulin_hem_tape_meter` is the new active meter identity. Physical stock
transfers at exactly 0.3048 meters per foot with linked System movements; thresholds
ceil the physical conversion to whole Base meters. Roll remains unconfigured until
an explicit meters-per-roll value is supplied. Customer Hemming pricing remains
per linear foot and Tarpaulin dimensions remain feet. Release maps old locked Hem
snapshots to the new physical identity without rewriting the historical snapshot.

Missing zero-start provenance for the approved fabricated stock correction uses an
explicit System baseline; a baseline for an existing nonzero ledger start is dated
immediately before the first existing movement. No historical row is rewritten.
Established chain breaks and latest/current mismatches fail. Corrections and physical
openings use nonzero System movements with NULL Human actor/order/release, nonblank
reason and explicit metadata. General reconciliation remains strict and unchanged.

Global Configuration > Printing preserves Standard Pricing, Book Binding Rules,
Photo Print and Finishing, then adds Ink Configuration and Inventory Units. Inventory
Administration retains balances, thresholds, restock, adjustment, history and
reconciliation. Inactive stock is identified as history and has no normal stock action.
Branch categories reflect active response items. NULL packages display an em dash; unit labels
handle feet correctly and quantity formatting preserves meaningful decimals.

Standard Black/Cyan/Magenta/Yellow share one milliliter stock pool across B&W,
Colored, Book Binding and Photo. Every channel independently configures Bottle,
Package or Cartridge and an explicit whole-mL capacity/threshold. B&W and Colored
retain the October 2 trusted coverage / 5 * copies provisional model and unchanged
analyzers/pricing. Book Binding uses locked production pages * copies * the supplied
medium total mL/page coefficient: half Black and one sixth each C/M/Y. Photo remains
outside AFA and independently adds ink by locked produced size/component counts and
supplied per-size, per-channel mL/piece coefficients. Its paper deduction is unchanged.
Automatic ink estimates retain the existing four-decimal ledger quantization;
Human package conversion is exact and rejects unrepresentable values without rounding.

Tarpaulin has a separate inactive, zero-stock physical C/M/Y/K pool. Each channel
requires its own explicit mL/square-foot coefficient and container capacity. The old
aggregate allowance remains authoritative until complete atomic cutover; its balance
is never split or converted to channels. Standard page-yield balances are likewise
never converted to mL. Both cutovers require all branch openings, authorization and
an idempotent request. No container capacities, roll sizes, ink coefficients or ink
openings are seeded. Test calibrations are isolated synthetic values, not defaults.
Active calibration maintenance preserves stock/openings and uses expected-state
validation. Inventory Units permits only whitelisted item/package relationships;
Base units are not generally editable, and no Photo package conversion is invented.

Database release and cutover inspection use the existing shared/exclusive advisory
lock key; future branch initialization uses that same key, creates all current/history
rows at zero and inherits current item thresholds. Protected selected-unit mutations
lock current inventory metadata and perform exact database conversion. Browser callers
submit only unit and whole quantity, never a conversion factor or authoritative balance.
Customers receive no new calibration or inventory-estimation UI/snapshot fields.

Deployment remains application first, database second. The configuration loader probes
the single additive configuration RPC and returns unavailable only for missing-function
responses (`PGRST202`/`42883`); other errors or malformed present responses fail closed.
Existing inventory projections optionally signal `unit_contract_version: 1`; actions
use new selected-unit RPCs only with that signal and otherwise retain the baseline
server conversion/RPC path. The new application can render against the pre-correction
contract without a hosted migration. No hosted mutation is part of this package.

## Complete Inventory + Finishing Semantics Correction — October 2, 2026

Correction Pass 2 deployment requires **application first, database second**.
The compatible application accepts both baseline and corrected configuration
responses: absent finishing availability retains the legacy None/Staple/Folder/
Lamination selector and Folder quantity; present availability enables physical
Short/Long finishing families. The database remains authoritative for generic
Folder retirement after migration. Exact old report rows lacking only
`system_adjustment` normalize it to zero before strict new-contract validation.
Physical ink setup appears only when all four physical item definitions exist.
The Human deploys the compatible app, verifies baseline functionality, then
applies `20261002120000` and `20261002121000` and verifies corrected functionality.
Capabilities become active through database responses with the same deployed app.
Old application plus new database is not an approved transition.

Release physical-model inspection uses a shared transaction advisory lock;
cutover retains the exclusive lock on the same key. Ledger provenance is required
only for fractional quantity normalization. Threshold-only normalization is
ledger-independent, preserves quantity and creates no movement.

**IMPLEMENTED LOCALLY — AWAITING ARCHITECTURE REVIEW**. The Human-approved
complete correction fixture is implemented on `module-inventory-finishing-corrections`
from clean baseline `81fffac145b91cd46d5d1fbe73550b859676d2aa`.
The additive migrations are
`20261002120000_extend_inventory_finishing_enum_contract.sql` and
`20261002121000_correct_inventory_finishing_semantics.sql`. They are local;
this record does not claim hosted application, database, or deployment acceptance.
The public application base-table contract remains exactly 40.

Human restock quantities and adjustment magnitudes are positive whole numbers;
Human thresholds are nonnegative whole numbers. Automatic item-specific decimal
consumption and balances remain valid. Base Unit is the ledger unit, Reporting
Unit is an optional configured package, and Restock Unit is the selected input
unit. Protected server actions load the current configured conversion and use
exact decimal arithmetic. Manual Adjustment may use Base or a configured Reporting/Package unit.
Human magnitude is whole in the selected unit; trusted server conversion produces
a canonical whole Base-unit delta, failing without rounding if invalid.
Threshold remains a whole Base-unit value.
No reporting package is invented for Lamination or physical finishing pieces.

Only Lamination and the five Tarpaulin stock identities are normalized: existing
balances are floored and thresholds are ceiled. A balance change appends an exact
`system_adjustment` before/delta/after reconciliation, including discarded residue.
An inconsistent latest ledger or nonzero balance without a ledger fails the transaction. `System` is not a user:
System rows have NULL actor/order/release, nonzero delta, nonblank reason and
nonempty metadata. Branch and Super Admin transaction projections identify System;
reports, print views and exports include signed System Adjustment and reconcile
`net = restock + manual adjustment + system adjustment - automatic consumption`.
There is no Human System adjustment control.

Binding Material inventory/rules are retired; Book Binding paper deduction stays.
Staple inventory/rules are retired; Staple remains a finishing option without stock.
Historical generic Folder records and cost identity remain, but new generic Folder
selection/reactivation is blocked. Six distinct active manual-quantity options use
physical piece inventory, initial stock zero and default threshold one:

| Cost / finishing identity | Description | PHP per selected piece |
| --- | --- | ---: |
| `folder_long` | Folder - Long | 7 |
| `folder_short` | Folder - Short | 6 |
| `expanding_envelope_long` | Expanding Envelope - Long | 5 |
| `expanding_envelope_short` | Expanding Envelope - Short | 4 |
| `brown_envelope_long` | Brown Envelope - Long | 5 |
| `brown_envelope_short` | Brown Envelope - Short | 4 |

Configuration uses a finishing-family dropdown, Short/Long selection, and whole
physical quantity with +/- controls, without prices. Inactive/missing configuration
is NOT AVAILABLE; active insufficient branch stock is OUT OF STOCK. Server
configuration/cost validation and protected release enforce availability. Costs
use each exact additive `cost_item_type`, quantity × configured rate and exact
description. Release deducts selected pieces without multiplying by copies.
Lamination retains printable-page targeting, copy bounds and pricing; only its
inventory package meaning changes to pieces. Protected Tarpaulin behavior remains.

`inventory_unit` gains bottle/pack/cartridge capability without fabricated SKUs
or package sizes. Black/Cyan/Magenta/Yellow physical ink starts inactive,
uncalibrated and at zero stock; legacy page-yield rules remain authoritative.
The Super Admin one-time protected cutover requires explicit bottle capacities,
Black and equal C/M/Y per-channel coverage calibrations, whole-mL thresholds, and
whole-mL openings for every branch. One transaction activates all four inks/rules,
records positive openings as NULL-actor System ledger movements and retires legacy
rules/items while retaining their history. No page-yield balance is converted to mL.
The existing physical coverage ÷ 5 × copies convention feeds configured provisional
mL estimation. Black uses provisional Black coverage estimation, with no equal-CMY
policy. Only Cyan/Magenta/Yellow use equal provisional C/M/Y estimation. Ink
metadata is isolated from non-ink deductions. Aggregate ACTUAL_COLOR coverage yields equal C/M/Y estimates;
no exact channel measurement or invented Black component is claimed. Branch color
cards disclose provisional estimation. Partial physical configuration fails closed.
Future branch initialization serializes with cutover and starts at zero.

The analyzer, applied Lamination/Tarpaulin migrations, Test 193, package files,
queue/payment/claim-token boundaries, global CSS and navigation are unchanged.
Permanent Test 195 exercises the correction with isolated synthetic calibration;
those test constants are not production defaults. Architecture review and any
subsequent independent verification/Human Git closure remain separate steps.


## Branch Admin Order Detail Queue Projection Production QA Correction — September 30, 2026

**IMPLEMENTED LOCALLY / AWAITING ARCHITECTURE REVIEW**. Commit
`cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7` is integrated into
`database-architecture`; migration
`20260930073000_branch_admin_standard_queue_production_qa_correction.sql`
is hosted, and Vercel production is READY on that commit. Confirmed Orders now
orders and paginates by effective Standard position. Standard Operations shows
authoritative Queue #1 Start eligibility. The observed Registered Queue #2 is
consistent with the five-consecutive-Walk-in fairness policy, not a defect.

Renewed production QA found that `get_branch_admin_order_detail(uuid)` omitted
canonical `queue_lane` and active persisted `queue_position`. The missing lane
prevents the existing server detail path from attaching the protected Standard
schedule, so Order Detail falsely showed `Waiting for earlier eligible order(s).`
for an eligible Queue #1. The new additive migration
`20260930080000_branch_admin_order_detail_queue_projection_correction.sql`
extends only that read projection; permanent Test 189 covers it across two
synthetic branches. Both files remain local until Human-controlled closure.
Runtime branch scoping applies the correction to every branch. Fairness, Start
Processing, capacity, scheduling, Tarpaulin separation, and effective ordering
remain unchanged. Production acceptance awaits architecture review, verification,
and renewed browser QA.

## Branch Admin Standard Queue Production QA Follow-up — September 30, 2026

**VERIFIED AND HOSTED IN `cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7`**. Production QA on deployed
`deaf16bb6540a006b674ba02c45d3dbdd934e240` found Confirmed Orders
pagination occurring in `created_at` order before effective Standard queue
projection. It also found that correctly projected Queue #1 could not start:
the protected Start transaction hit SQLSTATE `23505` on
`queue_active_branch_lane_position_uidx` while normalizing same-lane active
positions. Independent protected mutation selection chose the same order;
capacity was 3 with 0 in use. Rollback preserved Confirmed state. A direct SQL
Editor diagnostic call to protected
`public.swiftpress_order_duration_seconds(uuid)` returned SQLSTATE `42501`,
`permission denied for function swiftpress_order_duration_seconds`, because
that diagnostic execution context lacked direct `EXECUTE` authority. This was
diagnostic context only. The actual Branch Admin Start Processing failure was
SQLSTATE `23505`, `duplicate key value violates unique constraint
queue_active_branch_lane_position_uidx`, inside
`public.swiftpress_start_next_standard_order(uuid,text)` during active Standard
same-lane queue-position normalization; rollback preserved the target order as
Confirmed. The helper remains protected.

The hosted migration `20260930073000_branch_admin_standard_queue_production_qa_correction.sql` corrects database ordering before
pagination and renumbers active Standard positions in collision-safe ascending
order. Human local verification passed Tests 188 (87/87), 187 (37/37), 153
(64/64), and 159 (53/53), plus TypeScript, production build, and
`git diff --check`. Neither corrected function has a database-lint finding;
overall lint remains nonzero only for the unrelated
`public.release_registered_customer_file_analysis_attempt`
`pg_catalog.greatest(...)` baseline finding. Independent source, security, and
eight-path scope review found no defect. The verifier's build and database
execution was blocked by its environment; the Human Technical Lead completed
those checks successfully and considers verification complete. Tarpaulin lane
positions remain independent. This prior correction is integrated into
`database-architecture`; its migration is hosted, and Vercel production is
READY on `cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7`.
Renewed production QA found the Order Detail projection follow-up above.

## Branch Admin Standard Queue QA Correction — September 29, 2026

This bounded QA defect correction makes Branch Admin view the authoritative
effective Standard Queue and the actual next eligible order. The protected
backend supplies normalized Queue #1 through Queue #N and immediate start
eligibility; the browser must never derive priority. Walk-ins retain FIFO
priority over waiting Registered orders, with one Registered turn after five
consecutive Walk-in starts. This corrects presentation of existing queue
policy and does not redesign production or the protected Start Processing
transaction.

Status is **INDEPENDENTLY VERIFIED LOCALLY / AWAITING HUMAN GIT INTEGRATION**.
The clean local Supabase reset passed and migration
`20260929230000_branch_admin_effective_standard_queue_projection.sql` applied
successfully. Permanent Tests 187, 153, and 159 passed at 37/37, 64/64, and
53/53 respectively. Production build, TypeScript, focused ESLint, and
`git diff --check` passed. The new
`get_branch_standard_queue_schedule()` function has no database-lint finding.
Overall `supabase db lint --local --fail-on error` remains nonzero only for the
pre-existing, out-of-scope
`public.release_registered_customer_file_analysis_attempt`
`pg_catalog.greatest(...)` lint error. The complete permanent pgTAP suite is
not claimed as PASS because an earlier run exposed unrelated
historical/baseline failures. LUNA independently verified the exact 11-path
boundary, unstaged state, patch identity/boundary, architecture/security
review, queue-algorithm review, TypeScript, focused ESLint, production build,
and Tests 187 (37/37), 153 (64/64), and 159 (53/53): PASS. No hosted
deployment or hosted database application occurred.

**Project:** SwiftPress
**Document Type:** Development Delivery and Implementation-Order Plan
**Status:** Approved governance plan; technical tasks still require separate architecture approval
**Current Delivery Approach:** Vertical Implementation
**Current Primary Goal:** Prepare the connected Registered Customer, Guest/Walk-in Customer, and Branch Admin workflows for formal QA testing
**Target Modules:**

1. Registered Customer — customer-side service development complete
2. Guest/Walk-in Customer — remaining
3. Branch Admin — remaining

**Deferred Primary Module:** Super Admin
**Last Completed Service-Package Development Branch:** `module-tarpaulin-print`
**Current Integration/Deployment Branch:** `database-architecture`
**Current Hosted Environment Classification:** STAGING / PRE-PRODUCTION
**Remaining Registered-Customer Service Vertical:** None — all five customer-side service verticals are implemented; Tarpaulin Branch Admin Human QA remains deferred to collective Branch Admin module QA

---

## 1. Purpose

This document defines how the remaining SwiftPress development work will be:

- selected;
- grouped;
- approved;
- implemented;
- verified;
- reviewed;
- committed;
- documented;
- and handed off.

SwiftPress will use a vertical implementation approach for the remaining
development.

Under this approach, the project will complete one dependency-safe,
end-to-end system workflow at a time instead of completing every remaining
database, backend, frontend, or administrative concern as separate horizontal
groups.

A vertical implementation package may include tightly connected work from
multiple technical layers when every included change is necessary to complete
the same approved workflow.

Possible technical layers include:

- Database migrations
- Database functions
- Database triggers
- Row Level Security
- Database policies
- Backend operations
- Server actions
- API routes
- Application routes
- User-interface pages
- Shared components
- File-storage access rules
- Validation
- Unit tests
- Component tests
- Integration tests
- End-to-end tests
- Accessibility verification

The vertical implementation approach does not replace architecture review.

Every implementation package still requires:

1. Read-only repository and document review
2. Dependency analysis
3. Architecture approval
4. Exact scope definition
5. Exact file boundaries
6. Complete implementation instructions
7. Complete required code
8. Task-relevant verification
9. Architecture review of the actual implementation
10. Human-controlled Git operations
11. Progress-documentation updates

---

## 2. Strategy Boundary

Vertical implementation is a delivery and prioritization strategy.

It does not modify, replace, or override the approved SwiftPress system.

The current authority order used with this plan is:

1. Newest explicit Human Technical Lead decision or currently approved task
   instruction
2. Applied migrations and immutable database implementation history
3. Current committed repository source, permanent tests, and verified deployed
   behavior
4. `AGENTS.md`
5. Current Development Progress Report:
   `docs/development-progress.md`
6. Current Vertical Implementation Plan:
   `docs/vertical-implementation-plan.md`
7. Current architecture documents:
   - `docs/architecture/system-specification.md`
   - `docs/architecture/physical-database-schema.md`
8. Archival source documents when current Git-tracked sources are incomplete
   or historical comparison is required

A newer explicit Human Technical Lead decision supersedes a conflicting older
planning or specification statement when the change has been explicitly
approved.

Applied migrations remain immutable and require additive correction when
deployed database behavior must change.

`AGENTS.md` governs supervised execution, conflict handling, Git boundaries,
functional-module branch isolation, the manual documentation workflow, and the
mandatory implementation-package format.

Current approved post-version amendments in the Git-tracked architecture
documents supersede conflicting historical PDF-baseline text for active
implementation.

This document controls implementation order and delivery grouping only.

It must not be used to:

- Redesign the approved system
- Change the approved physical database schema without approval
- Remove approved features
- Simplify approved workflows
- Add unapproved features
- Change the five approved services
- Change registered-customer behavior
- Change Guest/Walk-in behavior
- Change Branch Admin permissions
- Change Super Admin permissions
- Change payment rules
- Change queue rules
- Change claim and release rules
- Change inventory requirements
- Change private-file rules
- Change retention rules
- Change reporting requirements
- Change security requirements
- Modify committed migrations
- Modify committed permanent tests without an explicit narrowly scoped
  Human Technical Lead / Architecture-approved permanent-test correction
- Skip dependency ordering
- Skip architecture review
- Skip required verification
- Replace protected database or backend operations with frontend-controlled
  behavior

When this document conflicts with an authoritative source:

1. Stop implementation.
2. Identify the conflict.
3. Reference the exact affected documents and sections.
4. Preserve current repository and user changes.
5. Send the conflict to architecture review.
6. Do not proceed until architecture resolves it.

## 3. Current Verified Starting Point

The vertical implementation approach originally began from the verified
post-Migration 35 project state.

Current repository evidence has since advanced beyond that baseline.

### Current Verified Delivery Checkpoint — September 7, 2026

Current Registered-Customer customer-side service state:

`COMPLETE ACROSS ALL FIVE APPROVED ORDERABLE SERVICES`

Completed Registered-Customer customer-side service verticals:

1. Book Binding
2. B&W Print
3. Colored Print
4. Photo Print
5. Tarpaulin Printing

Most recently completed dedicated service branch:

`module-tarpaulin-print`

Tarpaulin implementation checkpoint:

`c31850fe0347b77979258c9c3655441d6e952ecc`

Integration/deployment branch:

`database-architecture`

Current integration HEAD:

`faa3f185f44e855d517acb8f3c4656a22c73b605`

Tarpaulin functional implementation checkpoint remains:

`c31850fe0347b77979258c9c3655441d6e952ecc`

Tarpaulin integration:

fast-forward PASS.

Public application-table count:

exactly `40`.

Hosted Tarpaulin migration:

`20260906160442_complete_registered_customer_tarpaulin_print.sql`

Hosted Tarpaulin database deployment:

PASS.

Azure validator:

`swiftpressstgspkntz.azurecr.io/swiftpress-file-validator:c31850f`

Azure validator health:

PASS.

Vercel staging project:

`swiftpress-staging`

Current Vercel source SHA:

`faa3f185f44e855d517acb8f3c4656a22c73b605`

Current Vercel deployment:

`dpl_DgGwExdkTCjz3nAPoM4M7sZjZnge`

Vercel state:

READY.

Tarpaulin functional implementation checkpoint remains:

`c31850fe0347b77979258c9c3655441d6e952ecc`.

Human local Tarpaulin customer QA:

PASS.

Human hosted Tarpaulin customer QA:

PASS.

Tarpaulin Branch Admin Human Browser QA:

`DEFERRED`

The Branch Admin deferral is intentional.

It will be completed through one collective Branch Admin Human Browser QA after
the complete Branch Admin module is developed.

The later collective Branch Admin QA must cover:

- Book Binding
- B&W Print
- Colored Print
- Photo Print
- Tarpaulin Printing
- branch isolation
- queue behavior
- inventory
- Start Processing
- Ready for Claiming
- QR/PIN release
- Completed lifecycle
- service-specific staff actions
- Tarpaulin print-ready lifecycle
- Tarpaulin staff revision workflow
- exact customer revision approval
- production unlock

Current remaining functional-module development:

- Guest/Walk-in Customer
- complete Branch Admin
- Super Admin

Current functional-module branch governance remains:

- Guest/Walk-in:
  `module-guest-walkin`
- Branch Admin:
  `module-branch-admin`
- Guest/Walk-in and Branch Admin remain separate functional-module branches
- `database-architecture` remains the integration/deployment branch

Current separate junior-developer sequence remains:

`Guest/Walk-in`
→ verification/integration checkpoint
→ `Branch Admin`

Registered-Customer Tarpaulin no longer remains an outstanding customer-side
service vertical.

Current Tarpaulin closure wording:

`FUNCTIONALLY IMPLEMENTED, HOSTED, AND CUSTOMER-QA ACCEPTED — BRANCH ADMIN HUMAN QA DEFERRED TO COLLECTIVE BRANCH ADMIN MODULE QA`

Super Admin remains approved but outside the first three-module QA milestone
until a later explicit Human Technical Lead implementation decision selects it.

Completed tooling hardening:

- exact Supabase CLI repository baseline:
  `2.116.0`
- tooling commit:
  `faa3f185f44e855d517acb8f3c4656a22c73b605`

Cross-cutting follow-up remains separate for:

- explicit target-timezone customer ETC rendering
- Test 044 P4 cross-cutting service-role verification gap
- analyzer worker independent `0 → N → 0` autoscaling
- final complete-system security/accessibility/acceptance

No next implementation package is automatically authorized by this
documentation checkpoint.

### Historical Verified Delivery Checkpoint — September 5, 2026

Current functional-module focus:

`Registered Customer`

Completed Registered-Customer service verticals:

1. Book Binding
2. B&W Print
3. Colored Print
4. Photo Print

Remaining Registered-Customer service vertical:

`Tarpaulin Printing`

Most recently completed dedicated service branch:

`module-photo-print`

Photo Print functional implementation checkpoint:

`df9ace33e10e91c0204e586c3f714ac25977b016`

Photo Print implementation commit:

`feat: complete photo print vertical`

Current integration/deployment branch:

`database-architecture`

Photo Print integration:

fast-forward PASS

Current hosted database migration:

`20260903201251_complete_registered_customer_photo_print.sql`

Public application-table count:

`40`

Hosted Supabase is synchronized through Migration 20260903201251.

Hosted post-deployment dry-run:

`Remote database is up to date.`

Vercel staging project:

`swiftpress-staging`

Verified Photo functional deployment:

`dpl_e4vFqJh9UHxs4EkKiPjcwUP6PKSV`

Deployment source:

`database-architecture`
at
`df9ace33e10e91c0204e586c3f714ac25977b016`

Deployment state:

READY

Stable staging application:

`https://swiftpress-staging.vercel.app`

Local Human Photo Print QA:

PASS

Deployed Human Photo Print QA:

PASS

The completed Registered-Customer Book Binding, B&W Print, Colored Print, and
Photo Print service verticals include the applicable:

- protected order setup
- branch selection and locking
- private file handling
- trusted validation
- service-specific protected configuration
- authoritative costing
- immutable Proceed locking
- signed-webhook PayMongo finalization
- authoritative order creation
- Standard Queue placement
- ETC
- customer Orders and Order Details
- customer tracking
- applicable claim-token presentation
- service-specific production/release backend contracts
- transactional inventory behavior
- release audit behavior

Book Binding, B&W Print, Colored Print, and Photo Print are frozen for their
approved service-specific scopes unless a concrete verified regression
explicitly reopens a bounded contract.

Document-service canonical DOCX/PDF and AFA contracts remain applicable only
where required.

Photo Print remains validation-only and does not enter AFA.

### Current Explicitly Incomplete Scope

Current remaining major scope includes:

- Registered-Customer Tarpaulin Printing
- Guest/Walk-in Customer
- complete Branch Admin application/module
- Super Admin
- consolidated reporting
- final system-wide QA/security/accessibility/acceptance

Functional-module branch governance:

- every functional module must have its own dedicated development branch
- `database-architecture` remains the integration/deployment branch
- Guest/Walk-in uses `module-guest-walkin`
- Branch Admin uses `module-branch-admin`
- Guest/Walk-in and Branch Admin must not be implemented in the same module
  branch
- Tarpaulin must receive its own dedicated branch before its first
  implementation commit

Current separate junior-developer sequence:

`Guest/Walk-in`
→ verification/integration checkpoint
→ `Branch Admin`

Current Registered-Customer workstream:

Tarpaulin Printing remains the outstanding Registered-Customer service vertical
unless the Human Technical Lead explicitly changes ownership.

Cross-cutting application follow-up:

- explicit target-timezone formatting for customer ETC timestamps

Tooling follow-up:

- exact Supabase CLI package-baseline hardening

Cross-cutting security follow-up:

- Test 044 service-role direct-table-privilege verification gap
- classification:
  P4 cross-cutting security verification gap
- Test 044 does not reopen Photo Print without a concrete Photo-caused
  regression

Infrastructure follow-up:

- independent analyzer-worker `0 → N → 0` autoscaling

No next implementation package is automatically authorized by this checkpoint.

Before every new implementation package, current repository evidence must be
inspected again.

The historical starting-point material below remains point-in-time delivery
history and does not override this current checkpoint.

### Historical Starting Database Checkpoint

- 40 of 40 approved application tables implemented
- 36 committed migration files
- 33 permanent pgTAP database test files
- 1,874 passing database assertions
- Local Supabase reset verified through all 36 migrations during the latest
  database implementation package
- Database lint verified with no schema errors during the latest database
  implementation package

### Latest Completed Database Migration

`supabase/migrations/20260806180857_create_registered_customer_profile_provisioning.sql`

### Latest Permanent Database Test

`supabase/tests/database/033_registered_customer_profile_provisioning.test.sql`

### Latest Completed Protected Database Function

`public.provision_registered_customer_profile()`

### Latest Database Implementation Commit

`c16bea5a2dc3740e602e1d9f1fb881806e1f355a`

### Latest Completed Application Foundation Package

`Slice A.1 — Public Application Foundation, Homepage, and Shared Error Experience`

### Latest Application Implementation Commit

`40695bd1e6d1527fe1d40855b9768d0fc8b2f6be`

### Historical Verified Implementation State at the Starting Baseline

- Migration 36 committed and pushed
- Permanent Test 033 committed and pushed
- Slice A.1 public application foundation committed and pushed
- Latest application implementation local and remote HEAD synchronized at:
  `40695bd1e6d1527fe1d40855b9768d0fc8b2f6be`
- Branch synchronization verified at 0 ahead and 0 behind immediately after
  the Slice A.1 implementation push
- Slice A.1 TypeScript verification passed
- Slice A.1 application lint passed
- Slice A.1 production build passed
- Slice A.1 responsive verification passed at desktop, tablet, and mobile
  widths
- Slice A.1 keyboard and focus verification passed
- Slice A.1 custom Not Found verification passed
- No database change occurred in Slice A.1
- Remote Supabase deployment not performed
- Application deployment not performed

### Historical Completed Application Foundation at the Starting Baseline

The application now has:

- Public SwiftPress homepage
- Shared public navigation
- Shared public branding
- Approved five-service public presentation
- Registered Customer public workflow information
- Guest/Walk-in public workflow information
- Shared Not Found handling
- Route-level error handling
- Global error handling

The temporary `/test` database-connection route and primitive
`lib/supabase.ts` browser client have been removed.

### Historical Deferred Work at the Starting Baseline

The following remain incomplete unless newer repository evidence proves
otherwise:

- Row Level Security
- RLS policies
- Required-selector combinations
- `consumption_basis` family validation
- `formula_parameters` semantic validation
- Parent-side configuration mutation protection
- `public.validate_photo_option()`
- Photo package JSON validation
- Automated Cost Computation workflows
- Protected payment workflows
- Queue transition workflows
- Secure release workflow
- Inventory calculation
- Automatic inventory deduction
- Branch-inventory row locking
- Inventory transaction creation through protected workflows
- Restocking
- Manual adjustments
- Reconciliation
- Reporting views
- Supabase browser client architecture
- Supabase server client architecture
- Application authentication
- Email verification
- Password recovery
- Google OAuth
- Session handling
- Role-aware route protection
- Guest-session application integration
- API or server-operation implementation required by future workflows
- Final UI/Design Fidelity Pass
- Remote Supabase deployment
- Application deployment

Before every new implementation package, the repository must be inspected
again.

This document must not be treated as newer than actual current repository
evidence.

## 4. Meaning of an End-to-End Workflow Slice

An end-to-end workflow slice is one useful part of the approved SwiftPress
system completed across every technical layer required to make that workflow
work correctly.

A workflow slice is not merely:

- One page
- One component
- One table
- One migration
- One database function
- One API route
- One test
- One role

A workflow slice is a complete system behavior.

### Example: Order-Intake Workflow Slice

```text
Customer chooses a service
→ uploads files
→ configures the order
→ receives a server-validated cost
→ submits or proceeds to payment
```

### Example: Production Workflow Slice

```text
Branch Admin opens the correct queue
→ starts the next eligible order
→ order status changes
→ queue positions are updated
→ customer tracking is updated
→ status history is preserved
```

### Example: Release Workflow Slice

```text
Customer presents claim credentials
→ Branch Admin verifies the order
→ release is recorded
→ order is completed
→ inventory is deducted
→ required cleanup occurs
```

A package may cross several technical layers when every included change is
required for the same workflow.

One approved package may include:

- One database migration
- One permanent pgTAP test
- One protected backend operation
- One customer-facing page
- One Branch Admin page
- Shared validation
- Integration tests
- End-to-end tests

This is allowed only when all files are tightly connected to the same approved
workflow.

Unrelated features must not be combined merely to reduce the number of tasks.

---

## 5. Current Delivery Objective

The immediate delivery objective is to make these modules viable for formal QA
testing:

1. Registered Customer
2. Guest/Walk-in Customer
3. Branch Admin

These three modules are prioritized because they form one connected operational
workflow.

```text
Registered Customer ─┐
                     ├── creates an order
Guest/Walk-in ───────┘
                              ↓
                      payment is completed
                         or confirmed
                              ↓
                       Branch Admin queue
                              ↓
                          processing
                              ↓
                      ready for claiming
                              ↓
                       secure order release
                              ↓
                          completion
```

The Super Admin module remains an approved part of SwiftPress.

It is deferred from the first QA target because it has a broader and mostly
administrative dependency surface.

Its responsibilities include:

- Branch management
- Staff management
- Global service configuration
- Standard pricing configuration
- Photo Print configuration
- Book Binding configuration
- Tarpaulin configuration
- Inventory administration
- Consolidated inventory
- Consolidated reports
- Shop settings
- Administrative lifecycle workflows

Deferral does not mean cancellation.

The Super Admin module must still be completed after the first three modules
reach the approved QA-readiness boundary, unless architecture determines that a
specific Super Admin dependency is required earlier.



## 6. Definition of QA-Ready

A module is QA-ready when its approved in-scope workflows can be tested without:

- manual database editing;
- unsafe implementation shortcuts;
- fake successful operations;
- critical placeholders;
- unprotected state changes;
- or missing core workflow behavior.

QA-ready does not mean:

- Production deployment is complete
- Every visual improvement is complete
- Every optional feature is complete
- The entire SwiftPress system is complete
- The Super Admin module is complete
- Every future report is complete

QA-ready means the selected functionality is sufficiently complete, secure,
stable, documented, and testable for formal quality assurance.

### 6.1 Functional Readiness

The module must have all applicable:

- In-scope pages
- Working navigation
- Working forms
- Loading states
- Empty states
- Success states
- Error states
- Validation messages
- Role restrictions
- Branch restrictions
- Ownership restrictions
- Primary workflow actions
- Failure-path behavior
- Completion behavior

The module must not require manual database intervention during normal QA
testing.

### 6.2 Database Readiness

Applicable database work must have:

- Approved migrations
- Permanent pgTAP coverage
- Passing local Supabase reset
- Passing database lint
- Passing targeted database tests
- Passing complete database regression suite
- Passing read-only catalog inspection
- Correct function ownership
- Correct security mode
- Safe `search_path`
- Correct grants
- Correct revokes
- Correct RLS state
- Correct policies
- No modification of committed migrations
- No unapproved modification of committed permanent tests; any permanent-test
  change must be an explicit narrowly scoped Human Technical Lead /
  Architecture-approved correction under the permanent-test governance rule

### 6.3 Application Readiness

Applicable application work must have:

- Passing TypeScript type checking
- Passing application lint
- Passing production build
- Passing applicable unit tests
- Passing applicable component tests
- Passing applicable integration tests
- Passing applicable end-to-end tests
- No unresolved critical runtime failure
- No unresolved high-severity authorization defect

### 6.4 Security Readiness

Applicable workflows must verify that:

- Customers cannot access another customer’s records
- Branch Admins cannot access another branch
- Guest access is limited to the correct guest session
- Inactive accounts fail closed
- Protected state cannot be authoritatively changed by the frontend
- Private files do not use public URLs
- Payment success cannot be fabricated by the client
- Final order totals cannot be fabricated by the client
- Queue positions cannot be authoritatively assigned by the client
- Order status cannot be authoritatively changed by the client
- Claim-token validity cannot be controlled by the client
- Inventory deductions cannot be controlled by the client
- Protected operations use approved backend or database paths
- No secret or private credential is exposed

### 6.5 Accessibility Readiness

Applicable interfaces must include:

- Keyboard-accessible controls
- Associated form labels
- Visible focus behavior
- Understandable error messages
- Error association with relevant fields
- Appropriate accessible names
- No status communicated by color alone
- Responsive layout behavior
- Basic contrast verification
- Correct modal and dialog focus handling where applicable

### 6.6 QA Handoff Readiness

The QA handoff must identify:

- Modules included
- Workflows included
- Workflows excluded
- Test accounts
- Test-account setup
- Required environment
- Supported test data
- Known limitations
- Known non-blocking defects
- Expected role permissions
- Expected branch restrictions
- Expected success paths
- Expected failure paths
- Database verification results
- Application verification results
- Git commits included in the QA build

---

## 7. Initial Target Modules

### 7.1 Registered Customer Module

The first QA target for the Registered Customer module includes, where approved
and dependency-ready:

- Account registration
- Email verification handling
- Sign-in
- Password recovery
- Active-profile validation
- Branch selection
- Branch locking at the approved point
- Service selection
- File upload
- File validation
- Automated File Analysis presentation for applicable services
- Order configuration
- Cost review
- Registered online-payment workflow
- Order finalization after verified payment
- Order tracking
- In-app notifications
- Claim credential presentation
- Order history
- Basic profile management

The Registered Customer module must support the approved orderable services
included in the QA release.

An incomplete service must not be presented as operational.

Frontend code must not authoritatively set:

- Payment success
- Final order total
- Order status
- Queue position
- Estimated completion
- Claim-token validity
- Inventory deduction
- Revenue values

---

### 7.2 Guest/Walk-in Customer Module

The first QA target for the Guest/Walk-in module includes:

- Branch QR entry
- Temporary guest session
- Branch association from the QR workflow
- Branch locking
- Session-expiry handling
- Eligible service selection
- File upload
- File validation
- Order configuration
- Cost review
- Pending-payment workflow
- Cash payment confirmation through Branch Admin
- Counter-GCash confirmation through Branch Admin
- Temporary order tracking
- Claim credential presentation
- Completion handling
- Guest-session cleanup
- Guest file-retention behavior

Current documented walk-in service eligibility is:

- B&W Print
- Colored Print
- Book Binding
- Photo Print

Final runtime eligibility remains database-controlled through the current
persisted service contract.

The Guest/Walk-in implementation must therefore inspect the current committed
service configuration and must not replace database-controlled eligibility with
a frontend-only hardcoded authority.

For eligible services, the Guest module reuses the completed service-specific
Registered-Customer engines and shared production infrastructure where the
service contract is independent of customer identity.

This includes, where applicable:

- existing file validation;
- canonical DOCX/PDF conversion;
- existing B&W V8 analysis and pricing;
- existing Colored V5 analysis and pricing;
- existing Book Binding document processing;
- existing Photo validation/configuration/pricing;
- authoritative cost computation;
- Standard Queue behavior;
- ETC calculation;
- production configuration;
- claim/release infrastructure; and
- inventory consumption.

Guest-specific work must be limited to the Guest/Walk-in lifecycle and the
authorization/payment differences required by that lifecycle.

A separate Guest analyzer, Guest pricing model, Guest queue, or Guest inventory
model must not be created merely because Guest customers use temporary
sessions.

Walk-in customers must not be allowed to order Tarpaulin Printing.

Guest customers must not be represented through fabricated permanent customer
profiles.

Guest customers must not receive broad anonymous access to protected tables.

Guest notifications must follow the approved temporary Realtime behavior rather
than creating persistent notification records for fabricated users.

---

### 7.3 Branch Admin Module

The first QA target for the Branch Admin module includes:

- Sign-in
- Active-profile validation
- Assigned-branch enforcement
- Branch-scoped dashboard information
- Branch-scoped order visibility
- Order-detail viewing
- Secure file viewing
- Walk-in payment confirmation
- Standard Queue
- Tarpaulin Queue
- Start Processing
- Mark Ready
- Order tracking updates
- Queue-position handling
- Estimated-completion updates
- QR and PIN verification
- Secure release
- Completion
- Release-record visibility
- Branch inventory visibility
- Inventory transactions created by approved workflows
- Applicable branch reports included in the approved QA scope

A Branch Admin must not:

- Access another branch
- Modify global pricing
- Modify global configuration
- Create or manage staff
- Access consolidated reports
- Perform Super Admin-only operations
- Rewrite append-only history
- Directly control protected payment state
- Directly control protected queue state
- Directly control protected release state
- Directly control protected inventory state

---

## 8. Initial End-to-End Workflow Slices

The exact package boundaries and implementation order remain subject to
independent architecture review.

The workflow descriptions in Sections 8.1 through 8.6 are delivery blueprints.

They must not be interpreted as statements that every listed dependency or
capability remains unimplemented.

For present implementation status, use:

1. `## 3. Current Verified Starting Point`;
2. `## 18. Workflow Slice Progress Tracker`;
3. `docs/development-progress.md`;
4. current committed repository evidence; and
5. the approved current architecture amendment layers.

When a blueprint lists functionality that is already implemented and verified,
the later module must reuse that implementation rather than recreate it.

In particular, Guest/Walk-in and Branch Admin development must not reopen,
replace, or independently rebuild completed Registered-Customer shared
infrastructure merely because an earlier Slice A-E description originally
listed that infrastructure as possible work.

Examples of already-established shared dependencies that must be inspected for
reuse include, where applicable:

- Supabase browser/server client architecture;
- authentication/session infrastructure;
- public-safe branch and service discovery;
- protected file validation;
- private Storage handling;
- canonical document conversion;
- B&W V8 analysis and pricing;
- Colored V5 analysis and pricing;
- Book Binding processing;
- Photo Print processing;
- authoritative cost computation;
- Registered PayMongo finalization;
- Standard Queue infrastructure;
- ETC calculation;
- customer/staff production-file authorization;
- claim/release lifecycle; and
- inventory deduction and transaction infrastructure.

"Possible Scope" in an original workflow blueprint means:

`inspect and use if still required`

not:

`reimplement regardless of current repository state`.

The following slices therefore define the target workflow relationships while
the current repository determines which underlying dependencies already exist.

---

### 8.1 Slice A — Shared Application and Authorization Foundation

#### Purpose

Establish the shared application foundation required by the three target
modules.

#### Possible Scope

- Inspect installed framework versions
- Read local Next.js documentation
- Inspect existing application structure
- Inspect current routing conventions
- Configure Supabase browser client
- Configure Supabase server client
- Implement session handling
- Implement authentication-state handling
- Implement role-aware route protection
- Implement branch-aware context
- Establish shared layouts
- Establish shared navigation
- Establish error boundaries
- Establish loading states
- Validate environment configuration
- Establish shared application types
- Establish shared validation patterns
- Confirm test framework setup

#### Explicit Restrictions

This slice must not independently invent:

- New roles
- New branch rules
- New service codes
- New profile behavior
- New authentication behavior
- New database columns
- New authorization shortcuts

#### Completion Result

The application can safely identify and route:

- Registered Customers
- Guest/Walk-in sessions
- Branch Admins

according to the approved identity and branch rules.

---

### 8.2 Slice B — Registered and Walk-in Order Intake

#### Purpose

Allow Registered Customers and Guest/Walk-in Customers to create valid
submissions and configure orders up to the approved payment boundary.

#### Registered Customer Behavior

- Choose an active branch
- Choose an allowed active service
- Create a submission
- Upload files
- Validate file type
- Validate file size
- Run or display Automated File Analysis where applicable
- Configure service selections
- Review server-computed cost
- Proceed to registered payment

#### Guest/Walk-in Behavior

- Enter through a branch QR session
- Use the QR-associated branch
- Choose an eligible Standard service
- Create a temporary submission
- Upload files
- Validate files
- Configure service selections
- Review server-computed cost
- Enter Pending Payment

#### Branch Admin Behavior

- View eligible branch-scoped pending records
- Open relevant order or submission details
- See whether payment confirmation is required

#### Possible Dependency Categories

- Submission ownership
- Guest-session ownership
- Branch admission
- File access
- Storage policies
- Service validation
- Pricing validation
- Cost computation
- Photo option validation
- Relevant RLS
- Server-side validation
- Application forms
- Integration tests

#### Completion Result

QA can create valid registered and walk-in submissions without manual database
changes.

---

### 8.3 Slice C — Payment and Order Finalization

#### Purpose

Safely convert an eligible submission into the correct finalized or confirmed
order state.

#### Registered Customer Behavior

- Start approved online GCash payment
- Receive verified payment result
- Prevent duplicate finalization
- Create the order only after verified payment
- Preserve final pricing snapshots
- Show order confirmation

#### Guest/Walk-in Behavior

- Remain in Pending Payment
- Wait for Branch Admin confirmation
- Receive temporary status updates

#### Branch Admin Behavior

- Confirm Cash payment
- Confirm counter-GCash payment
- Reject unauthorized confirmation
- Prevent duplicate confirmation
- See the resulting confirmed order

#### Possible Dependency Categories

- Registered payment-success protected operation
- Walk-in payment-confirmation protected operation
- Idempotency
- Payment validation
- Order creation
- Status-history creation
- Queue-entry creation
- Notification creation
- Relevant RLS
- Server action or API route
- Payment integration boundary
- Integration tests
- End-to-end tests

#### Completion Result

QA can safely finalize registered and walk-in orders through their approved
payment paths.

---

### 8.4 Slice D — Queue, Production, Tracking, and Notifications

#### Purpose

Allow Branch Admins to process confirmed orders while customers can track
resulting status changes.

#### Branch Admin Behavior

- View Standard Queue
- View Tarpaulin Queue
- View next eligible order
- Start Processing
- Mark Ready
- Observe normalized queue positions
- View order details
- Handle queue-paused behavior where approved

#### Registered Customer and Guest Behavior

- View current order status
- View estimated completion
- Receive approved status updates
- See Ready for Claiming status

#### Possible Dependency Categories

- Queue authorization
- Branch scoping
- Same-lane sequencing
- Queue normalization
- Protected Start Processing operation
- Protected Mark Ready operation
- Status history
- Order-estimate calculation
- Estimate removal or finalization
- Notifications
- Realtime updates
- Relevant RLS
- Branch Admin queue pages
- Customer tracking pages
- Integration tests
- End-to-end tests

#### Completion Result

QA can move a confirmed order through:

```text
Confirmed
→ Queue
→ Processing
→ Ready for Claiming
```

---

### 8.5 Slice E — Claim, Release, Completion, Inventory, and Cleanup

#### Purpose

Complete the order lifecycle securely.

#### Registered Customer and Guest Behavior

- View approved claim QR information
- View or provide the claim PIN through the approved secure mechanism
- See claim instructions
- See Completed status after release

#### Branch Admin Behavior

- Scan or enter QR information
- Enter or verify PIN
- Confirm branch ownership
- Confirm payment state
- Verify claim token
- Release the order
- Complete the order
- View release evidence

#### Required Atomic Behavior May Include

- Claim-token verification
- Claim-token invalidation
- Release-record creation
- Order completion
- Status-history insertion
- Inventory-consumption calculation
- Branch-inventory row locking
- Inventory deduction
- Inventory-transaction insertion
- Idempotency
- Balance-ledger reconciliation
- Notification handling
- Guest-session termination
- Guest credential invalidation
- File-retention state changes

#### Possible Dependency Categories

- Protected secure-release function
- Protected inventory calculation
- Protected stock-changing operation
- Relevant RLS
- Server-side release operation
- Branch Admin release interface
- Customer claim interface
- Security tests
- Integration tests
- End-to-end tests

#### Completion Result

QA can test the complete lifecycle from order creation through secure release
and completion.

---

### 8.6 Slice F — Three-Module Integration and QA Handoff

#### Purpose

Verify the complete connected workflow before handing the build to formal QA.

#### Required Verification May Include

- Local database reset
- Database lint
- Targeted pgTAP tests
- Complete pgTAP suite
- Read-only database catalog review
- Type checking
- Application lint
- Production build
- Unit tests
- Component tests
- Integration tests
- End-to-end tests
- Role-isolation tests
- Branch-isolation tests
- Guest-session tests
- Private-file access tests
- Payment-idempotency tests
- Queue-sequencing tests
- Secure-release tests
- Inventory-reconciliation tests
- Manual responsive-layout review
- Manual keyboard-accessibility review
- Basic accessibility inspection
- QA fixture preparation
- QA account preparation

#### Completion Result

The following modules are declared ready for formal QA only when all applicable
required checks pass:

1. Registered Customer
2. Guest/Walk-in Customer
3. Branch Admin

---

## 9. Post-QA and Remaining System Slices

The vertical implementation approach continues after the first three modules
enter QA.

It remains the default delivery strategy until the complete SwiftPress system
is implemented, verified, and handed off.

---

### 9.1 QA Defect Resolution

Possible scope:

- Reproduce reported defects
- Confirm expected specification behavior
- Fix only verified defects
- Add regression coverage
- Re-run applicable checks
- Preserve architecture boundaries
- Document fixed defects
- Document deferred defects

---

### 9.2 Super Admin Branch Management

Possible scope:

- Create branch
- Assign Branch Admin
- Replace Branch Admin
- Activate branch
- Deactivate branch
- Preserve historical records
- Enforce exactly one active Branch Admin for each active branch

---

### 9.3 Super Admin Staff Management

Possible scope:

- Create Branch Admin authentication account
- Create Branch Admin profile
- Activate staff
- Deactivate staff
- Assign approved role
- Assign approved branch
- Replace Branch Admin safely
- Preserve authorization integrity

---

### 9.4 Global Configuration Management

Possible scope:

- Shop settings
- Services
- Standard pricing
- Photo Print options
- Photo Print pricing
- Book Binding rules
- Finishing configuration
- Tarpaulin settings
- Tarpaulin sizes
- Tarpaulin materials
- Tarpaulin rates
- Tarpaulin add-ons
- ETC baselines
- Provisional-value review
- Provisional-value promotion

---

### 9.5 Inventory Administration

Possible scope:

- Branch inventory view
- Restocking
- Manual adjustments
- Protected balance changes
- Inventory-transaction ledger
- Minimum-threshold management
- Consolidated inventory
- Reconciliation

---

### 9.6 Reporting and Export

Possible scope:

- Daily Sales
- Service Performance
- Branch Performance
- Inventory Status
- Inventory Movement
- Tarpaulin Production
- Customer Activity
- Queue Performance
- PDF export
- CSV export
- Branch-scoped access
- Consolidated Super Admin access

---

### 9.7 Final Security and Acceptance Closure

Possible scope:

- Complete RLS review
- Storage-policy review
- Function-permission review
- Secret-exposure review
- Authorization regression
- Accessibility review
- Performance review
- Data-retention verification
- Full-system end-to-end testing
- Acceptance-test preparation
- Deployment-readiness review

---

## 10. Dependency-Safe Task Selection

The next task must not be selected solely because it appears next in a generic
feature list.

Before approving a workflow slice, architecture must determine:

1. What is the next incomplete user-visible or operational workflow?
2. Which approved modules depend on it?
3. Which database behavior already exists?
4. Which database behavior remains incomplete?
5. Which security dependencies are required?
6. Which backend operations are required?
7. Which user-interface behavior is required?
8. Which tests are required?
9. Which work can safely remain deferred?
10. Whether the package remains reviewable as one unit
11. Whether the package must be narrowed
12. Whether the package must be split
13. Whether a migration is genuinely required

The correct next task is the smallest complete package that advances the next
approved end-to-end workflow without creating unsafe shortcuts.

### Split a Task When

- It contains unrelated workflows
- It contains independent security boundaries
- Its code cannot be reviewed reliably as one package
- Its fixtures become too broad to diagnose
- Its migration cannot be safely verified independently
- Its frontend and backend portions do not share one completion result
- Failure in one part would obscure another failure
- It requires several unresolved architecture decisions

### Keep a Task Combined When

- Every file is required for the same workflow
- Database and application changes do not produce useful behavior independently
- One integration-test family verifies the package
- Security boundaries remain clear
- Transaction boundaries remain clear
- The complete diff remains reviewable
- No unrelated architecture decision is hidden in the package

---

## 11. Package Scope Rules

Every vertical implementation package must identify:

- Phase
- Task name
- Workflow slice
- Modules affected
- Task type
- Architecture decision
- Exact files to create
- Exact files to modify
- Exact files that must remain unchanged
- Exact database objects
- Exact backend behavior
- Exact UI behavior
- Exact validation behavior
- Exact security requirements
- Exact error behavior
- Exact accessibility requirements
- Exact performance requirements
- Exact verification
- Exact exclusions
- Exact deferred work
- Exact human Git staging boundary
- Exact documentation update

A vertical package must not use broad instructions such as:

- Complete the backend
- Build the customer module
- Add security
- Finish inventory
- Implement payments
- Create all policies
- Finish the frontend
- Complete all reports

The scope must describe exact behavior.

---

## 12. Migration Rules Under Vertical Implementation

Vertical implementation does not change migration immutability.

Every committed migration is absolutely immutable.

A correction to deployed database behavior must use a new additive
Supabase CLI-generated timestamped migration.

Permanent database tests are immutable by default.

They must not be modified merely to make a new implementation pass.

A committed permanent test may be corrected only through a separate explicit,
narrowly scoped Human Technical Lead / Architecture-approved permanent-test
maintenance exception when repository and current-contract evidence proves
that the test itself contains a stale fixture, stale expectation, obsolete
temporary-state assumption, or another verified test defect.

An approved permanent-test correction must preserve or strengthen the
legitimate permanent contract and must never weaken a real security,
authorization, lifecycle, data-integrity, pricing, payment, queue, release, or
inventory requirement.

When a workflow slice requires a database change:

1. Architecture must explain why a migration is required.
2. The migration must use a new Supabase CLI-generated timestamp.
3. The timestamp must not be manually invented.
4. Existing migrations must remain unchanged.
5. Existing permanent tests must remain unchanged unless the current package
   separately contains an explicit approved narrow permanent-test correction.
6. Any approved permanent-test correction must identify the exact stale
   fixture or expectation and why the correction does not weaken the system
   contract.
7. The migration must follow repository conventions.
8. New database behavior must receive permanent pgTAP coverage.
9. Local database reset must pass.
10. Database lint must pass.
11. The targeted new or affected permanent test must pass.
12. Required surrounding regression tests must pass.
13. The complete permanent database suite must pass when required by the
    approved package.
14. Relevant catalog inspection must pass.
15. Remote Supabase must not be targeted without explicit approval.

A test failure must not be solved by deleting assertions, weakening expected
security behavior, or rewriting the test to match incorrect implementation.

When no database object or database behavior changes, migration instructions
must not be included.

A workflow slice may be application-only when all required database behavior
already exists.

---

## 13. Security and Data-Integrity Rules

Speed and QA deadlines must not weaken the approved security model.

Every workflow slice must evaluate applicable areas:

- Authentication
- Authorization
- Customer ownership
- Branch scope
- Guest-session scope
- Row Level Security
- Function execution privileges
- Protected-owner privileges
- Private Storage
- Signed file access
- Input validation
- Transaction boundaries
- Row locking
- Idempotency
- Append-only records
- Immutable snapshots
- Error handling
- Secret exposure
- Privacy
- Audit evidence
- Inventory reconciliation
- Regression risk

The following shortcuts are prohibited:

- Broad anonymous table access
- Broad authenticated table access
- Frontend-controlled payment success
- Frontend-controlled order status
- Frontend-controlled final totals
- Frontend-controlled queue positions
- Frontend-controlled claim validity
- Frontend-controlled inventory deductions
- Service-role keys in browser code
- Public customer-file URLs
- Hardcoded authoritative prices
- Hardcoded authoritative inventory consumption
- Duplicate business logic across modules
- Unsafe RLS bypass grants
- Disabling tests
- Weakening constraints to make fixtures pass
- Modifying committed migrations to fix new behavior
- Returning raw claim credentials in logs
- Logging private customer data
- Using production secrets in tests
- Using production credentials in fixtures

---

## 14. Shared-Code and Reuse Rules

The three target modules share one operational workflow.

Shared logic should be implemented once where appropriate.

Potential shared areas include:

- Service metadata
- Order-status presentation
- File validation
- Cost display
- Error formatting
- Date formatting
- Currency formatting
- Branch display
- Authentication handling
- Role handling
- Loading states
- Empty states
- Confirmation dialogs
- Notification presentation
- Claim-status presentation
- API response types
- Server-side validation utilities

Shared code must not remove required role differences.

Examples:

- Registered Customers choose an eligible branch.
- Guests receive their branch through the QR session.
- Branch Admins are restricted to their assigned branch.
- Super Admins have approved global access.

Reuse must preserve these distinctions.

---

## 15. Verification Selection

Verification must match the actual task type.

Do not run irrelevant checks only to create a longer report.

Do not omit relevant checks only to save time.

### 15.1 Database-Only Task

Applicable checks may include:

- Static SQL review
- Prohibited-content scan
- Local Supabase reset
- Database lint
- Targeted pgTAP test
- Complete pgTAP suite
- Catalog inspection
- Git diff check
- Final working-tree review

### 15.2 Application-Only Task

Applicable checks may include:

- Type checking
- Application lint
- Production build
- Unit tests
- Component tests
- Integration tests
- Manual UI verification
- Accessibility checks
- Git diff check
- Final working-tree review

### 15.3 Cross-Layer Task

Applicable checks may include:

- Local Supabase reset
- Database lint
- Targeted pgTAP test
- Complete database suite
- Catalog inspection
- Type checking
- Application lint
- Production build
- Unit tests
- Component tests
- Integration tests
- End-to-end tests
- Manual UI verification
- Accessibility checks
- API verification
- Server-action verification
- Role-isolation verification
- Branch-isolation verification
- Git diff check
- Final working-tree review

Every completion report must distinguish:

- Expected results
- Actual results
- Passed checks
- Failed checks
- Blocked checks
- Checks not run
- Warnings
- Deviations
- Environment limitations

No task may be declared complete when required verification has failed or was
not executed.

---

## 16. Git and Change-Control Rules

The human developer controls all Git write operations.

Codex and architecture review must not:

- Stage files
- Commit
- Amend commits
- Push
- Force-push
- Merge
- Rebase
- Switch branches
- Delete branches
- Rewrite history
- Discard user changes
- Deploy

At the end of implementation, Codex must report:

- Repository root
- Current branch
- Current HEAD
- Working-tree status
- Changed files
- Untracked files
- Staged files
- Diff statistics
- Complete relevant diff
- Files intentionally unchanged
- Verification results
- Warnings
- Deviations
- Suggested commit message

After architecture approval, the human developer performs:

1. Exact-path staging
2. Staged diff inspection
3. Commit
4. Commit inspection
5. Push
6. Fetch
7. Local and remote hash comparison
8. Ahead and behind comparison
9. Final working-tree review

Progress documentation should be committed separately unless architecture
explicitly approves including documentation in the implementation commit.

---

## 17. Progress Tracking

Every completed workflow slice must be recorded in:

`docs/development-progress.md`

The progress entry should include:

- Slice name
- Phase
- Modules affected
- Task type
- Architecture decision
- Files created
- Files modified
- Files intentionally unchanged
- Database objects created or changed
- Backend behavior implemented
- UI behavior implemented
- Security behavior implemented
- Accessibility behavior verified
- Commands executed
- Verification results
- Test totals
- Warnings
- Failures and corrections
- Assumptions
- Deviations
- Deferred work
- Implementation commit
- Documentation commit
- Push status
- Synchronization state
- Deployment status
- Current QA-readiness status

Use one of these status values:

- `PLANNED`
- `APPROVED`
- `IN IMPLEMENTATION`
- `IMPLEMENTED — AWAITING REVIEW`
- `VERIFIED`
- `COMMITTED`
- `PUSHED`
- `READY FOR QA`
- `IN QA`
- `QA DEFECTS FOUND`
- `QA PASSED`
- `BLOCKED`
- `DEFERRED`

---

## 18. Workflow Slice Progress Tracker

| Slice | Primary Modules | Status | Architecture Approval | Implementation Commit | QA Status |
|---|---|---|---|---|---|
| Registered-Customer Book Binding + B&W + Colored + Photo Print service verticals | Registered Customer | QA PASSED | Approved through completed bounded service packages and final Photo closure | Book Binding/B&W/Colored closure checkpoint `7281b70470ee41608275ae846f1fd0fb3b62bfca`; Photo functional closure checkpoint `df9ace33e10e91c0204e586c3f714ac25977b016` | Closed and frozen for approved four-service scope |
| Shared application and authorization foundation | Registered, Guest, Branch Admin | IN IMPLEMENTATION | Registered foundation and completed Registered service dependencies implemented; Guest and complete Branch Admin scope require separate approval | Multiple completed checkpoints | Registered foundation verified; Guest/Branch Admin scope remains |
| Registered and walk-in order intake | Registered, Guest, Branch Admin | IN IMPLEMENTATION | Registered Book Binding/B&W/Colored/Photo intake implemented; Registered Tarpaulin and Guest intake remain separately scoped | Multiple completed checkpoints | Four completed Registered service verticals passed; Guest and Tarpaulin remain |
| Payment and order finalization | Registered, Guest, Branch Admin | IN IMPLEMENTATION | Registered PayMongo finalization implemented for the completed Book Binding/B&W/Colored/Photo service scope; Guest Cash/counter-GCash confirmation remains | Multiple completed checkpoints through Photo closure | Completed four-service Registered payment/finalization scope verified |
| Queue, production, tracking, and notifications | Registered, Guest, Branch Admin | IN IMPLEMENTATION | Standard-Queue and production lifecycle contracts exist for the completed Registered services; broader Guest and complete Branch Admin application scope remains | Multiple completed checkpoints | Completed Registered service contracts verified; Guest/Branch Admin module completion pending |
| Claim, release, completion, inventory, and cleanup | Registered, Guest, Branch Admin | IN IMPLEMENTATION | Protected backend lifecycle exists across completed Registered service verticals; remaining Guest cleanup and complete Branch Admin application scope require separate approval | Multiple completed checkpoints | Book Binding, Colored, and Photo human-accepted; B&W backend permanently verified; Guest/Branch Admin scope pending |
| Registered-Customer Tarpaulin Printing vertical | Registered Customer | PLANNED | Requires fresh dependency-safe Architecture review before implementation | — | Not ready |
| Guest/Walk-in Customer module | Guest/Walk-in, Branch Admin dependency | PLANNED | Dedicated module branch `module-guest-walkin`; exact implementation packages require fresh Architecture approval | — | Not ready |
| Complete Branch Admin module | Branch Admin | PLANNED | Begins only through its separately approved module sequence on `module-branch-admin`; existing shared staff infrastructure must be reused | — | Not ready |
| Three-module integration and QA handoff | Registered, Guest, Branch Admin | PLANNED | Pending remaining Registered Tarpaulin, Guest/Walk-in, and complete Branch Admin scope as required by the approved QA milestone | — | Not ready |
| Super Admin branch and staff management | Super Admin | DEFERRED | Pending | — | Not ready |
| Global configuration management | Super Admin | DEFERRED | Pending | — | Not ready |
| Consolidated inventory and reporting | Super Admin | DEFERRED | Pending | — | Not ready |
| Full-system security and acceptance closure | All modules | DEFERRED | Pending | — | Not ready |

This tracker records the current delivery state as of the September 5, 2026
verified checkpoint.

The following Registered-Customer service verticals are complete and frozen for
their approved scopes:

1. Book Binding
2. B&W Print
3. Colored Print
4. Photo Print

Completion of those four service verticals does not authorize or imply
completion of:

- Registered-Customer Tarpaulin Printing
- Guest/Walk-in Customer
- complete Branch Admin module
- Super Admin
- consolidated reporting
- final system-wide QA
- final security acceptance
- final accessibility acceptance
- final production/acceptance closure

Existing shared infrastructure implemented through the completed Registered
service verticals must be reused by later Guest/Walk-in and Branch Admin work
where applicable.

Guest/Walk-in development must use:

`module-guest-walkin`

Complete Branch Admin module development must use:

`module-branch-admin`

Guest/Walk-in and Branch Admin must not be developed together on one functional
module branch.

The approved separate developer sequence remains:

`Guest/Walk-in`
→ verification/integration checkpoint
→ `Branch Admin`

Tarpaulin remains the only incomplete Registered-Customer orderable service
vertical unless the Human Technical Lead explicitly changes its ownership or
priority.

Every remaining implementation package still requires a fresh repository scan,
dependency-safe Architecture review, and explicit bounded approval before
repository files may be changed.

---

## 19. Current Explicit Exclusions

The adoption of vertical implementation does not itself authorize:

- Any new migration
- Any new database function
- Any new trigger
- Any new RLS policy
- Any new database view
- Any new report
- Any new API route
- Any new server action
- Any new application page
- Any package installation
- Any framework upgrade
- Any dependency upgrade
- Any schema modification
- Any remote deployment
- Any remote Supabase change
- Any Git write operation

The next task remains unapproved until a separate architecture review identifies
the correct dependency-safe end-to-end workflow slice.

---

## 20. Completion of the Vertical Implementation Plan

The vertical implementation approach remains active through full SwiftPress
completion.

### First Milestone

The first milestone is reached when these modules are ready for formal QA:

1. Registered Customer
2. Guest/Walk-in Customer
3. Branch Admin

### Second Milestone

The second milestone is reached when:

- QA defects for the first three modules are resolved
- Super Admin workflows are implemented
- Global configuration workflows are implemented
- Inventory administration is implemented
- Reporting is implemented
- Remaining security controls are complete

### Final Milestone

The final milestone is reached when:

- All approved modules are complete
- All approved workflows are complete
- Required database verification passes
- Required application verification passes
- Required security verification passes
- Required accessibility verification passes
- Required end-to-end testing passes
- Acceptance testing is complete
- Deployment is separately reviewed and approved
- Project documentation is current
- No unresolved critical blocker remains

---

## 21. Final Operating Principle

Use this workflow for all remaining SwiftPress development:

```text
Architecture identifies the next dependency-safe incomplete end-to-end
workflow slice, prioritizing the current approved delivery target
→ Codex performs a read-only repository, document, and cross-layer dependency
review
→ Architecture resolves discrepancies and approves the exact bounded scope
→ Architecture provides the complete 11-section implementation package
→ Codex implements only the approved changes
→ Codex runs all task-relevant verification
→ Architecture reviews the actual diff and execution evidence
→ Human developer stages, commits, and pushes
→ Local and remote synchronization is verified
→ Progress documentation is updated
→ The next dependency-safe workflow slice begins
```

Correctness, architecture alignment, migration immutability, security, data
integrity, accessibility, testability, and maintainability take priority over
speed.

Vertical implementation is intended to improve delivery efficiency by
finishing connected workflows.

It must not be used to remove safeguards, bypass architecture review, weaken
verification, or alter the approved SwiftPress system design.
