# SwiftPress Final Physical Database Schema Design v3.2

> **Status:** Canonical Git-tracked current implementation source for the SwiftPress physical database schema. The Version 3.2 PDF remains the historical clean baseline. Explicit approved post-v3.2 amendments recorded in this Markdown supersede conflicting Version 3.2 baseline statements for current implementation and verification.
>
> **Project path:** `docs/architecture/physical-database-schema.md`
>
> **Generated archival PDF:** `SwiftPress_Final_Physical_Database_Schema_Design_v3.2.pdf`
>
> **Version:** 3.2 baseline with approved post-v3.2 implementation amendments
>
> **Revision date:** August 4, 2026 baseline; current amendments recorded separately in this Markdown
>
> **Supersedes:** Version 3.1 and all earlier physical-schema text.
>
> **Artifact authority:** The Git-tracked Markdown controls the current SwiftPress physical database implementation contract. The PDF remains an archival rendering of the clean Version 3.2 baseline and may intentionally differ where this Markdown records an explicitly approved post-v3.2 amendment. The archival PDF is not regenerated for every implementation amendment unless the Human Technical Lead explicitly orders a new consolidated document revision.
>
> **Approved Version 3.2 changes:** Corrected the `inventory_usage_rules_active_selector_uidx` enum expressions so the index is PostgreSQL-executable and preserves null semantics; explicitly assigned service-selector compatibility and irrelevant-selector null enforcement to the later protected validation-function/trigger phase; updated verified structural progress through Migration 24.

---

## Current Approved Post-v3.2 Implementation Amendments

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


### Complete Inventory + Finishing Semantics Correction — October 2, 2026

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


### Branch Admin Order Detail Queue Projection Production QA Correction — September 30, 2026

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

### Branch Admin Standard Queue Production QA Correction — September 30, 2026

**VERIFIED AND HOSTED IN `cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7`**. Production QA after deployed
`deaf16bb6540a006b674ba02c45d3dbdd934e240` found Confirmed Orders
pagination used `created_at` before effective position projection. A correctly
projected Queue #1 entered protected Start Processing but failed with SQLSTATE
`23505` on `queue_active_branch_lane_position_uidx` in same-lane active
position normalization. Protected mutation selection agreed on the same order;
capacity was 3 with 0 in use. Transaction rollback preserved Confirmed state.
A direct SQL Editor diagnostic call to protected
`public.swiftpress_order_duration_seconds(uuid)` returned SQLSTATE `42501`,
`permission denied for function swiftpress_order_duration_seconds`, because
that diagnostic execution context lacked direct `EXECUTE` authority. This was
diagnostic context only. The actual Branch Admin Start Processing failure was
SQLSTATE `23505`, `duplicate key value violates unique constraint
queue_active_branch_lane_position_uidx`, inside
`public.swiftpress_start_next_standard_order(uuid,text)` during active Standard
same-lane queue-position normalization; rollback preserved the target order as
Confirmed. The helper remains protected.

The additive `20260930073000_branch_admin_standard_queue_production_qa_correction.sql`
replaces fixed-offset normalization with ascending row-by-row updates of active
positions within the same branch Standard lane. It also projects the existing
protected effective Standard schedule before Confirmed-list `LIMIT/OFFSET`.
Tarpaulin keeps its persisted independent lane position. No table or index is
added or removed; the 40-table contract remains. Human local verification
passed Tests 188 (87/87), 187 (37/37), 153 (64/64), and 159 (53/53), plus
TypeScript, production build, and `git diff --check`. Neither corrected function
has a database-lint finding; overall lint remains nonzero only for the
unrelated `public.release_registered_customer_file_analysis_attempt`
`pg_catalog.greatest(...)` baseline finding. Independent source, security, and
eight-path scope review found no defect. The verifier's build and database
execution was blocked by its environment; the Human Technical Lead completed
those checks successfully and considers verification complete. This prior
correction is integrated into `database-architecture`; its migration is hosted,
and Vercel production is READY on `cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7`.
Renewed production QA found the Order Detail projection follow-up above.

### Effective Standard Queue Position — September 29, 2026

`public.queue_entries.position` is protected persisted lane position and FIFO
tie-break evidence. It is not the staff-visible Standard production rank. The
staff-visible effective position is derived by the protected, branch-scoped
`public.get_branch_standard_queue_schedule()` read projection. It incorporates
Walk-in priority, FIFO within each order type, and one earliest waiting
Registered turn after five consecutive Walk-in production starts. The
projection also reports Standard capacity and whether only effective Queue #1
may start now. The protected Start Processing transaction remains final
mutation authority. No queue table or column changes; the 40-table contract
remains. The historical Version 3.2 transcription below is unchanged.

Version 3.2 and the reproduced Version 3.2 PDF page body below remain the
historical clean physical-schema baseline.

Later applied migrations and explicitly approved implementation contracts in
this section form the current Git-tracked physical-schema overlay.

For current SwiftPress implementation, verification, onboarding, and future
module development:

1. An amendment in this section supersedes any conflicting Version 3.2
   baseline statement.
2. The historical Version 3.2 body must not be interpreted as a second current
   physical authority where an amendment explicitly replaces it.
3. Historical migration counts, table-completion counts, "next table" statements,
   RLS checkpoints, deferred-function statements, and implementation-status
   language inside the reproduced Version 3.2 body are point-in-time baseline
   records unless a current amendment confirms them.
4. Committed migrations remain the exact immutable physical implementation
   history for already-created database objects.
5. Current implementation/module status is tracked in
   `docs/development-progress.md`.
6. Exactly 40 SwiftPress public application tables remain the approved table
   architecture. A 41st application table requires explicit Human Technical
   Lead architecture approval.
7. Later module development must extend the current protected architecture and
   must not recreate parallel tables or authority paths merely because the
   historical Version 3.2 body predates later migrations.
8. An unexplained conflict between the amendment layer and current committed
   migration/repository evidence must stop implementation for Human Technical
   Lead resolution.

The amendments below therefore supersede conflicting Version 3.2 statements
for all affected implemented contracts, not only Photo Print.

### Cross-Service Current Physical Contract — September 5, 2026

The following implemented physical contracts supersede conflicting historical
Version 3.2 statements for current SwiftPress development.

---

#### Current 40-Table Architecture Boundary

SwiftPress contains exactly:

`40`

public application tables, excluding Supabase-managed:

`auth.users`

All 40 approved application tables have been created through committed migration
history.

The final two application tables are:

39. `public.inventory_usage_rules`
40. `public.inventory_transactions`

No currently approved completed service vertical creates another application
table.

Photo Print also reuses the existing 40-table architecture.

A new application Table 41 must not be created without explicit architecture
approval from the Human Technical Lead.

The historical Version 3.2 sections that report:

- Migration 24 as the latest completed migration;
- 38 of 40 application tables;
- `inventory_usage_rules` as the next dependency-safe table; or
- `inventory_transactions` as not yet implemented

are retained only as Version 3.2 baseline history.

They are not the current implementation state.

The exact current migration count, current Git SHA, deployment state, permanent
test totals, and active package are maintained in the current repository and
`docs/development-progress.md` rather than duplicated as a permanent schema
constant here.

Every committed migration remains immutable.

Corrections require a new additive timestamped migration.

---

#### Canonical Production-Artifact Physical Contract

`public.order_files` contains:

`canonical_sha256_hex`

as the trusted SHA-256 fingerprint of the canonical production artifact.

Direct PDF:

- uploaded original PDF is canonical;
- `canonical_sha256_hex = sha256_hex`.

Converted DOCX:

- original DOCX remains private source/provenance;
- validated LibreOffice-generated PDF becomes canonical;
- `canonical_sha256_hex` stores the generated PDF SHA-256;
- canonical readiness requires the trusted generated-PDF metadata required by
  the implemented pipeline.

The shared canonical artifact path applies to:

- `bw_print`
- `colored_print`
- `book_binding`

AFA for those services resolves the eligible canonical production artifact
through the protected canonical-analysis boundary.

Proceed locks canonical artifact identity/fingerprint.

Historical locked, paid, or Completed rows are not silently regenerated or
rewritten.

Post-lock artifact substitution must fail closed.

Tarpaulin remains outside AFA but must reuse the canonical DOCX conversion path
where its future DOCX production flow requires conversion.

Photo Print does not use this document-canonicalization path.

Its validated original JPG/JPEG/PNG image is its Photo production artifact.

---

#### Secure Canonical Viewer Physical Boundary

Canonical production-file access remains behind protected authenticated
server-side resolution.

Private Storage remains authoritative.

Do not introduce:

- public customer-file URLs;
- permanent signed customer-file URLs;
- browser service-role credentials;
- browser-authoritative private bucket/object paths; or
- a second independent staff production-file path.

Customer and Branch Admin capability is derived through trusted
ownership/branch authorization.

Branch Admin staff printing uses the same canonical PDF that the protected
viewer resolves.

---

### B&W Print V8 Physical Amendment

Current analyzer identity:

`bw-printable-visual-v8`

Current locked B&W pricing/production snapshot:

version `4`

The Version 3.2 coverage/rate interpretation that treats ordinary
`graphic_presence` as one general "With logo or graphic" page price is
superseded by the implemented V8 pricing/snapshot contract.

Current B&W base commercial pricing:

| Commercial coverage | Base amount |
|---|---:|
| BLANK | PHP 0.00 |
| 0.00–25.00% nonblank | PHP 1.50 |
| 25.01–50.00% | PHP 3.00 |
| 50.01–75.00% | PHP 4.00 |
| 75.01–100.00% | PHP 5.00 |

Current eligible ordinary-visual surcharge:

| Ordinary non-logo visual union | Additional amount |
|---|---:|
| 0.00–8.57% | PHP 0.00 |
| 8.58–13.29% | PHP 1.00 |
| 13.30–19.95% | PHP 2.00 |
| 19.96–100.00% | PHP 3.00 |

The confirmed-logo mixed-text surcharge is:

`PHP 2.00`

once per eligible page.

The protected V8 pricing/snapshot implementation preserves these composition
families:

- text-only;
- mixed text + ordinary visual;
- visual-only/no qualifying text;
- mixed text + confirmed logo;
- mixed text + confirmed logo + other ordinary visual; and
- visual-only confirmed logo.

The confirmed-logo region is excluded from the ordinary visual union before
ordinary visual-surcharge calculation.

Visual-only logo content participates in visual-only base-union pricing and
does not receive a separate logo surcharge.

A genuine blank page remains represented in source/AFA state but:

- costs PHP 0.00;
- produces no physical printed page;
- consumes no paper;
- consumes no toner;
- consumes no page-attributable finishing; and
- contributes no page-production ETC.

An all-blank B&W submission cannot Proceed.

Physical toner consumption continues to use:

`black_coverage_pct`

Customer pricing uses the approved commercial-coverage/V8 snapshot contract.

After the Version 4 snapshot is locked, downstream protected payment,
finalization, ETC, queue, release, paper, toner, and applicable lamination
operations use already-snapshotted production facts rather than reconstructing
those facts from mutable raw AFA rows.

No new application table is required by B&W V8.

---

### Colored Print V5 Physical Amendment

Current analyzer identity:

`colored-printable-color-v5`

The Version 3.2 two-tier Colored pricing model and provisional 50% boundary are
superseded.

#### Colored Pricing Coverage Column

`public.file_page_analyses` includes the customer-pricing coverage field:

`colored_pricing_coverage_pct`

This field is distinct from:

`colored_coverage_pct`

and:

`black_coverage_pct`

Current meanings:

- `colored_pricing_coverage_pct`:
  customer Colored tier classification;
- `colored_coverage_pct`:
  physical colored-ink consumption evidence;
- `black_coverage_pct`:
  physical black-ink/toner consumption evidence.

Inventory consumption must not substitute
`colored_pricing_coverage_pct` for physical ink coverage.

#### Colored Page Families

The protected V5 contract distinguishes:

- BLANK;
- MONOCHROME; and
- actual-color pages.

BLANK:

- PHP 0.00;
- no physical printed page;
- no page-attributable paper/ink consumption.

MONOCHROME:

- follows the compatible B&W pricing family.

Actual-color pricing tiers:

| `colored_pricing_coverage_pct` | Amount |
|---|---:|
| >0.00–17.29% | PHP 5.00 |
| 17.30–26.73% | PHP 8.00 |
| 26.74–40.97% | PHP 10.00 |
| 40.98–100.00% | PHP 15.00 |

No separate logo/image/graphic surcharge is added to the current Colored
customer price.

#### A5 and Colored Paper-Stock Extension

The implemented paper-size contract includes:

`a5`

for the approved service-gated Colored C2S path.

A5 must not be interpreted as automatically valid for every document service.

The implemented Colored paper-stock family distinguishes Standard Bond from the
approved C2S stock selections.

Approved Standard Bond sizes:

- Short
- A4
- Long

Approved C2S sizes:

- A4
- A5

The approved C2S stock values are:

- `c2s_glossy_120`
- `c2s_glossy_150`
- `c2s_matte_150`

The implemented Colored-specific submission selector is:

`colored_paper_stock`

on:

`public.order_submissions`

This selector belongs to the Colored workflow and records the approved
Colored-paper-stock selection required by the protected implementation.

It must not be treated as a generic paper selector for another service.

Standard Bond continues to use the approved document paper-size path.

A service must not fabricate a C2S stock value merely to represent Standard
Bond.

For non-Colored service families:

`colored_paper_stock`

must not be used as an authoritative configuration selector.

Guest/Walk-in Colored Print must reuse the same persisted Colored stock
contract rather than introducing a Guest-specific paper-stock column or
parallel configuration model.

The current Colored pricing contract does not create an independent customer
C2S premium surcharge.

Physical inventory behavior remains separate from customer pricing.

The physical stock selection and physical coverage fields must continue to feed
the approved inventory path.

No additional application table is required by the A5/C2S extension.

---

### Durable AFA Work and Worker-Lease Physical Amendment

`public.file_analyses` remains both:

- the persisted AFA lifecycle record; and
- the durable database-backed AFA work-state authority.

The durable worker implementation extends the AFA row with worker/lease/retry
state, including:

- worker ownership;
- lease expiration; and
- attempt count.

The implemented physical worker state includes the fields:

- `worker_id`
- `lease_expires_at`
- `attempt_count`

The protected worker-function family supports the required current behavior for:

- claiming queued work;
- lane-aware claiming;
- lease renewal;
- stale-lease recovery;
- bounded retries;
- successful attempt completion; and
- failed attempt completion.

The current workload classes are:

- `interactive`
- `general`

The durable AFA queue continues to use:

`public.file_analyses`

No separate `analyzer_jobs`, `analysis_jobs`, or other new application table is
authorized.

AFA remains limited to:

- `bw_print`
- `colored_print`
- `book_binding`

No AFA row is created for:

- `photo_print`
- `tarpaulin_printing`

The current analyzer status enum remains:

- `queued`
- `processing`
- `completed`
- `failed`

No `not_required` value is introduced.

Independent external worker autoscaling remains a separate infrastructure
follow-up and does not alter this persisted database contract.

---

### Narrow Registered-Customer Pre-Proceed Cancellation Physical Amendment

The protected Registered-Customer cancellation implementation does not add:

- an application table;
- an `order_status = cancelled`; or
- a generic administrative cancellation lifecycle.

The bounded cancellation path reuses:

`submission_status = expired`

for the eligible active pre-Proceed submission lifecycle.

Current eligible document-service scope:

- `bw_print`
- `colored_print`
- `book_binding`

Protected cancellation requires the submission to remain before Proceed and
before successful payment/final order creation.

`configuration_locked_at`

must not represent an already-Proceeded configuration for the cancellable
pre-order path.

The protected cancellation family coordinates unfinished submission/file/AFA
state and retires the eligible pre-order workflow without fabricating a
successful payment, finalized order, queue entry, claim record, release record,
or inventory transaction.

The existence of this narrow submission cancellation does not authorize:

- cancellation of a successful payment;
- cancellation of a finalized order;
- Branch Admin order cancellation;
- Super Admin order cancellation;
- a new `cancelled` enum value; or
- automatic extension to other services.

Applied cancellation migrations remain immutable.

---

### Historical Order Branch Physical Amendment

`public.orders.branch_id`

is the historical branch identity of a finalized order.

A Registered Customer's later current branch selection does not update
historical:

`orders.branch_id`

Customer history queries must preserve authorized ownership visibility even when
the customer's current branch-selection context differs from the historical
order branch.

Branch Admin authorization continues to compare the persisted order branch with
the administrator's assigned branch.

Historical order branch identity must not be rewritten as a consequence of
future branch-selection changes.

---

### Inventory Usage Selector Validation — Current State

The Version 3.2 historical text describes service-selector validation as a
later implementation phase.

That description is superseded for current implementation.

The protected inventory selector-validation phase has been implemented through:

`public.validate_inventory_usage_rule()`

The current protected validator enforces the approved selector-family and
persisted-parent boundaries, including the applicable rules for:

- B&W Print;
- Colored Print;
- Book Binding;
- Photo Print;
- Tarpaulin Printing;
- coverage-tier ownership;
- Photo option eligibility;
- finishing selection;
- Tarpaulin material;
- Tarpaulin add-ons;
- active-parent validation; and
- rejection of service-incompatible selectors.

Photo Studio remains excluded from inventory-usage rules.

Folder remains excluded from stock consumption because Folder is not an
inventory-tracked item under the current scope.

Future inventory changes must extend this protected validation architecture
rather than bypassing it.

---

### Current Handoff Interpretation of the Historical Version 3.2 Body

For current onboarding and implementation, the following historical Version 3.2
statements are explicitly point-in-time baseline material where they conflict
with committed later implementation:

- the 24-migration implementation count;
- the 38-of-40 application-table checkpoint;
- `inventory_usage_rules` as a future next table;
- `inventory_transactions` as not yet implemented;
- inventory selector validation described as future work;
- the paper-size enum ending at A4;
- the absence of Colored-specific C2S/A5 state;
- the absence of `colored_pricing_coverage_pct`;
- the pre-V8 B&W coverage/rate interpretation;
- the pre-V5 Colored pricing interpretation;
- `file_analyses` without current durable worker lease/retry state;
- the absence of the current canonical production fingerprint/path;
- the absence of the narrow pre-Proceed Registered cancellation contract; and
- old implementation/deployment/test counts presented as "current".

The historical Version 3.2 body remains the clean original physical-design
baseline.

The current physical implementation must apply this amendment section and the
committed immutable migration history before relying on a conflicting historical
baseline statement.

### Registered-Customer Photo Print Physical Contract — September 5, 2026

Authoritative deployed migration:

`20260903201251_complete_registered_customer_photo_print.sql`

Migration state:

deployed and immutable

Public SwiftPress application tables after deployment:

exactly `40`

The Photo migration does not create an additional application table.

#### `services` — `photo_print`

Current `photo_print` service values include:

- `maximum_files = 1`
- allowed extensions:
  `jpg`, `jpeg`, `png`
- allowed MIME types:
  `image/jpeg`, `image/png`
- `requires_afa = false`
- `queue_lane = 'standard'`
- `estimate_mode = 'queue_based'`

The Version 3.2 provisional Photo `maximum_files = 10` value is superseded.

#### `photo_print_options`

Current active Package options:

- `package_1x1`
- `package_2x2`
- `package_passport`
- `package_combination`

Current active Loose options:

- `loose_cute`
- `loose_wallet`
- `loose_3r`
- `loose_4r`
- `loose_5r`
- `loose_8r`

Photo Studio remains represented as display-only and non-orderable.

Current Package default material:

`matte`

Current Package material display name:

`Matte Photo Paper`

The Version 3.2 provisional Glossy Package default is superseded.

Package configuration requires White Background.

Package definitions:

- 1×1 — 7 × 1×1 pieces/set
- 2×2 — 4 × 2×2 pieces/set
- Passport — 5 passport pieces/set
- Combination — 2 × 2×2 + 6 × 1×1 pieces/set

Protected Package option configuration contains the authoritative add-on
metadata:

- With Name — PHP 10 — 240 ETC seconds
- Formal Attire — PHP 20 — 240 ETC seconds
- Toga — PHP 70 — 240 ETC seconds

#### Package Selection Validation

With Name is independent.

Formal Attire and Toga are mutually exclusive.

Protected validation rejects an add-on array that includes both Formal Attire
and Toga.

When With Name is selected:

- Name to Display must exist
- Name to Display must not be blank

Name to Display is invalid when With Name is not selected.

Loose Photo Print cannot contain Package add-ons or Name to Display.

#### `photo_print_rates`

Current active Package base rates:

- 1×1 — PHP 30
- 2×2 — PHP 50
- Passport — PHP 50
- Combination — PHP 60

Package rate rows use `material IS NULL` because the Package's production
material is fixed by its protected option configuration.

Current active Loose rates:

- Cute — PHP 4 Glossy / PHP 5 Matte
- Wallet — PHP 5 Glossy / PHP 7 Matte
- 3R — PHP 8 Glossy / PHP 10 Matte
- 4R — PHP 10 Glossy / PHP 12 Matte
- 5R — PHP 15 Glossy / PHP 18 Matte
- 8R — PHP 50 Glossy / PHP 70 Matte

#### Photo ETC

Photo ETC baselines include:

- Package preparation:
  420 seconds per order
- per physical piece:
  45 seconds

Each selected Package editing add-on contributes:

240 seconds

Package ETC is therefore:

`420 + (240 × valid selected add-on count) + (45 × physical pieces)`

Loose ETC is:

`45 × physical pieces`

#### Analysis Boundary

Photo Print source images are validated but Photo Print does not produce:

- `file_analyses`
- `file_page_analyses`

Photo Print does not use the canonical document/AFA processing pipeline.

#### Photo Inventory

The current provisional inventory implementation uses:

- `a4_matte_photo_paper`
- `a4_glossy_photo_paper`

Current hidden deterministic A4-equivalent consumption coefficients:

Loose:

- Cute — 0.0834
- Wallet — 0.1112
- 3R — 0.2500
- 4R — 0.5000
- 5R — 0.5000
- 8R — 1.0000

Package:

- 1×1 — 0.0796
- 2×2 — 0.2000
- Passport — 0.1389
- Combination — 0.1682

The Photo inventory rules are explicitly provisional.

Their formula metadata records that confirmed shop stock usage is false.

These coefficients therefore must not be treated as client-confirmed physical
stock dimensions or cutting-layout truth.

#### Verification State

Permanent Test 075:

`72 / 72 PASS`

Hosted migration history:

synchronized through `20260903201251`

Hosted post-deployment dry-run:

`Remote database is up to date.`

Public application-table contract:

exactly `40`

### Registered-Customer Tarpaulin Physical Contract — September 7, 2026

Authoritative completion migration:

`20260906160442_complete_registered_customer_tarpaulin_print.sql`

Hosted state:

applied and verified exactly once.

The migration is committed and immutable.

Public SwiftPress application tables after Tarpaulin completion:

exactly `40`.

No 41st application table was created.

---

#### `services` — `tarpaulin_printing`

Current configured service contract:

- `is_active = true`
- `allows_registered_orders = true`
- `allows_walk_in_orders = false`
- `requires_afa = false`
- `maximum_files = 1`
- `maximum_file_size_bytes = 104857600`
- `queue_lane = 'tarpaulin'`
- `estimate_mode = 'production_window'`

Allowed extensions:

- `pdf`
- `docx`
- `png`
- `jpg`
- `jpeg`

Allowed MIME types:

- `application/pdf`
- `application/vnd.openxmlformats-officedocument.wordprocessingml.document`
- `image/png`
- `image/jpeg`

---

#### `tarpaulin_settings`

Current singleton configuration values:

- `measurement_unit = 'ft'`
- `minimum_short_side_ft = 1`
- `minimum_long_side_ft = 1`
- `maximum_short_side_ft = 10`
- `maximum_long_side_ft = 25`
- `dimension_increment_ft = 1`
- `minimum_billable_area_sq_ft = 1`
- `maximum_quantity = 10`
- `recommended_resolution_dpi = 150`
- `production_day_basis = 'calendar_days'`

These are current persisted configuration values.

They do not rewrite the historical Version 3.2 structural defaults.

---

#### `tarpaulin_sizes`

Current active normalized size rows:

`21`

Active sizes:

- 1×1
- 2×3
- 2×4
- 2×5
- 3×4
- 3×5
- 3×6
- 4×6
- 4×8
- 5×8
- 5×10
- 6×10
- 6×12
- 6×15
- 6×20
- 6×25
- 8×10
- 8×20
- 10×10
- 10×20
- 10×25

---

#### `tarpaulin_materials`

Current active material rows:

- `vinyl_10oz`
  → 10 oz Economy Vinyl
- `vinyl_13oz`
  → 13 oz Standard Scrim Vinyl
- `vinyl_15oz`
  → 15 oz Heavy-Duty Vinyl

Current default:

`vinyl_13oz`

Only one active material is default.

---

#### `tarpaulin_rates`

Current active fixed rate rows:

`63`

The rows represent:

`21 sizes × 3 active materials`

Every active customer-offered size/material combination has an explicit stored
rate.

Runtime interpolation is not authoritative.

Runtime percentage material multiplication is not authoritative.

---

#### `tarpaulin_addon_options` and `tarpaulin_addon_rates`

Current active add-on codes:

- `four_corner_eyelets`
- `perimeter_eyelets`
- `hemming_all_sides`
- `layout_design`

Current rate contract:

`four_corner_eyelets`

- charging basis:
  `included_in_base`
- amount:
  `0`

`perimeter_eyelets`

- charging basis:
  `per_eyelet`
- amount:
  `5`

`hemming_all_sides`

- charging basis:
  `per_linear_foot`
- amount:
  `10`

`layout_design`

- charging basis:
  `per_submission`
- amount:
  `300`
- minimum extra production seconds:
  `0`
- maximum extra production seconds:
  `86400`

---

#### Tarpaulin Production Baseline

Current ETC/production baseline code:

`tarpaulin_production_window`

Configuration:

- baseline type:
  `production_window`
- service:
  `tarpaulin_printing`
- queue lane:
  `tarpaulin`
- calculation mode:
  `production_window`
- calculation basis:
  `production_window`
- minimum duration:
  `86400`
- maximum duration:
  `86400`

For print-ready work:

minimum and maximum are both one calendar day.

For Layout / Design:

the approved pricing snapshot adds the configured Layout / Design extra maximum
of 86400 seconds.

Result after customer approval:

- earliest:
  +86400 seconds
- latest:
  +172800 seconds

Before approval:

the estimate is unavailable.

---

#### Tarpaulin Inventory Items

Current physical inventory item codes:

`tarpaulin_vinyl_10oz`

- display:
  10 oz Economy Vinyl
- base unit:
  `square_foot`

`tarpaulin_vinyl_13oz`

- display:
  13 oz Standard Scrim Vinyl
- base unit:
  `square_foot`

`tarpaulin_vinyl_15oz`

- display:
  15 oz Heavy-Duty Vinyl
- base unit:
  `square_foot`

`tarpaulin_eyelets`

- display:
  Tarpaulin Eyelets / Grommets
- base unit:
  `piece`

`tarpaulin_hem_tape`

- display:
  Banner Hem Tape
- base unit:
  `linear_foot`

`tarpaulin_ink_allowance`

- display:
  Large-Format Eco-Solvent Ink Allowance
- base unit:
  `milliliter`

Current Tarpaulin inventory rows use:

- `reporting_unit = NULL`
- `units_per_reporting_unit = 1`

until a later approved physical-stock conversion contract exists.

---

#### Tarpaulin Inventory Usage Rules

Vinyl material rules use:

`per_square_foot`

with policy:

`printed_area`

Eyelet rules use:

`per_eyelet`

with policy:

`installed_eyelets`

Hem-tape rule uses:

`per_linear_foot`

with policy:

`hemmed_perimeter`

Ink allowance uses:

`per_square_foot`

with policy:

`estimated_provisional_ink_allowance`

Current ink quantity per printed square foot:

`1`

milliliter.

---

#### `order_files` Tarpaulin Layout-Revision Extension

The existing:

`public.order_files`

table is extended rather than creating a new revision table.

Implemented columns:

1. `tarpaulin_layout_revision_version`
2. `tarpaulin_layout_revision_file_name`
3. `tarpaulin_layout_revision_bucket`
4. `tarpaulin_layout_revision_object_path`
5. `tarpaulin_layout_revision_mime_type`
6. `tarpaulin_layout_revision_size_bytes`
7. `tarpaulin_layout_revision_sha256_hex`
8. `tarpaulin_layout_revision_uploaded_at`
9. `tarpaulin_layout_revision_uploaded_by`
10. `tarpaulin_layout_revision_approved_at`
11. `tarpaulin_layout_revision_approved_by`

`tarpaulin_layout_revision_version`:

- integer
- NOT NULL
- default `0`

Version `0` means no staff revision exists.

Version greater than zero requires complete revision metadata.

Revision bucket:

`order-files`

Revision object namespace:

`tarpaulin-revisions/%`

Allowed revision MIME types:

- `application/pdf`
- `image/png`
- `image/jpeg`

Revision size:

between 1 byte and 100 MiB.

Revision SHA:

lowercase 64-character hexadecimal SHA-256.

Upload actor:

`tarpaulin_layout_revision_uploaded_by`
→ `public.profiles(id)`
→ `ON DELETE RESTRICT`

Approval actor:

`tarpaulin_layout_revision_approved_by`
→ `public.profiles(id)`
→ `ON DELETE RESTRICT`

Approval metadata must exist as an approved-at / approved-by pair.

Approval timestamp cannot precede the revision upload timestamp.

Implemented metadata constraint:

`tarpaulin_revision_metadata_check`

---

#### Tarpaulin Revision Object Index

Implemented partial unique index:

`tarpaulin_revision_object_uidx`

Columns:

`(tarpaulin_layout_revision_bucket, tarpaulin_layout_revision_object_path)`

Predicate:

revision object path is non-null.

This prevents one protected revision object identity from being reused by
multiple `order_files` rows.

---

#### Canonical Artifact Physical Rule

Tarpaulin does not create AFA rows.

Direct PDF:

`canonical_sha256_hex = trusted validated PDF SHA`

Direct PNG/JPG/JPEG:

`canonical_sha256_hex = trusted validated image SHA`

DOCX:

the validated LibreOffice-generated PDF is the canonical production artifact
and its SHA is stored through the existing canonical artifact architecture.

Proceed locks canonical identity even though:

`requires_afa = false`.

---

#### Layout / Design Revision Physical Rule

Original customer artwork remains immutable provenance.

Authorized staff revisions are stored through the existing private
`order-files` Storage bucket under the protected Tarpaulin revision namespace.

A new pending staff revision increments:

`tarpaulin_layout_revision_version`

Customer approval requires exact:

- order
- expected version
- expected SHA

Once approved:

- approval timestamp is written
- approving customer profile is written
- the exact approved revision becomes production-ready
- the Tarpaulin estimate is refreshed

Approved revision identity must not silently change.

---

#### Protected Function and Policy Extension

The Tarpaulin completion migration creates and extends the protected function
family required for:

- canonical Tarpaulin source resolution
- customer Tarpaulin configuration
- authoritative cost calculation
- Proceed locking
- production-readiness evaluation
- production estimate refresh
- inventory preflight/deduction
- protected staff revision upload
- exact customer revision approval
- customer/staff artwork resolution
- secure revision viewer resolution
- registered PayMongo payment integration
- registered order detail/history
- Tarpaulin staff queue/lifecycle integration
- Ready/release lifecycle integration

Hosted postdeployment verification expected:

`27`

Tarpaulin/shared target functions.

Observed missing functions:

`0`

Observed wrong target function owners:

`0`

Tarpaulin completion migration-specific policy count:

`13`

---

#### Temporary Migration Privilege Cleanup

The migration temporarily requires bounded owner-role schema/membership
authority while creating protected database objects.

After successful migration completion:

- `swiftpress_registered_order_owner`
  does not retain schema `public` CREATE
- `swiftpress_file_validation_owner`
  does not retain schema `public` CREATE
- `postgres` does not retain SET-capable membership in
  `swiftpress_registered_order_owner`
- `postgres` does not retain SET-capable membership in
  `swiftpress_file_validation_owner`

Hosted postdeployment verification confirmed the temporary authority was
removed.

---

#### Internal Provisional Metadata

Current Tarpaulin configuration/catalog rows retain internal:

`is_provisional = true`

metadata where defined by the deployed migration.

This is an internal configuration state.

It does not authorize customer-facing display of development, provisional, or
defense terminology.

The customer UI must continue to present the configured service normally.

---

#### Current Physical Closure

Registered-Customer Tarpaulin completion preserves:

- exactly 40 application tables
- private Storage
- existing registered-payment authority
- existing release and inventory ledgers
- append-only audit behavior
- existing protected role model
- no Tarpaulin AFA rows
- no parallel Tarpaulin revision table

Applied Tarpaulin migration remains immutable.

Any future structural correction requires a new timestamped migration.

## Version 3.2 PDF Page 1

~~~text
SwiftPress Final Physical Database Schema Design v3.2



                                                  SWIFTPRESS

     FINAL PHYSICAL DATABASE SCHEMA DESIGN
                                            Clean Consolidated Revision


        Version                       3.2

        Document Status               Final Database Design Contract

        Platform                      Supabase PostgreSQL

        Architecture                  Single-Shop, Multi-Branch

        Application Tables            40

        Revision Date                 August 4, 2026

        Supersedes                    Version 3.1 and all earlier physical-schema text

        Canonical Git Source          docs/architecture/physical-database-schema.md

        Archival PDF                  SwiftPress_Final_Physical_Database_Schema_Design_v3.2.pdf


        This is the clean consolidated physical database contract. Version 3.2 integrates the approved
        inventory_usage_rules active-uniqueness correction, clarifies the selector-validation enforcement
        phase, and records the verified implementation state through Migration 24.


                                                                                SwiftPress | Clean Consolidated Revision | Page 1
~~~

## Version 3.2 PDF Page 2

~~~text
SwiftPress Final Physical Database Schema Design v3.2



Contents
 Section                                                Title

 1                                                      Document Purpose And Authority

 2                                                      Postgresql Type Standards

 3                                                      Enum Type Contract

 4                                                      Identity And Organization Tables

 5                                                      Services And Standard Pricing Tables

 6                                                      Tarpaulin Configuration Tables

 7                                                      Sessions, Submissions, Files, And Cost Tables

 8                                                      Orders And Operational Tables

 9                                                      Notification Tables

 10                                                     Inventory Tables

 11                                                     Immutable And Append-Only Records

 12                                                     Required Public-Safe And Reporting Views

 13                                                     Required Database Functions

 14                                                     Required Triggers

 15                                                     Row Level Security Requirements

 16                                                     Foreign-Key Delete Policy

 17                                                     Dependency-Safe Table Creation Order

 18                                                     Migration Plan And Current Implementation State

 19                                                     Final Database Contract




                                                                       SwiftPress | Clean Consolidated Revision | Page 2
~~~

## Version 3.2 PDF Page 3

~~~text
SwiftPress Final Physical Database Schema Design v3.2


1. DOCUMENT PURPOSE AND AUTHORITY
This document translates the SwiftPress Final Consolidated System Specification Version 3.1 into the complete PostgreSQL
physical database design. It defines the approved 40-table architecture, columns, types, nullability, defaults, keys, constraints,
indexes, protected functions, triggers, RLS requirements, views, append-only rules, and dependency-safe implementation
sequence.
Supabase-managed auth.users is not counted among the 40 application tables. An object is implemented only when it appears
in a locally tested and committed migration.

1.1 Consolidation Status
Version 3.2 fully replaces Version 3.1 and all earlier physical-schema text. Superseded definitions are omitted rather than
appended. Version 3.2 integrates these approved corrections and clarifications:
  - The inventory_usage_rules active-selector unique index now uses immutable typed-enum expressions and explicit enum-null
    flags instead of enum-to-text casts.
  - Selector-family compatibility and irrelevant-selector null enforcement remain mandatory final requirements and are assigned
    to the later protected validation-function and trigger phase because the approved design has no complete row-local truth table.
  - The verified structural implementation state is recorded through Migration 24 and application table 38.

1.2 Authority Order
1. Committed migrations govern already implemented objects.
2. This Version 3.2 physical design governs structures not yet implemented and the intended final database contract.
3. The Final Consolidated System Specification Version 3.1 governs functional behavior.
4. The current Git-tracked Development Progress Report governs verified implementation status.
5. AGENTS.md governs supervised execution workflow and conflict handling; it does not override the approved schema contract.

1.3 Canonical Project Format
The canonical editable project source is docs/architecture/physical-database-schema.md and is tracked in Git.
SwiftPress_Final_Physical_Database_Schema_Design_v3.2.pdf is generated from the same Version 3.2 source and is retained as a
local archival/reference export outside Git. If the two artifacts differ, the Git-tracked Markdown controls and the PDF must be
regenerated from it.

1.4 Implemented Migration Authority
 No.  Migration                                                   Implemented scope
 1    20260724124422_extensions.sql                               pgcrypto extension
 2    20260727103139_create_enum_types.sql                        27 base enum types
 3    20260727184706_add_tarpaulin_enum_support.sql               Tarpaulin and related enum support
 4    20260728190402_create_foundational_identity_tables.sql      branches, profiles, shop_settings
 5    20260728214641_create_services_and_standard_pricing.sql     services and Standard configuration/rates
 6    20260729120001_create_tarpaulin_configuration.sql           Tarpaulin configuration and etc_baselines
 7    20260729165453_create_sessions_and_submissions.sql          guest_sessions and order_submissions
 8    20260729210435_create_orders.sql                            orders
 9    20260730092146_create_order_files.sql                       order_files
 10   20260730151919_create_submission_finishing_items.sql        submission_finishing_items
 11   20260730174215_create_submission_tarpaulin_details.sql      submission_tarpaulin_details
 12   20260731131408_create_submission_tarpaulin_addons.sql       submission_tarpaulin_addons

                                                                                SwiftPress | Clean Consolidated Revision | Page 3
~~~

## Version 3.2 PDF Page 4

~~~text
SwiftPress Final Physical Database Schema Design v3.2


 No.  Migration                                                   Implemented scope
 13   20260731170934_create_file_analyses.sql                     file_analyses
 14   20260731194609_create_file_page_analyses.sql                file_page_analyses
 15   20260731221510_create_submission_cost_items.sql             submission_cost_items
 16   20260731231801_create_payments.sql                          payments
 17   20260801192556_create_queue_entries.sql                     queue_entries
 18   20260802132445_create_order_estimates.sql                   order_estimates
 19   20260802150543_create_order_status_history.sql              order_status_history
 20   20260803064151_create_claim_tokens.sql                      claim_tokens
 21   20260803155000_create_release_records.sql                   release_records
 22   20260803183000_create_notifications.sql                     notifications
 23   20260803193800_create_push_subscriptions.sql                push_subscriptions
 24   20260803215500_create_branch_inventory.sql                  branch_inventory

All 24 completed migrations are immutable. Corrections require new timestamped migrations.

1.5 Table Numbering
Logical table numbers in the detailed design may differ from dependency-safe implementation positions. Section 17 provides
the authoritative dependency-safe order used by migration tasks and progress reporting.


2. POSTGRESQL TYPE STANDARDS
Data Category                              PostgreSQL Type
Business primary keys                      uuid
High-volume audit keys                     bigint generated always as identity
Money                                      numeric(12,2)
Percentages                                numeric(5,2)
Inventory quantities                       numeric(14,4)
Tarpaulin dimensions                       numeric(8,2)
Tarpaulin area or perimeter                numeric(12,2)
Durations                                  integer, stored in seconds
File size                                  bigint, stored in bytes
Timestamps                                 timestamptz
Calculation snapshots                      jsonb
Flags                                      boolean


                                                                                SwiftPress | Clean Consolidated Revision | Page 4
~~~

## Version 3.2 PDF Page 5

~~~text
SwiftPress Final Physical Database Schema Design v3.2


2.1 General Rules - UUID defaults use gen_random_uuid(). - Monetary values must never use
real, float, or double precision. - All application timestamps use timestamptz. - Mutable tables
use created_at and updated_at. - Append-only tables do not require updated_at. - Public
customer-file URLs must not be stored. - Permanent signed Storage URLs must not be stored. -
Configuration records are normally deactivated rather than deleted. - Historical transaction
snapshots preserve the rates and configuration originally used. - The frontend must not
authoritatively control:   - Payment success   - Final totals   - Queue positions   - Order statuses   -
Estimates   - Claim-token validity   - Inventory deductions - Historical orders, payments, audit
rows, release rows, and inventory transactions are not deleted through ordinary application
operations.

3. ENUM TYPE CONTRACT
3.1 Enum Types Already Implemented The following enum types already exist in: -
20260727103139_create_enum_types.sql
They must not be renamed or recreated.
  public.user_role
     - customer
     - super_admin
     - branch_admin
  public.paper_size
    - short
    - long
    - a4
  public.order_type
    - registered
    - walk_in
  public.order_status
    -   pending
    -   confirmed
    -   processing
    -   ready_for_claiming
    -   completed
  public.guest_session_status
    - open
    - anchored
    - terminated
  public.guest_session_termination_reason
    - submission_timeout
    - order_completed
    - fallback_timeout
  public.submission_status
    -   draft
    -   processing
    -   ready_for_review
    -   payment_pending
    -   converted
    -   expired
  public.photo_option_category
     - package
     - loose_print
     - studio_display_only
  public.photo_material
     - glossy
     - matte
  public.finishing_charging_basis
     - per_copy
     - manual_quantity
     - per_selected_piece




                                                             SwiftPress | Clean Consolidated Revision | Page 5
~~~

## Version 3.2 PDF Page 6

~~~text
SwiftPress Final Physical Database Schema Design v3.2


    public.etc_baseline_type
    Existing values:
       - service_per_page
       - service_setup
       - finishing
       - production_window
    public.book_binding_block_policy
       - started_block
       - completed_block
    public.storage_scope
       - registered
       - walk_in_temporary
    public.file_validation_status
       - pending
       - valid

-    invalid
    public.analysis_status
    Existing values:
       - queued
       - processing
       - completed
       - failed
    public.cost_item_type
    Existing values:
       - document_page
       - book_binding_base
       - book_binding_additional_pages
       - book_binding_cover_surcharge
       - photo_package
       - photo_loose_print
       - staple
       - folder
       - lamination
       - tarpaulin_print
       - tarpaulin_eyelets
       - tarpaulin_hemming
       - tarpaulin_layout_design
    public.payment_method
       - cash
       - gcash_counter
       - gcash_online
    public.payment_status
       -   pending
       -   successful
       -   failed
       -   expired
    public.estimate_status
       - available
       - unavailable
    public.claim_token_status
       - active
       - invalidated
    public.claim_token_invalidation_reason
       - regenerated
       - order_completed
    public.release_action_type
       - order_released
       - token_regenerated
    public.verification_method
       - qr_scan
       - pin_entry
    public.notification_type
       - confirmed
       - ready_for_claiming
       - completed
    public.inventory_unit
       -   sheet
       -   ream
       -   piece
       -   set
       -   page_yield_unit



                                                        SwiftPress | Clean Consolidated Revision | Page 6
~~~

## Version 3.2 PDF Page 7

~~~text
SwiftPress Final Physical Database Schema Design v3.2


       -    unit
       -    square_foot
       -    linear_foot

-    milliliter
-    roll
    public.inventory_consumption_basis
       -   per_printed_page
       -   per_printed_piece
       -   per_copy
       -   per_order
       -   per_selected_item
       -   per_package
       -   per_square_foot
       -   per_linear_foot
       -   per_eyelet
    public.inventory_transaction_type
       - automatic_deduction
       - manual_restock
       - manual_adjustment


3.2 Additional Enum Types Already Implemented The following were added through: -
20260727184706_add_tarpaulin_enum_support.sql
    public.queue_lane
       - standard
       - tarpaulin
    public.estimate_mode
       - queue_based
       - production_window
    public.coverage_trigger
       - minimum_text
       - graphic_presence
       - percentage_range
    The approved B&W Blank extension adds through
    20260824130000_add_blank_content_coverage_trigger.sql:
       public.coverage_trigger
          - blank_content
    public.tarpaulin_addon_charging_basis
          -   included_in_base
          -   per_submission
          -   per_piece
          -   per_eyelet
          -   per_linear_foot
    public.day_basis
          - calendar_days
          - business_days
    public.status_change_actor
          -   system
          -   customer
          -   admin
          -   payment_gateway



4. IDENTITY AND ORGANIZATION TABLES
Table 1 - profiles
Extends Supabase Authentication with SwiftPress-specific identity and authorization data.
     Column               Type       Null    Default          Key or Rule
     id                   uuid       No      -                PK; FK to auth.users.id

full_name text No - Must not be blank
role user_role No 'customer'
branch_id uuid Yes NULL FK to branches.id
is_active boolean No true
created_at timestamptz No now()
updated_at timestamptz No now()




                                                                               SwiftPress | Clean Consolidated Revision | Page 7
~~~

## Version 3.2 PDF Page 8

~~~text
SwiftPress Final Physical Database Schema Design v3.2


       Foreign Keys - profiles.id - -> auth.users.id - ON DELETE RESTRICT - - profiles.branch_id - ->
                                     branches.id - ON DELETE RESTRICT
    Check Constraints - trim(full_name) <> '' - - role = 'branch_admin' - -> branch_id IS NOT NULL - - role
                              IN ('customer', 'super_admin') - -> branch_id IS NULL
  Required Indexes
    -   CREATE INDEX profiles_role_idx
    -   ON public.profiles(role);
    -
    -   CREATE INDEX profiles_branch_idx
    -   ON public.profiles(branch_id);
    -
    -   CREATE UNIQUE INDEX one_active_super_admin_idx
    -   ON public.profiles(role)
    -   WHERE role = 'super_admin'
    -    AND is_active = true;
    -
    -   CREATE UNIQUE INDEX at_most_one_active_branch_admin_idx
    -   ON public.profiles(branch_id)
    -   WHERE role = 'branch_admin'
    -    AND is_active = true;

The partial unique index enforces at most one active Branch Admin. The requirement for exactly one active Branch Admin per
active branch must also be enforced by protected branch-activation and staff-replacement functions.
  Lifecycle Rules
        -   Customer and Super Admin profiles cannot have branch_id.
        -   Branch Admin profiles require branch_id.
        -   A staff account is deactivated rather than deleted.
        -   Email addresses and passwords remain in Supabase Authentication.
        -   Role and branch assignment changes occur only through protected administrative
             functions.


Table 2 - branches
Stores physical shop branches and branch-level Queue Pause state.
   Column                    Type             Null      Default             Key or Rule
   id                        uuid             No        gen_random_uuid()   PK

name text No - Must not be blank
address text No - Must not be blank
   is_active                 boolean          No        false               Activated only after
                                                                            admin assignment

queue_paused boolean No false
queue_paused_at timestamptz Yes NULL
queue_paused_by uuid Yes NULL FK to profiles.id
queue_resumed_at timestamptz Yes NULL
queue_resumed_by uuid Yes NULL FK to profiles.id
created_at timestamptz No now()
updated_at timestamptz No now()
    Foreign Keys The actor foreign keys are added after profiles is created. - queue_paused_by - -> profiles.id -
              ON DELETE RESTRICT - - queue_resumed_by - -> profiles.id - ON DELETE RESTRICT
  Check Constraints
     -   trim(name) <> ''
     -   trim(address) <> ''
     -
     -   queue_paused = true
     -   -> queue_paused_at IS NOT NULL
     -    AND queue_paused_by IS NOT NULL
  Required Indexes
     -   CREATE UNIQUE INDEX branches_name_lower_uidx
     -   ON public.branches(lower(name));
     -
     -   CREATE INDEX branches_active_idx
     -   ON public.branches(is_active);




                                                                              SwiftPress | Clean Consolidated Revision | Page 8
~~~

## Version 3.2 PDF Page 9

~~~text
SwiftPress Final Physical Database Schema Design v3.2


  Lifecycle Rules
     -   A new branch starts inactive.
     -   activate_branch() must verify that exactly one active Branch Admin is assigned.
     -   An inactive branch cannot accept new submissions.
     -   An inactive branch cannot receive a new active customer order.
     -   Deactivating a branch does not delete historical data.
     -   Queue Pause is changed only through a protected function.
     -   A pause or resume actor must be:
                - The Super Admin, or
                - The branch's active Branch Admin.


Table 3 - shop_settings
Global singleton for branding and shop-wide display settings.
   Column                      Type              Null    Default             Key or Rule
   id                          smallint          No      1                   PK; must equal 1

shop_name text No 'SwiftPress'
tagline text Yes NULL
logo_bucket text Yes NULL Storage bucket reference
logo_object_path text Yes NULL Never a signed URL
show_pricing boolean No true
currency_code text No 'PHP' Must equal PHP
created_at timestamptz No now()
updated_at timestamptz No now()
  Check Constraints
        -   id = 1
        -   trim(shop_name) <> ''
        -   currency_code = 'PHP'
        -
        -   logo_bucket IS NULL
        -   <-> logo_object_path IS NULL

Only one row may exist.


5. SERVICES AND STANDARD PRICING TABLES
Table 4 - services
Stores the five orderable services and their operational contracts.
   Column                                     Type                    Null   Default
   code                                       text                    No     -

display_name text No -
is_active boolean No true
allows_registered_orders boolean No true
allows_walk_in_orders boolean No true
requires_afa boolean No false
maximum_files smallint No 10
maximum_file_size_bytes bigint No 104857600
allowed_extensions text[] No '{}'
allowed_mime_types text[] No '{}'
queue_lane queue_lane No 'standard'
estimate_mode estimate_mode No 'queue_based'
is_provisional boolean No false
provisional_note text Yes NULL



                                                                                SwiftPress | Clean Consolidated Revision | Page 9
~~~

## Version 3.2 PDF Page 10

~~~text
SwiftPress Final Physical Database Schema Design v3.2


sort_order smallint No 0
created_at timestamptz No now()
updated_at timestamptz No now()
-    Primary Key
-    code
    Check Constraints
       -   code ~ '^[a-z0-9_]+$'
       -   trim(display_name) <> ''
       -   maximum_files > 0
       -   maximum_file_size_bytes > 0
       -   cardinality(allowed_extensions) > 0
       -   cardinality(allowed_mime_types) > 0


The service code must be one of
-    bw_print
-    colored_print
-    book_binding
-    photo_print
-    tarpaulin_printing
     The following codes are prohibited:
        - scanned_document
        - photo_studio
     Tarpaulin Contract
     For tarpaulin_printing:
        - allows_registered_orders = true
        - allows_walk_in_orders = false
        - requires_afa = false
        - maximum_files = 1
        - queue_lane = 'tarpaulin'
        - estimate_mode = 'production_window'
     Required Indexes
         -    CREATE UNIQUE INDEX services_display_name_lower_uidx
         -    ON public.services(lower(display_name));
         -
         -    CREATE INDEX services_active_orderable_idx
         -    ON public.services(
         -       is_active,
         -       allows_registered_orders,
         -       allows_walk_in_orders
         -    );

Seed Configuration Code Registered Walk-in AFA Max Files Lane Estimate
    bw_print                Yes              Yes   Yes         10            Standard    Queue-based
                                                               provisional
    colored_print          Yes         Yes              Yes   10                Standard     Queue-based
                                                              provisional
    book_binding           Yes         Yes              Yes   10                Standard     Queue-based
                                                              provisional
    photo_print            Yes         Yes              No    10                Standard     Queue-based
                                                              provisional

tarpaulin_printing Yes No No 1 Tarpaulin Production window

Table 5 - coverage_tiers
Stores B&W and Colored Print page classifications.
       Column                         Type                        Null       Default
       id                             uuid                        No         gen_random_uuid()

service_code text No -
tier_code text No -
display_name text No -
trigger_type coverage_trigger No -
minimum_coverage_pct numeric(5,2) Yes NULL



                                                                                SwiftPress | Clean Consolidated Revision | Page 10
~~~

## Version 3.2 PDF Page 11

~~~text
SwiftPress Final Physical Database Schema Design v3.2


maximum_coverage_pct numeric(5,2) Yes NULL
sort_order smallint No 0
is_active boolean No true
is_provisional boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
     Foreign Key
            - service_code
            - -> services.code

-    ON DELETE RESTRICT
          Constraints - UNIQUE(service_code, tier_code) - - service_code IN ('bw_print', 'colored_print') - -
           minimum_coverage_pct BETWEEN 0 AND 100 - maximum_coverage_pct BETWEEN 0 AND 100 - -
                 trigger_type = 'percentage_range' - -> minimum_coverage_pct IS NOT NULL - AND
         maximum_coverage_pct IS NOT NULL - AND minimum_coverage_pct <= maximum_coverage_pct - -
     trigger_type <> 'percentage_range' - -> minimum_coverage_pct IS NULL - AND maximum_coverage_pct IS
                                                       NULL
    A validation trigger must prevent overlapping active percentage ranges for the same service.
    Classification priority is:
       1. Blank-content rule
       2. Graphic-presence rule
       3. Percentage-range rule
       4. Minimum-text fallback
    B&W defines bw_blank with display name Blank, trigger_type blank_content,
    NULL percentage endpoints, sort_order 5, active/non-provisional state, and
    an authoritative PHP 0.00 document rate. Minimum remains an independent
    nonblank percentage tier covering 0.00–25.00%.
    Required Indexes
          -   CREATE UNIQUE INDEX coverage_tiers_service_code_uidx
          -   ON public.coverage_tiers(service_code, tier_code);
          -
          -   CREATE INDEX coverage_tiers_service_active_idx
          -   ON public.coverage_tiers(service_code, is_active, sort_order);


Table 6 - photo_print_options
Stores orderable Photo Print options and display-only Photo Studio entries.
     Column                          Type                             Null        Default
     id                              uuid                             No          gen_random_uuid()

code text No -
category photo_option_category No -
display_name text No -
description text Yes NULL
included_quantity integer Yes NULL
default_material photo_material Yes NULL
configuration jsonb No '{}'::jsonb
is_orderable boolean No true
is_active boolean No true
is_provisional boolean No false
sort_order smallint No 0
created_at timestamptz No now()
updated_at timestamptz No now()
       Constraints - UNIQUE(code) - trim(display_name) <> '' - - category IN ('package', 'loose_print') - ->
     is_orderable = true - - category = 'studio_display_only' - -> is_orderable = false - - category = 'package'
         - -> included_quantity > 0 - AND default_material IS NOT NULL - - category = 'loose_print' - ->
                                              included_quantity IS NULL
The provisional package material is glossy.
    Package JSON Contract
    Package configuration uses:



                                                                               SwiftPress | Clean Consolidated Revision | Page 11
~~~

## Version 3.2 PDF Page 12

~~~text
SwiftPress Final Physical Database Schema Design v3.2


       - {
       - "components": [
       -   {
       -      "size_code": "2x2",
       -      "quantity": 2
       -   },
       -   {
       -      "size_code": "1x1",
       -      "quantity": 6
       -   }
       - ]
       - }

A validation function must verify the expected JSON shape.
    Required Indexes
       -   CREATE UNIQUE INDEX photo_print_options_code_uidx
       -   ON public.photo_print_options(code);
       -
       -   CREATE INDEX photo_print_options_category_active_idx
       -   ON public.photo_print_options(category, is_active, sort_order);


Table 7 - finishing_options
Defines standard finishing selections.
     Column                 Type                                Null    Default
     code                   text                                No      -

display_name text No -
charging_basis finishing_charging_basis No -
is_active boolean No true
sort_order smallint No 0
created_at timestamptz No now()
updated_at timestamptz No now()
-    Primary Key
-    code
    Constraints
    Code must be one of:
       - staple
       - folder
       - lamination

Charging bases: Code Basis
staple per_copy
folder manual_quantity
lamination per_selected_piece "No finishing" is represented by no row in submission_finishing_items.

Table 8 - document_print_rates
Stores B&W and Colored Print page prices.
     Column                        Type                 Null   Default
     id                            uuid                 No     gen_random_uuid()

service_code text No -
paper_size paper_size Yes NULL
coverage_tier_id uuid No -
amount numeric(12,2) No -
is_active boolean No true
is_provisional boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()



                                                                              SwiftPress | Clean Consolidated Revision | Page 12
~~~

## Version 3.2 PDF Page 13

~~~text
SwiftPress Final Physical Database Schema Design v3.2


       Foreign Keys - service_code - -> services.code - ON DELETE RESTRICT - - coverage_tier_id - ->
                                   coverage_tiers.id - ON DELETE RESTRICT
        Constraints - amount >= 0 - - service_code = 'bw_print' - -> paper_size IS NULL - - service_code =
             'colored_print' - -> paper_size IS NOT NULL - - service_code IN ('bw_print', 'colored_print')
A trigger must verify that the coverage tier belongs to the same service. A
zero document rate is valid only when the referenced tier uses blank_content,
regardless of active/inactive state. Coverage-tier validation must enforce the
reverse invariant so a tier referenced by a zero rate cannot change trigger or
service in a way that leaves an invalid relationship. Negative rates remain
prohibited. This extension creates no application table.
    Required Indexes
       -   CREATE UNIQUE INDEX bw_document_rate_active_uidx
       -   ON public.document_print_rates(service_code, coverage_tier_id)
       -   WHERE is_active = true
       -     AND paper_size IS NULL;
       -
       -   CREATE UNIQUE INDEX sized_document_rate_active_uidx
       -   ON public.document_print_rates(
       -      service_code,
       -      paper_size,
       -      coverage_tier_id
       -   )
       -   WHERE is_active = true

-    AND paper_size IS NOT NULL;
-
-    CREATE INDEX document_print_rates_lookup_idx
-    ON public.document_print_rates(
-    service_code,
-    paper_size,
-    coverage_tier_id,
-    is_active
-    );

Table 9 - book_binding_rates
Stores Book Binding pricing rules by paper size.
     Column                          Type                           Null Default
     id                              uuid                           No   gen_random_uuid()

paper_size paper_size No -
base_page_limit integer No 200
base_amount numeric(12,2) No -
additional_block_pages integer No 50
additional_block_amount numeric(12,2) No 50.00
partial_block_policy book_binding_block_policy No 'started_block'
title_line_threshold smallint No 2
name_count_threshold smallint No 5
cover_surcharge_amount numeric(12,2) No 20.00
is_active boolean No true
is_provisional boolean No true
created_at timestamptz No now()
updated_at timestamptz No now()
    Constraints
          -   base_page_limit > 0
          -   base_amount > 0
          -   additional_block_pages > 0
          -   additional_block_amount >= 0
          -   title_line_threshold > 0
          -   name_count_threshold > 0
          -   cover_surcharge_amount >= 0
    Required Index
          - CREATE UNIQUE INDEX one_active_binding_rate_per_size_idx
          - ON public.book_binding_rates(paper_size)
          - WHERE is_active = true;



                                                                                SwiftPress | Clean Consolidated Revision | Page 13
~~~

## Version 3.2 PDF Page 14

~~~text
SwiftPress Final Physical Database Schema Design v3.2


Table 10 - photo_print_rates
Stores Photo Print and display-only Photo Studio prices.
     Column                        Type               Null         Default
     id                            uuid               No           gen_random_uuid()

photo_option_id uuid No -
material photo_material Yes NULL
amount numeric(12,2) No -
is_active boolean No true
is_provisional boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
    Foreign Key
          - photo_option_id
          - -> photo_print_options.id
          - ON DELETE RESTRICT
    Rules
            -   amount >= 0
            -
            -   Package:
            -   material IS NULL
            -
            -   Studio display-only:
            -   material IS NULL
            -
            -   Loose Print:
            -   material IS NOT NULL

A trigger verifies that the material rule matches the option category.
    Required Indexes
          -   CREATE UNIQUE INDEX photo_rate_no_material_active_uidx
          -   ON public.photo_print_rates(photo_option_id)
          -   WHERE material IS NULL
          -    AND is_active = true;
          -
          -   CREATE UNIQUE INDEX photo_rate_material_active_uidx
          -   ON public.photo_print_rates(photo_option_id, material)
          -   WHERE material IS NOT NULL
          -    AND is_active = true;


Table 11 - finishing_rates
Stores active standard-finishing prices.
     Column                    Type               Null     Default
     id                        uuid               No       gen_random_uuid()

finishing_code text No -
amount numeric(12,2) No -
is_active boolean No true
is_provisional boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
    Foreign Key
          - finishing_code
          - -> finishing_options.code
          - ON DELETE RESTRICT

-    Constraints
-    amount >= 0
    Required Index
          - CREATE UNIQUE INDEX one_active_finishing_rate_idx
          - ON public.finishing_rates(finishing_code)
          - WHERE is_active = true;



                                                                                SwiftPress | Clean Consolidated Revision | Page 14
~~~

## Version 3.2 PDF Page 15

~~~text
SwiftPress Final Physical Database Schema Design v3.2



6. TARPAULIN CONFIGURATION TABLES
Table 12 - tarpaulin_settings
Singleton containing global Tarpaulin operational limits.
   Column                                   Type                   Null Default
   id                                       smallint               No   1

measurement_unit text No 'ft'
minimum_short_side_ft numeric(8,2) No 1.00
minimum_long_side_ft numeric(8,2) No 1.00
maximum_short_side_ft numeric(8,2) No 6.00
maximum_long_side_ft numeric(8,2) No 25.00
minimum_billable_area_sq_ft numeric(10,2) No 1.00
dimension_increment_ft numeric(6,2) No 1.00
maximum_quantity integer No 10
recommended_resolution_dpi integer No 150
production_day_basis day_basis No 'calendar_days'
is_provisional boolean No true
created_at timestamptz No now()
updated_at timestamptz No now()
  Constraints
        -   id = 1
        -   measurement_unit = 'ft'
        -
        -   minimum_short_side_ft > 0
        -   minimum_long_side_ft > 0
        -   maximum_short_side_ft >= minimum_short_side_ft
        -   maximum_long_side_ft >= minimum_long_side_ft
        -   maximum_short_side_ft <= maximum_long_side_ft
        -
        -   minimum_billable_area_sq_ft > 0
        -   dimension_increment_ft > 0
        -   maximum_quantity > 0
        -   recommended_resolution_dpi > 0

The file-size limit is stored in services.maximum_file_size_bytes, not duplicated here.

Table 13 - tarpaulin_sizes
Stores normalized Tarpaulin size combinations.
   Column                    Type                  Null           Default
   id                        uuid                  No             gen_random_uuid()

code text No -
short_side_ft numeric(8,2) No -
long_side_ft numeric(8,2) No -
area_sq_ft numeric(12,2) Generated short_side_ft * long_side_ft
display_label text No -
is_active boolean No true
is_provisional boolean No false
sort_order smallint No 0
created_at timestamptz No now()
updated_at timestamptz No now()




                                                                                  SwiftPress | Clean Consolidated Revision | Page 15
~~~

## Version 3.2 PDF Page 16

~~~text
SwiftPress Final Physical Database Schema Design v3.2


    Constraints
          -   UNIQUE(code)
          -   UNIQUE(short_side_ft, long_side_ft)
          -
          -   short_side_ft > 0
          -   long_side_ft > 0
          -   short_side_ft <= long_side_ft

A trigger verifies the normalized sides against tarpaulin_settings.

Table 14 - tarpaulin_materials
Stores available Tarpaulin material types.
     Column                            Type                     Null     Default
     id                                uuid                     No       gen_random_uuid()

code text No -
display_name text No -
weight_oz numeric(6,2) No -
description text Yes NULL
inventory_item_id uuid Yes NULL
is_default boolean No false
is_active boolean No true
is_provisional boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
    Foreign Key
          - inventory_item_id
          - -> inventory_items.id
          - ON DELETE RESTRICT
    Constraints
          - UNIQUE(code)
          - weight_oz > 0
    Required Index
          - CREATE UNIQUE INDEX one_active_default_tarpaulin_material_idx
          - ON public.tarpaulin_materials(is_default)
          - WHERE is_default = true
          - AND is_active = true;


Table 15 - tarpaulin_rates
Stores explicit fixed prices per Tarpaulin size and material.
     Column                                  Type                      Null       Default
     id                                      uuid                      No         gen_random_uuid()

tarpaulin_size_id uuid No -
tarpaulin_material_id uuid No -
amount numeric(12,2) No -
is_active boolean No true
is_provisional boolean No false
provisional_note text Yes NULL
created_at timestamptz No now()
updated_at timestamptz No now()
                 Foreign Keys - tarpaulin_size_id - -> tarpaulin_sizes.id - ON DELETE RESTRICT - -
                        tarpaulin_material_id - -> tarpaulin_materials.id - ON DELETE RESTRICT
-    Constraints
-    amount > 0
A trigger verifies that both size and material are active when a rate is activated.


                                                                                      SwiftPress | Clean Consolidated Revision | Page 16
~~~

## Version 3.2 PDF Page 17

~~~text
SwiftPress Final Physical Database Schema Design v3.2


    Required Index
       -   CREATE UNIQUE INDEX active_tarpaulin_size_material_rate_idx
       -   ON public.tarpaulin_rates(
       -     tarpaulin_size_id,
       -     tarpaulin_material_id
       -   )
       -   WHERE is_active = true;

Checkout must use a stored rate. It must never interpolate a missing price.

Table 16 - tarpaulin_addon_options
Defines Tarpaulin-specific options.
     Column                 Type                             Null   Default
     code                   text                             No     -

display_name text No -
description text Yes NULL
charging_basis tarpaulin_addon_charging_basis No -
is_default boolean No false
is_active boolean No true
is_provisional boolean No false
sort_order smallint No 0
created_at timestamptz No now()
updated_at timestamptz No now()
-    Primary Key
-    code
    Seed Codes
       -   four_corner_eyelets
       -   perimeter_eyelets
       -   hemming_all_sides
       -   layout_design
    Only one eyelet mode may be selected:
       - four_corner_eyelets
       - OR
       - perimeter_eyelets


Table 17 - tarpaulin_addon_rates
Stores add-on rates and additional processing durations.
     Column                           Type                   Null   Default
     id                               uuid                   No     gen_random_uuid()

addon_code text No -
amount numeric(12,2) No 0.00
minimum_extra_seconds integer No 0
maximum_extra_seconds integer No 0
is_active boolean No true
is_provisional boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
    Foreign Key
          - addon_code
          - -> tarpaulin_addon_options.code
          - ON DELETE RESTRICT
    Constraints
          - amount >= 0
          - minimum_extra_seconds >= 0
          - maximum_extra_seconds >= minimum_extra_seconds




                                                                              SwiftPress | Clean Consolidated Revision | Page 17
~~~

## Version 3.2 PDF Page 18

~~~text
SwiftPress Final Physical Database Schema Design v3.2


    Required Index
          - CREATE UNIQUE INDEX one_active_tarpaulin_addon_rate_idx
          - ON public.tarpaulin_addon_rates(addon_code)
          - WHERE is_active = true;


Table 18 - etc_baselines
Stores Standard ETC durations and Tarpaulin production windows.
    Column Type Null Default
    id uuid No gen_random_uuid()
    baseline_code text No -
    branch_id uuid Yes NULL
    baseline_type etc_baseline_type No -
    service_code text Yes NULL
    finishing_code text Yes NULL
    queue_lane queue_lane No standard
    calculation_mode estimate_mode No queue_based
    calculation_basis text No -
    minimum_duration_seconds integer No 0
    maximum_duration_seconds integer No 0
    is_active boolean No true
    is_provisional boolean No true
    created_at timestamptz No now()
    updated_at timestamptz No now()

-    Foreign keys:
-    branch_id -> branches.id, ON DELETE RESTRICT
-    service_code -> services.code, ON DELETE RESTRICT
-    finishing_code -> finishing_options.code, ON DELETE RESTRICT
-    Constraints:
-    baseline_code must not be blank.
-    calculation_basis must be one of per_page, per_piece, per_order, per_selected_piece, production_window.
-    minimum_duration_seconds >= 0.
-    maximum_duration_seconds >= minimum_duration_seconds.
-    service_per_page with per_page applies to B&W Print, Colored Print, and Book Binding.
-    service_per_page with per_piece applies to Photo Print.
-    service_setup uses per_order for Standard services.
-    finishing uses per_order or per_selected_piece.
-    production_window applies only to Tarpaulin with the tarpaulin lane and production_window mode.
-    Required index:
-    etc_baselines_active_selector_uidx is an expression-based partial unique index over branch, baseline selector, lane,
     mode, and calculation basis where is_active = true.
-    Required trigger:
-    set_etc_baselines_updated_at executes public.set_updated_at().


7. SESSIONS, SUBMISSIONS, FILES, AND COST TABLES
Table 19 - guest_sessions
Stores temporary walk-in access.
     Column                   Type                                 Null   Default
     id                       uuid                                 No     gen_random_uuid()

branch_id uuid No -
access_token_hash text No -
status guest_session_status No 'open'
submission_expires_at timestamptz No now() + interval '30 minutes'
anchored_at timestamptz Yes NULL
fallback_expires_at timestamptz Yes NULL
terminated_at timestamptz Yes NULL
termination_reason guest_session_termination_reason Yes NULL



                                                                               SwiftPress | Clean Consolidated Revision | Page 18
~~~

## Version 3.2 PDF Page 19

~~~text
SwiftPress Final Physical Database Schema Design v3.2


sanitized_at timestamptz Yes NULL
created_at timestamptz No now()
updated_at timestamptz No now()
  Foreign Key
    - branch_id
    - -> branches.id
    - ON DELETE RESTRICT

        Constraints - UNIQUE(access_token_hash) - - status = open - -> anchored_at IS NULL - AND
    terminated_at IS NULL - AND termination_reason IS NULL - - status = anchored - -> anchored_at IS NOT
      NULL - AND fallback_expires_at IS NOT NULL - AND terminated_at IS NULL - - status = terminated -
                       -> terminated_at IS NOT NULL - AND termination_reason IS NOT NULL
  Required Indexes
    -   CREATE INDEX guest_sessions_submission_expiry_idx
    -   ON public.guest_sessions(status, submission_expires_at);
    -
    -   CREATE INDEX guest_sessions_fallback_expiry_idx
    -   ON public.guest_sessions(status, fallback_expires_at);
    -
    -   CREATE INDEX guest_sessions_branch_status_idx
    -   ON public.guest_sessions(branch_id, status);


Table 20 - order_submissions
Stores pre-order configuration before final order creation.
   Column                                     Type              Null Default
   id                                         uuid              No    gen_random_uuid()

branch_id uuid No -
customer_id uuid Yes NULL
guest_session_id uuid Yes NULL
service_code text No -
order_type order_type No -
status submission_status No 'draft'
paper_size paper_size Yes NULL
photo_option_id uuid Yes NULL
photo_material photo_material Yes NULL
book_title_line_count smallint No 0
book_name_count smallint No 0
quantity integer No 1
total_pages integer Yes NULL
subtotal_amount numeric(12,2) No 0.00
finishing_amount numeric(12,2) No 0.00
addon_amount numeric(12,2) No 0.00
total_amount numeric(12,2) No 0.00
calculation_snapshot jsonb No '{}'::jsonb
uses_provisional_configuration boolean No false
branch_locked_at timestamptz Yes NULL
configuration_locked_at timestamptz Yes NULL
expires_at timestamptz Yes NULL
created_at timestamptz No now()
updated_at timestamptz No now()



                                                                          SwiftPress | Clean Consolidated Revision | Page 19
~~~

## Version 3.2 PDF Page 20

~~~text
SwiftPress Final Physical Database Schema Design v3.2


     Foreign Keys - branch_id - -> branches.id - ON DELETE RESTRICT - - customer_id - -> profiles.id -
        ON DELETE RESTRICT - - guest_session_id - -> guest_sessions.id - ON DELETE RESTRICT - -
               service_code - -> services.code - ON DELETE RESTRICT - - photo_option_id - ->
                                photo_print_options.id - ON DELETE RESTRICT
    Ownership Constraints
    Registered:
       - order_type = registered
       - customer_id IS NOT NULL
       - guest_session_id IS NULL
    Walk-in:
       - order_type = walk_in
       - guest_session_id IS NOT NULL
       - customer_id IS NULL
    Other Constraints
       -   quantity > 0
       -   book_title_line_count >= 0
       -   book_name_count >= 0
       -   total_pages > 0 when non-null
       -
       -   subtotal_amount >= 0
       -   finishing_amount >= 0
       -   addon_amount >= 0
       -   total_amount >= 0
       -
       -   total_amount =
       -   subtotal_amount +
       -   finishing_amount +
       -   addon_amount
    Other lifecycle rules:
       - Guest submissions cannot use tarpaulin_printing.
       - Photo Studio options cannot be selected.
       - Service-specific fields must match the service.
       - branch_locked_at is set upon the first active file upload.
       - configuration_locked_at is set when Proceed is selected.
       - Locked submissions cannot be modified.
       - One converted submission creates only one order.
    Required Indexes
       -   CREATE INDEX submissions_customer_status_idx
       -   ON public.order_submissions(
       -      customer_id,
       -      status,
       -      created_at DESC
       -   );
       -
       -   CREATE INDEX submissions_guest_session_idx
       -   ON public.order_submissions(guest_session_id);
       -
       -   CREATE INDEX submissions_branch_status_idx
       -   ON public.order_submissions(
       -      branch_id,
       -      status,
       -      created_at DESC
       -   );

-
-    CREATE INDEX submissions_service_idx
-    ON public.order_submissions(
-    service_code,
-    created_at DESC
-    );

Table 21 - order_files
Stores private original-file and preview-file metadata. Validation state belongs here; AFA lifecycle state belongs only to
file_analyses.
    Column Type Null Default
    id uuid No gen_random_uuid()
    submission_id uuid No -
    order_id uuid Yes NULL
    file_sequence integer No 1
    storage_scope storage_scope No      -



                                                                                 SwiftPress | Clean Consolidated Revision | Page 20
~~~

## Version 3.2 PDF Page 21

~~~text
SwiftPress Final Physical Database Schema Design v3.2


    original_file_name text No -
    mime_type text No -
    extension text No -
    size_bytes bigint No -
    sha256_hex text Yes NULL
    canonical_sha256_hex text Yes NULL
    original_bucket text Yes NULL
    original_object_path text Yes NULL
    preview_bucket text Yes NULL
    preview_object_path text Yes NULL
    page_count integer Yes NULL
    validation_status file_validation_status No       pending
    validation_message text Yes NULL
    preview_generated_at timestamptz Yes NULL
    retention_delete_at timestamptz Yes NULL
    deleted_at timestamptz Yes NULL
    deletion_reason text Yes NULL
    created_at timestamptz No now()
    updated_at timestamptz No now()

-    Foreign keys:
-    submission_id -> order_submissions.id, ON DELETE RESTRICT
-    order_id -> orders.id, ON DELETE RESTRICT
-    Constraints:
-    UNIQUE(submission_id, file_sequence).
-    file_sequence > 0; size_bytes > 0; extension must be lowercase.
-    page_count is null or positive; sha256_hex and canonical_sha256_hex are each null or 64 lowercase hexadecimal characters.
-    Original and preview bucket/path values must appear as complete pairs.
-    An active nondeleted file requires original storage metadata.
-    A deleted file requires a deletion reason.
-    Required indexes:
-    order_files_submission_idx(submission_id)
-    order_files_order_idx(order_id)
-    unique original and preview object indexes where paths are present
-    order_files_cleanup_idx(retention_delete_at) for undeleted cleanup candidates
-    order_files_validation_idx(validation_status)
-    AFA contract:
-    B&W Print, Colored Print, and Book Binding files receive file_analyses rows.
-    Photo Print and Tarpaulin files do not receive file_analyses rows.
-    order_files does not duplicate AFA state.
-    Canonical production-artifact contract:
-    canonical_sha256_hex stores the trusted SHA-256 fingerprint of the
     production artifact.
-    For a direct PDF, the uploaded original PDF is canonical and
     canonical_sha256_hex equals sha256_hex.
-    For a successfully converted DOCX, the generated validated PDF is
     canonical and canonical_sha256_hex is the SHA-256 fingerprint of that
     generated PDF.
-    The original DOCX remains private source/provenance and is not used as the
     printed production file after successful canonical conversion.
-    DOCX canonical readiness requires complete preview bucket/path metadata and
     a non-null preview_generated_at timestamp.
-    A trusted canonical artifact requires a positive page_count and valid
     canonical_sha256_hex before AFA/Proceed use.
-    Historical locked, paid, or Completed rows may retain a null
     canonical_sha256_hex and are not silently regenerated or rewritten.
-    Proceed locks the approved canonical artifact identity/fingerprint.
-    Post-lock production-artifact substitution must fail closed.
-    B&W Print, Colored Print, and Book Binding use the shared canonical-analysis
     artifact path where applicable.
-    Photo Print remains outside AFA.
-    Tarpaulin Printing remains outside AFA even when its future DOCX production
     path uses canonical conversion.
-    Required trigger:
-    set_order_files_updated_at executes public.set_updated_at().

Table 22 - submission_finishing_items
Stores Staple, Folder, and Lamination selections.
    Column                        Type              Null   Default
    id                            uuid              No     gen_random_uuid()

submission_id uuid No -
finishing_code text No -
quantity integer No 1
target_file_id uuid Yes NULL
target_page_number integer Yes NULL
created_at timestamptz No now()
updated_at timestamptz No now()
     Foreign Keys - submission_id - -> order_submissions.id - ON DELETE RESTRICT - - finishing_code -
      -> finishing_options.code - ON DELETE RESTRICT - - target_file_id - -> order_files.id - ON DELETE
                                                RESTRICT
    Rules
         - quantity > 0
         - target_page_number > 0 when non-null

-    Staple:



                                                                               SwiftPress | Clean Consolidated Revision | Page 21
~~~

## Version 3.2 PDF Page 22

~~~text
SwiftPress Final Physical Database Schema Design v3.2


     -    One row per submission
     -    Quantity equals submission quantity
     -    Target file and page must be null
-    Folder:
     -    One row per submission
     -    Target file and page must be null
-    Lamination:
     -    Target file required
     -    Page required unless the target is one standalone JPG or PNG
     -    Target file must belong to the same submission
     -    Page must not exceed file page count
-    Tarpaulin does not use this table.
-    Rows become immutable after Proceed.
    Required Indexes
       -   CREATE UNIQUE INDEX submission_single_finishing_uidx
       -   ON public.submission_finishing_items(
       -     submission_id,
       -     finishing_code
       -   )
       -   WHERE finishing_code IN ('staple', 'folder');
       -
       -   CREATE UNIQUE INDEX submission_lamination_target_uidx
       -   ON public.submission_finishing_items(
       -     submission_id,
       -     target_file_id,
       -     COALESCE(target_page_number, 0)
       -   )
       -   WHERE finishing_code = 'lamination';


Table 23 - submission_tarpaulin_details
Stores one Tarpaulin configuration per Tarpaulin submission.
     Column                           Type              Null         Default
     submission_id                    uuid              No           -

tarpaulin_size_id uuid No -
tarpaulin_material_id uuid No -
requested_width_ft numeric(8,2) No -
requested_height_ft numeric(8,2) No -
     area_sq_ft                       numeric(12,2)     Generate     requested_width_ft *
                                                        d            requested_height_ft
    perimeter_ft                       numeric(12,2)     Generate   2 * (requested_width_ft +
                                                         d          requested_height_ft)

size_label_snapshot text No -
material_name_snapshot text No -
material_weight_oz_snapshot numeric(6,2) No -
is_provisional_snapshot boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
      Primary Key and Foreign Keys - submission_id - -> order_submissions.id - ON DELETE RESTRICT - -
         tarpaulin_size_id - -> tarpaulin_sizes.id - ON DELETE RESTRICT - - tarpaulin_material_id - ->
                                  tarpaulin_materials.id - ON DELETE RESTRICT
    Rules
      -   Parent submission must use tarpaulin_printing.
      -   Parent submission must be registered.
      -   Requested dimensions must match the selected normalized size in either orientation.
      -   Validation uses:
      -   LEAST(requested_width_ft, requested_height_ft)
      -   GREATEST(requested_width_ft, requested_height_ft)

-    Dimensions must remain within tarpaulin_settings.


                                                                               SwiftPress | Clean Consolidated Revision | Page 22
~~~

## Version 3.2 PDF Page 23

~~~text
SwiftPress Final Physical Database Schema Design v3.2


-    Exactly one active file must exist before Proceed.
-    Quantity remains in order_submissions.

Table 24 - submission_tarpaulin_addons
Stores selected Tarpaulin add-ons and operational snapshots.
     Column                              Type                             Null    Default
     id                                  uuid                             No      gen_random_uuid()

submission_id uuid No -
addon_code text No -
selected_units numeric(14,4) No 1.0000
display_name_snapshot text No -
charging_basis_snapshot tarpaulin_addon_charging_basis No -
minimum_extra_seconds_sna integer No 0 pshot
maximum_extra_seconds_sna integer No 0 pshot
is_provisional_snapshot boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
      Foreign Keys - submission_id - -> order_submissions.id - ON DELETE RESTRICT - - addon_code -
                           -> tarpaulin_addon_options.code - ON DELETE RESTRICT
    Constraints
          - UNIQUE(submission_id, addon_code)
          - selected_units > 0
          - maximum_extra_seconds_snapshot >= minimum_extra_seconds_snapshot

Authoritative Unit Calculations The backend calculates selected_units.
-    Four-Corner Eyelets
-    selected_units = 4 × submission quantity
    Perimeter Eyelets
          -   eyelets per Tarpaulin =
          -   GREATEST(4, CEIL(perimeter_ft / 2))
          -
          -   selected_units =
          -   eyelets per Tarpaulin × submission quantity

Perimeter eyelets replace the default four-corner mode.
    Hemming
          - selected_units =
          - perimeter_ft × submission quantity

-    Layout and Design
-    selected_units = 1
Rows become immutable after Proceed.

Table 25 - file_analyses
Stores file-level validation and AFA processing results.
     Column                      Type                      Null   Default
     id                          uuid                      No     gen_random_uuid()

file_id uuid No -
service_code text No -
status analysis_status No 'queued'
engine_version text Yes NULL
total_pages integer Yes NULL
summary jsonb No '{}'::jsonb
error_code text Yes NULL



                                                                               SwiftPress | Clean Consolidated Revision | Page 23
~~~

## Version 3.2 PDF Page 24

~~~text
SwiftPress Final Physical Database Schema Design v3.2


error_message text Yes NULL
started_at timestamptz Yes NULL
completed_at timestamptz Yes NULL
created_at timestamptz No now()
updated_at timestamptz No now()
     Foreign Keys - file_id - -> order_files.id - ON DELETE RESTRICT - - service_code - -> services.code
                                             - ON DELETE RESTRICT
     Constraints - UNIQUE(file_id) - total_pages > 0 when non-null - - status = completed - -> completed_at
        IS NOT NULL - - status = failed - -> error_code IS NOT NULL - OR error_message IS NOT NULL
A completed document-service analysis requires an engine version. Completed results become immutable after submission
lock.
    Required Index
          - CREATE UNIQUE INDEX file_analyses_file_uidx
          - ON public.file_analyses(file_id);

-    AFA scope rule:
-    file_analyses rows exist only for B&W Print, Colored Print, and Book Binding files.
-    Photo Print and Tarpaulin files do not receive file_analyses rows. Table 26 - file_page_analyses Stores page-level AFA
     output. Column                  Type                       Null Default
id bigint generated always as identity No -
file_analysis_id uuid No -
page_number integer No -
coverage_tier_id uuid Yes NULL
tier_code_snapshot text Yes NULL
tier_name_snapshot text Yes NULL
has_graphic boolean No false
black_coverage_pct numeric(5,2) Yes NULL
colored_coverage_pct numeric(5,2) Yes NULL
analysis_payload jsonb No '{}'::jsonb
created_at timestamptz No now()
     Foreign Keys - file_analysis_id - -> file_analyses.id - ON DELETE RESTRICT - - coverage_tier_id - ->
                                     coverage_tiers.id - ON DELETE RESTRICT
    Constraints
          -   UNIQUE(file_analysis_id, page_number)
          -   page_number > 0
          -
          -   black_coverage_pct BETWEEN 0 AND 100
          -   colored_coverage_pct BETWEEN 0 AND 100

This table stores analysis output only. Monetary page charges are stored in submission_cost_items, not here.
    Required Index
          - CREATE INDEX file_page_analyses_tier_idx
          - ON public.file_page_analyses(coverage_tier_id);


Table 27 - submission_cost_items
Stores authoritative itemized pricing.
     Column                       Type                          Null   Default
     id                           bigint generated always as    No     -
                                  identity

submission_id uuid No -
item_type cost_item_type No -
service_code text No -
file_page_analysis_id bigint Yes NULL


                                                                              SwiftPress | Clean Consolidated Revision | Page 24
~~~

## Version 3.2 PDF Page 25

~~~text
SwiftPress Final Physical Database Schema Design v3.2


document_print_rate_id uuid Yes NULL
book_binding_rate_id uuid Yes NULL
photo_print_rate_id uuid Yes NULL
finishing_rate_id uuid Yes NULL
tarpaulin_rate_id uuid Yes NULL
tarpaulin_addon_rate_id uuid Yes NULL
description text No -
quantity numeric(14,4) No 1.0000
unit_amount numeric(12,2) No 0.00
     line_amount                  numeric(12,2)              Generate      round(quantity *
                                                             d             unit_amount, 2)

is_provisional_snapshot boolean No false
metadata jsonb No '{}'::jsonb
created_at timestamptz No now()
       Foreign Keys All use ON DELETE RESTRICT. - submission_id -> order_submissions.id - service_code ->
              services.code - file_page_analysis_id -> file_page_analyses.id - document_print_rate_id ->
          document_print_rates.id - book_binding_rate_id -> book_binding_rates.id - photo_print_rate_id ->
        photo_print_rates.id - finishing_rate_id -> finishing_rates.id - tarpaulin_rate_id -> tarpaulin_rates.id -
                                  tarpaulin_addon_rate_id -> tarpaulin_addon_rates.id
    Constraints
       - quantity > 0
       - unit_amount >= 0
       - trim(description) <> ''
    A validation trigger enforces the appropriate source references for each item_type.
    Examples:
       - document_page:
       - file_page_analysis_id required
       - document_print_rate_id required
       -
       - book_binding_base:
       - book_binding_rate_id required
       -
       - photo_package:

-    photo_print_rate_id required
-
-    lamination:
-    finishing_rate_id required
-
-    tarpaulin_print:
-    tarpaulin_rate_id required
-
-    tarpaulin_layout_design:
-    tarpaulin_addon_rate_id required
Rows are written only by calculate_submission_cost(). They become immutable after Proceed.
    Required Indexes
          -   CREATE INDEX submission_cost_items_submission_idx
          -   ON public.submission_cost_items(submission_id, item_type);
          -
          -   CREATE INDEX submission_cost_items_page_analysis_idx
          -   ON public.submission_cost_items(file_page_analysis_id)
          -   WHERE file_page_analysis_id IS NOT NULL;




                                                                             SwiftPress | Clean Consolidated Revision | Page 25
~~~

## Version 3.2 PDF Page 26

~~~text
SwiftPress Final Physical Database Schema Design v3.2



8. ORDERS AND OPERATIONAL TABLES
Table 28 - orders
Stores finalized registered and walk-in orders. Structural checks validate the current row; protected functions validate creation
and authorized transitions.
    Column Type Null Default
    id uuid No gen_random_uuid()
    order_reference text No -
    submission_id uuid No -
    branch_id uuid No -
    customer_id uuid Yes NULL
    guest_session_id uuid Yes NULL
    service_code text No -
    order_type order_type No -
    status order_status No -
    queue_lane queue_lane No -
    quantity integer No 1
    paper_size paper_size Yes NULL
    total_pages integer Yes NULL
    total_amount numeric(12,2) No -
    uses_provisional_configuration boolean No false
    customer_display_name_snapshot text No Walk-in Customer
    service_display_name_snapshot text No -
    pricing_snapshot jsonb No {}
    created_at timestamptz No now()
    confirmed_at timestamptz Yes NULL
    processing_started_at timestamptz Yes NULL
    ready_at timestamptz Yes NULL
    completed_at timestamptz Yes NULL
    updated_at timestamptz No now()

-    Core constraints:
-    order_reference and submission_id are unique.
-    Registered orders require customer_id and prohibit guest_session_id.
-    Walk-in orders require guest_session_id and prohibit customer_id.
-    Registered orders cannot be Pending.
-    Walk-in orders cannot use Tarpaulin Printing.
-    Tarpaulin orders use the tarpaulin lane; all other services use the standard lane.
-    quantity > 0; total_pages is null or positive; total_amount > 0.
-    Snapshot display names must not be blank; pricing_snapshot must be a JSON object.
-    Status timestamps follow the approved Pending, Confirmed, Processing, Ready for Claiming, and Completed matrix and
     chronological order.
-    Unresolved decision:
-    The approved contract does not yet define a dedicated status or timestamp for an unpaid Pending walk-in order whose
     payment window has expired. No such state or column may be invented without approval.
Required indexes and trigger are defined by the committed migration.

Table 29 - order_status_history
Stores the permanent audit timeline of order-status transitions.
    Column Type Null Default or generation
    id bigint No GENERATED ALWAYS AS IDENTITY
    order_id uuid No -
    from_status order_status Yes NULL
    to_status order_status No -
    actor_type status_change_actor No -
    changed_by uuid Yes NULL
    reason text Yes NULL
    changed_at timestamptz No now()

-    Foreign keys:
-    order_id -> orders.id, ON DELETE RESTRICT
-    changed_by -> profiles.id, ON DELETE RESTRICT
-    Constraint totals:
-    one primary key on id
-    zero separate UNIQUE constraints



                                                                                 SwiftPress | Clean Consolidated Revision | Page 26
~~~

## Version 3.2 PDF Page 27

~~~text
SwiftPress Final Physical Database Schema Design v3.2


-    two foreign keys
-    zero CHECK constraints
-    Required index:
-    order_status_history_order_changed_idx(order_id, changed_at), ascending, nonunique, and nonpartial.
-    Lifecycle contract:
-    Initial history rows may use null from_status.
-    Every protected status change must insert one history row atomically with the order update.
-    Actor authorization, previous-state validation, forward-transition validation, direct-write prevention, and append-only
     UPDATE/DELETE protection are mandatory later controls.
-    Identity values are unique audit identifiers and are not required to be gapless.

Table 30 - payments
Stores online and counter payment attempts.
     Column                      Type                 Null    Default
     id                          uuid                 No      gen_random_uuid()

submission_id uuid No -
order_id uuid Yes NULL
branch_id uuid No -
method payment_method No -
status payment_status No 'pending'
amount numeric(12,2) No -
provider text Yes NULL
provider_reference text Yes NULL
idempotency_key text No -
paid_at timestamptz Yes NULL
failed_at timestamptz Yes NULL
expires_at timestamptz Yes NULL
metadata jsonb No '{}'::jsonb
created_at timestamptz No now()
updated_at timestamptz No now()
     Foreign Keys All use ON DELETE RESTRICT. - submission_id -> order_submissions.id - order_id -> orders.id
                                          - branch_id -> branches.id
     Constraints - amount > 0 - UNIQUE(idempotency_key) - - successful -> paid_at IS NOT NULL - failed ->
      failed_at IS NOT NULL - expired -> expires_at IS NOT NULL - pending -> paid_at IS NULL AND failed_at IS
                                                       NULL
     Method rules: - gcash_online - -> registered submission - - cash or gcash_counter - -> walk-in submission
Branch and order must match the submission. The successful amount must equal the locked submission total.
    Required Indexes
       -   CREATE UNIQUE INDEX one_successful_payment_per_submission_idx
       -   ON public.payments(submission_id)
       -   WHERE status = 'successful';
       -
       -   CREATE UNIQUE INDEX one_successful_payment_per_order_idx
       -   ON public.payments(order_id)
       -   WHERE status = 'successful'
       -    AND order_id IS NOT NULL;
       -
       -   CREATE UNIQUE INDEX payments_provider_reference_uidx
       -   ON public.payments(provider, provider_reference)
       -   WHERE provider_reference IS NOT NULL;
       -
       -   CREATE INDEX payments_branch_paid_idx

-    ON public.payments(branch_id, paid_at DESC)
-    WHERE status = 'successful';


                                                                                  SwiftPress | Clean Consolidated Revision | Page 27
~~~

## Version 3.2 PDF Page 28

~~~text
SwiftPress Final Physical Database Schema Design v3.2


Terminal payment rows are immutable except for order linking inside the same protected transaction.

Table 31 - queue_entries
Stores active and historical queue-entry records.
    Column Type Null Default
    id uuid No gen_random_uuid()
    order_id uuid No -
    branch_id uuid No -
    queue_lane queue_lane No -
    position integer No -
    enqueued_at timestamptz No now()
    removed_at timestamptz Yes NULL
    removal_reason text Yes NULL
    created_at timestamptz No now()
    updated_at timestamptz No now()

-    Core constraints:
-    order_id -> orders.id, ON DELETE RESTRICT
-    branch_id -> branches.id, ON DELETE RESTRICT
-    UNIQUE(order_id)
-    position > 0
-    Required indexes:
-    queue_active_branch_lane_position_uidx(branch_id, queue_lane, position) WHERE removed_at IS NULL
-    queue_entries_branch_lane_active_idx(branch_id, queue_lane, position) WHERE removed_at IS NULL
-    Required trigger:
-    set_queue_entries_updated_at executes public.set_updated_at().
Protected functions must enforce confirmed-order eligibility, branch/lane matching, row-locked position assignment, separate
Standard and Tarpaulin lanes, five-walk-in fairness, active-row removal, lane normalization, affected estimate recalculation, and
direct-mutation prevention.

Table 32 - order_estimates
Stores one current Standard ETC or Tarpaulin production-window record per active order.
    Column Type Null Default
    order_id uuid No -; primary key
    branch_id uuid No -
    queue_lane queue_lane No -
    calculation_mode estimate_mode No -
    status estimate_status No available
    queue_wait_seconds integer No 0
    job_duration_seconds integer No 0
    earliest_ready_at timestamptz Yes NULL
    latest_ready_at timestamptz Yes NULL
    unavailable_reason text Yes NULL
    calculation_snapshot jsonb No {}
    calculated_at timestamptz No now()
    created_at timestamptz No now()
    updated_at timestamptz No now()

-    Foreign keys:
-    order_id -> orders.id, ON DELETE RESTRICT
-    branch_id -> branches.id, ON DELETE RESTRICT
-    Approved CHECK constraints:
-    queue_wait_seconds >= 0
-    job_duration_seconds >= 0
-    latest_ready_at >= earliest_ready_at
-    Available rows require both ready timestamps and no unavailable reason; unavailable rows require a reason and no ready
     timestamps.
-    Required indexes:
-    order_estimates_branch_lane_idx(branch_id, queue_lane, status)
-    order_estimates_earliest_idx(earliest_ready_at) WHERE status = available
-    Required trigger:
-    set_order_estimates_updated_at executes public.set_updated_at().




                                                                                SwiftPress | Clean Consolidated Revision | Page 28
~~~

## Version 3.2 PDF Page 29

~~~text
SwiftPress Final Physical Database Schema Design v3.2


Trusted functions validate Standard queue_based and Tarpaulin production_window behavior against the referenced order and
service. The table does not use an additional row-local lane/mode constraint. Tarpaulin duration never contributes to Standard
ETC.

Table 33 - claim_tokens
Stores claim-token generations.
     Column                    Type                               Null Default
     id                        uuid                               No    gen_random_uuid()

order_id uuid No -
generation_number smallint No -
status claim_token_status No 'active'
token_hash text No -
encrypted_token text Yes -
token_fingerprint text No -
generated_by uuid Yes NULL
created_at timestamptz No now()
invalidated_at timestamptz Yes NULL
invalidation_reason claim_token_invalidation_reason Yes NULL
invalidated_by uuid Yes NULL
          Foreign Keys All use ON DELETE RESTRICT. - order_id -> orders.id - generated_by -> profiles.id -
                                           invalidated_by -> profiles.id
    Constraints
          - UNIQUE(order_id, generation_number)
          - generation_number > 0
    Active:
        - encrypted_token IS NOT NULL
        - invalidated_at IS NULL
        - invalidation_reason IS NULL

-    Invalidated:
-    encrypted_token IS NULL
-    invalidated_at IS NOT NULL
-    invalidation_reason IS NOT NULL
    Only one active token per order:
       - CREATE UNIQUE INDEX one_active_claim_token_per_order_idx
       - ON public.claim_tokens(order_id)
       - WHERE status = 'active';
    Required Index
          - CREATE INDEX claim_tokens_order_generation_idx
          - ON public.claim_tokens(order_id, generation_number DESC);

There is no direct customer table access. get_active_claim_token() returns the display representation only after ownership and
status verification. PIN verification must also be rate-limited by the backend/API layer.

Table 34 - release_records
Append-only release and token-regeneration audit.
     Column                             Type                                   Null     Default
     id                                 bigint generated always as identity    No       -

order_id uuid No -
branch_id uuid No -
action_type release_action_type No -
verification_method verification_method Yes NULL
performed_by uuid No -
order_reference_snapshot text No -



                                                                              SwiftPress | Clean Consolidated Revision | Page 29
~~~

## Version 3.2 PDF Page 30

~~~text
SwiftPress Final Physical Database Schema Design v3.2


customer_display_name_snaps text No - hot
order_type_snapshot order_type No -
token_fingerprint text No -
metadata jsonb No '{}'::jsonb
occurred_at timestamptz No now()
            Foreign Keys All use ON DELETE RESTRICT. - order_id -> orders.id - branch_id -> branches.id -
                                            performed_by -> profiles.id
        Constraints - action_type = order_released - -> verification_method IS NOT NULL - - action_type =
                               token_regenerated - -> verification_method IS NULL
Release records do not have an automatic 90-day purge. They remain append-only unless a formal retention policy is approved
later.
  Required Indexes
        -   CREATE INDEX release_records_branch_occurred_idx
        -   ON public.release_records(branch_id, occurred_at DESC);
        -
        -   CREATE INDEX release_records_order_idx
        -   ON public.release_records(order_id);



9. NOTIFICATION TABLES
Table 35 - notifications
Stores registered-customer in-app notifications.
   Column                    Type                   Null    Default
   id                        uuid                   No      gen_random_uuid()

customer_id uuid No -
order_id uuid Yes NULL
type notification_type No -
title text No -
body text No -
data jsonb No '{}'::jsonb
read_at timestamptz Yes NULL
created_at timestamptz No now()
          Foreign Keys - customer_id -> profiles.id ON DELETE RESTRICT - order_id -> orders.id ON DELETE
                                                     RESTRICT
Only read_at may be changed after insertion.
  Required Index
        - CREATE INDEX notifications_customer_unread_idx
        - ON public.notifications(
        - customer_id,
        - read_at,
        - created_at DESC
        - );


Table 36 - push_subscriptions
Stores Web Push subscription details.
   Column                   Type             Null      Default
   id                       uuid             No        gen_random_uuid()

customer_id uuid No -
endpoint text No -
p256dh_key text No -
auth_key text No -


                                                                                SwiftPress | Clean Consolidated Revision | Page 30
~~~

## Version 3.2 PDF Page 31

~~~text
SwiftPress Final Physical Database Schema Design v3.2


user_agent text Yes NULL
is_active boolean No true
last_used_at timestamptz Yes NULL
created_at timestamptz No now()
updated_at timestamptz No now()
    Foreign Key
          - customer_id
          - -> profiles.id
          - ON DELETE RESTRICT

-    Constraint
-    UNIQUE(endpoint)
Customers may manage only their own subscriptions.


10. INVENTORY TABLES
Table 37 - inventory_items
Defines trackable consumables.
     Column                           Type               Null   Default
     id                               uuid               No     gen_random_uuid()

code text No -
display_name text No -
category text No -
base_unit inventory_unit No -
reporting_unit inventory_unit Yes NULL
units_per_reporting_unit numeric(14,4) No 1.0000
default_minimum_threshold numeric(14,4) No 1.0000
is_active boolean No true
is_provisional boolean No false
created_at timestamptz No now()
updated_at timestamptz No now()
    Constraints
       -   UNIQUE(code)
       -   UNIQUE(lower(display_name))
       -
       -   units_per_reporting_unit > 0
       -   default_minimum_threshold >= 0
    Bond paper uses:
       - base_unit = sheet
       - reporting_unit = ream
       - units_per_reporting_unit = 500
    Required Index
       - CREATE INDEX inventory_items_category_active_idx
       - ON public.inventory_items(category, is_active);


Table 38 - branch_inventory
Stores branch stock balances.
     Column                       Type                   Null      Default
     branch_id                    uuid                   No        -

inventory_item_id uuid No -
quantity_on_hand numeric(14,4) No 0.0000
minimum_threshold numeric(14,4) No -



                                                                             SwiftPress | Clean Consolidated Revision | Page 31
~~~

## Version 3.2 PDF Page 32

~~~text
SwiftPress Final Physical Database Schema Design v3.2


created_at timestamptz No now()
updated_at timestamptz No now()
Composite Primary Key
  - (branch_id, inventory_item_id)
Foreign Keys
  - branch_id -> branches.id ON DELETE RESTRICT
  - inventory_item_id -> inventory_items.id ON DELETE RESTRICT
Constraints
  - quantity_on_hand >= 0
  - minimum_threshold >= 0
Required Indexes
  CREATE INDEX branch_inventory_branch_idx
    ON public.branch_inventory(branch_id);

  CREATE INDEX branch_inventory_low_stock_idx
    ON public.branch_inventory(branch_id)
    WHERE quantity_on_hand <= minimum_threshold;


Table 39 - inventory_usage_rules
Maps service output to consumable use.

Column                          Type                         Null  Default
id                              uuid                         No    gen_random_uuid()
service_code                    text                         No    -
inventory_item_id               uuid                         No    -
paper_size                      paper_size                   Yes   NULL
coverage_tier_id                uuid                         Yes   NULL
photo_option_id                 uuid                         Yes   NULL
photo_material                  photo_material               Yes   NULL
finishing_code                  text                         Yes   NULL
tarpaulin_material_id           uuid                         Yes   NULL
tarpaulin_addon_code            text                         Yes   NULL
consumption_basis               inventory_consumption_basis  No    -
quantity_per_unit               numeric(14,4)                No    1.0000
formula_parameters              jsonb                        No    '{}'::jsonb
is_active                       boolean                      No    true
is_provisional                  boolean                      No    true
created_at                      timestamptz                  No    now()
updated_at                      timestamptz                  No    now()

Foreign Keys - all use ON DELETE RESTRICT
  - service_code -> services.code
  - inventory_item_id -> inventory_items.id
  - coverage_tier_id -> coverage_tiers.id
  - photo_option_id -> photo_print_options.id
  - finishing_code -> finishing_options.code
  - tarpaulin_material_id -> tarpaulin_materials.id
  - tarpaulin_addon_code -> tarpaulin_addon_options.code

Constraint
  - quantity_per_unit > 0

Service-selector final rules
  - Document services may use paper_size and coverage_tier_id.
  - Photo Print may use photo_option_id and photo_material.
  - Standard finishing may use finishing_code.
  - Tarpaulin may use tarpaulin_material_id and tarpaulin_addon_code.
  - Selector fields irrelevant to the selected service family must be null.

                                                                                SwiftPress | Clean Consolidated Revision | Page 32
~~~

## Version 3.2 PDF Page 33

~~~text
SwiftPress Final Physical Database Schema Design v3.2


Selector-Validation Enforcement Phase
The service-selector rules are mandatory final database requirements.

The structural migration for inventory_usage_rules creates the table, foreign keys, quantity_per_unit CHECK, corrected active
selector uniqueness index, required lookup indexes, and the basic updated_at trigger. It must not hard-code a service-family
truth table because the approved functional and physical designs do not define every required, optional, mutually exclusive, or
combinable selector state.

The later protected validation-function and trigger phase must enforce:
  - Document-service selector compatibility.
  - Photo Print selector compatibility.
  - Standard-finishing selector compatibility.
  - Tarpaulin material and add-on selector compatibility.
  - Rejection of selector fields irrelevant to the selected service family.
  - Verification that selectors belong to the selected service/configuration where applicable.
  - Approved active-parent validation where required.
These controls must use authoritative persisted database records and must not trust frontend selector classification.

Active Uniqueness - corrected immutable definition
The explicit enum-null flags preserve the distinction between NULL and the typed fallback enum values.

CREATE UNIQUE INDEX inventory_usage_rules_active_selector_uidx
  ON public.inventory_usage_rules (
    service_code,
    inventory_item_id,
    (paper_size IS NULL),
    COALESCE(paper_size, 'short'::public.paper_size),
    COALESCE(coverage_tier_id, '00000000-0000-0000-0000-000000000000'::uuid),
    COALESCE(photo_option_id, '00000000-0000-0000-0000-000000000000'::uuid),
    (photo_material IS NULL),
    COALESCE(photo_material, 'glossy'::public.photo_material),
    COALESCE(finishing_code, ''),
    COALESCE(tarpaulin_material_id, '00000000-0000-0000-0000-000000000000'::uuid),
    COALESCE(tarpaulin_addon_code, ''),
    consumption_basis
  )
  WHERE is_active = true;

Required Indexes
CREATE INDEX inventory_usage_rules_service_idx
  ON public.inventory_usage_rules(service_code, is_active);

CREATE INDEX inventory_usage_rules_item_idx
  ON public.inventory_usage_rules(inventory_item_id, is_active);


                                                                                SwiftPress | Clean Consolidated Revision | Page 33
~~~

## Version 3.2 PDF Page 34

~~~text
SwiftPress Final Physical Database Schema Design v3.2


Table 40 - inventory_transactions
Append-only inventory ledger.

Column                          Type                                  Null  Default
id                              bigint generated always as identity   No    -
branch_id                       uuid                                  No    -
inventory_item_id               uuid                                  No    -
order_id                        uuid                                  Yes   NULL
release_record_id               bigint                                Yes   NULL
transaction_type                inventory_transaction_type            No    -
quantity_delta                  numeric(14,4)                         No    -
quantity_before                 numeric(14,4)                         No    -
quantity_after                  numeric(14,4)                         No    -
performed_by                    uuid                                  Yes   NULL
idempotency_key                 text                                  No    -
reason                          text                                  Yes   NULL
metadata                        jsonb                                 No    '{}'::jsonb
created_at                      timestamptz                           No    now()

Foreign Keys - all use ON DELETE RESTRICT
  - branch_id -> branches.id
  - inventory_item_id -> inventory_items.id
  - order_id -> orders.id
  - release_record_id -> release_records.id
  - performed_by -> profiles.id

Constraints
  - UNIQUE(idempotency_key)
  - quantity_delta <> 0
  - quantity_before >= 0
  - quantity_after >= 0
  - quantity_after = quantity_before + quantity_delta

Transaction-type rules
  - automatic_deduction: quantity_delta < 0; order_id and release_record_id required.
  - manual_restock: quantity_delta > 0; performed_by required.
  - manual_adjustment: performed_by required; quantity_delta may be positive or negative.
  - Branch, order, and release record must match.

Required Indexes
  CREATE INDEX inventory_transactions_branch_created_idx
    ON public.inventory_transactions(branch_id, created_at DESC);
  CREATE INDEX inventory_transactions_item_created_idx
    ON public.inventory_transactions(inventory_item_id, created_at DESC);
  CREATE INDEX inventory_transactions_order_idx
    ON public.inventory_transactions(order_id);


11. IMMUTABLE AND APPEND-ONLY RECORDS
Table / record                         Required behavior
order_status_history                   Fully append-only
file_page_analyses                     Immutable after submission lock
submission_cost_items                  Immutable after submission lock
orders                                 Identity, owner, branch, service, amount, and snapshots immutable
payments                               Terminal payment states immutable
queue_entries                          Changed only through queue functions
order_estimates                        Changed only through estimate functions
claim_tokens                           Existing generation may only be invalidated
release_records                        Fully append-only
notifications                          Only read_at may change
inventory_transactions                 Fully append-only
order_files                            File identity immutable; processing and retention fields may change
submission_tarpaulin_details           Immutable after Proceed
submission_tarpaulin_addons            Immutable after Proceed

Required generic functions include prevent_update_delete(), prevent_locked_submission_mutation(),
prevent_order_snapshot_mutation(), and prevent_terminal_payment_mutation().


12. REQUIRED PUBLIC-SAFE AND REPORTING VIEWS
Anonymous and ordinary public users must not receive direct access to base configuration tables. RLS controls rows, not
individual columns. Safe public views expose only approved fields.
Required views include:

public_active_branches
  - id
  - name
  - address
- Filters:
- is_active = true

public_shop_branding
  - shop_name
  - tagline
  - logo_bucket
  - logo_object_path
  - show_pricing
  - currency_code

public_service_catalog
  - code
                                                                                SwiftPress | Clean Consolidated Revision | Page 34
~~~

## Version 3.2 PDF Page 35

~~~text
SwiftPress Final Physical Database Schema Design v3.2


       -   display_name
       -   allows_registered_orders
       -   allows_walk_in_orders
       -   maximum_files
       -   maximum_file_size_bytes
       -   allowed_extensions
       -   allowed_mime_types
       -   sort_order

-    Filters:
-    is_active = true
public_document_price_catalog Displays active document rates and coverage labels.
public_photo_price_catalog Displays active Photo Print and Photo Studio menu prices.
public_finishing_price_catalog Displays active finishing rates.
    public_tarpaulin_catalog
    Displays:
       - Active sizes
       - Active materials
       - Active fixed rates
       - Active add-ons
       - Safe production-window information
    Base configuration tables must not be granted directly to anon.


12.1 REPORTING LAYER VIEWS SwiftPress reporting does not use permanent reporting tables.
All reports must be generated through read-only database views derived from authoritative transactional tables.

Reporting views
-    Do not store duplicate transactional data.
-    Do not replace operational tables.
-    Do not modify records.
-    Maintain a single source of truth.
-    Must follow existing Row Level Security rules.
The reporting layer does not increase the approved application table count.
Required Reporting Views vw_daily_sales
Purpose: Provides daily revenue summaries.

Source Tables
-    payments
-    orders
-    branches

Provides
-    Successful payment count
-    Total collected revenue
-    Revenue by branch
-    Payment method summary
vw_service_performance
Purpose: Measures service demand and operational performance.

Source Tables
-    services
-    orders
-    payments
-    order_status_history

Includes
-    B&W Printing
-    Colored Printing
-    Book Binding



                                                                               SwiftPress | Clean Consolidated Revision | Page 35
~~~

## Version 3.2 PDF Page 36

~~~text
SwiftPress Final Physical Database Schema Design v3.2


-   Photo Printing
-   Tarpaulin Printing

Provides
-   Total orders
-   Completed orders
-   Revenue contribution
-   Processing performance
vw_branch_performance
Purpose: Provides branch-level operational comparison.

Source Tables
-   branches
-   orders
-   payments
-   inventory_transactions

Access
Super Admin only.
vw_inventory_status
Purpose: Displays current inventory condition.

Source Tables
-   inventory_items
-   branch_inventory

Provides
-   Current quantity
-   Minimum stock threshold
-   Stock availability status
vw_inventory_movement
Purpose: Tracks inventory increases and deductions.

Source Tables
-   inventory_transactions
-   inventory_items
-   branches

Provides
-   Restocking
-   Automatic deduction
-   Manual adjustment history
vw_tarpaulin_production
Purpose: Provides separate Tarpaulin Printing production monitoring.

Tarpaulin Printing requires separate reporting because
-   Production takes 2-5 days.
-   It uses a production window instead of the standard queue.
-   It must not affect the ETC of standard services.

Source Tables
-   orders
-   submission_tarpaulin_details
-   order_status_history
-   order_estimates



                                                                       SwiftPress | Clean Consolidated Revision | Page 36
~~~

## Version 3.2 PDF Page 37

~~~text
SwiftPress Final Physical Database Schema Design v3.2


Provides
-    Tarpaulin order status
-    Dimensions
-    Material
-    Add-ons
-    Expected production completion
vw_queue_performance
Purpose: Measures standard queue efficiency.

Source Tables
-    queue_entries
-    orders
-    order_estimates

Important Rule
Tarpaulin Printing is excluded from Standard Queue calculations.

Tarpaulin performance is measured separately through
vw_tarpaulin_production

Security Rules

Reporting views must follow

Super Admin
-    Can access all branches and consolidated reports.

Branch Admin
-    Can access only assigned branch records.

Customer
-    Cannot access administrative reporting views.


13. REQUIRED DATABASE FUNCTIONS
    All protected functions must:
        - Use SECURITY DEFINER only when required.
        - Be owned by a dedicated non-login role.
        - Set an explicit safe search_path.
        - Revoke default execution from PUBLIC.
        - Receive only the privileges needed.
        - Never trust frontend totals or state values.


13.1 Authorization Helpers - current_profile_id() - current_user_role() - current_branch_id()
- is_super_admin() - is_branch_admin_for(branch_id) - can_access_branch(branch_id)

13.2 Maintenance Helpers - set_updated_at() - generate_order_reference()
-    initialize_branch_inventory()
-    initialize_new_inventory_item_for_branches()

13.3 Branch and Staff Management - create_branch_with_admin(...) -
activate_branch(branch_id) - deactivate_branch(branch_id) - replace_branch_admin(...) -
set_branch_queue_pause(branch_id, paused)
activate_branch() refuses activation unless exactly one active Branch Admin exists.




                                                                              SwiftPress | Clean Consolidated Revision | Page 37
~~~

## Version 3.2 PDF Page 38

~~~text
SwiftPress Final Physical Database Schema Design v3.2


13.4 Submission and Costing - validate_submission_configuration(submission_id) -
validate_coverage_tier_ranges(service_code) - calculate_submission_cost(submission_id) -
proceed_submission(submission_id) - lock_branch_on_first_file() -
validate_service_file_limit() - validate_tarpaulin_configuration(submission_id) -
calculate_tarpaulin_addon_units(submission_id)
  calculate_submission_cost() must:
      - Read current active rates
      - Recalculate from trusted database records
      - Replace unlocked cost items
      - Mark provisional configuration use
      - Produce authoritative totals
      - Reject unsupported or incomplete configurations


13.5 Guest Functions - create_guest_session(branch_id) -
validate_guest_access_token(session_id, token) - anchor_guest_session(session_id) -
terminate_expired_guest_sessions() - sanitize_guest_session(session_id, reason)

13.6 Payment and Order Functions - create_pending_walk_in_order(submission_id) -
confirm_registered_payment(...) - confirm_walk_in_payment(...)

13.7 Queue and Estimate Functions - enqueue_confirmed_order(order_id) -
start_next_order(order_id) - normalize_queue_positions(branch_id, queue_lane) -
recalculate_standard_estimates(branch_id) - recalculate_tarpaulin_estimate(order_id)
Tarpaulin duration must never enter Standard calculations.

13.8 Claiming and Release - mark_order_ready(order_id) - generate_claim_token(order_id) -
regenerate_claim_token(order_id) - get_active_claim_token(order_id) -
verify_claim_token(order_id, token) - release_order(order_id, token, verification_method)

13.9 Inventory - calculate_inventory_usage(order_id) -
apply_release_inventory_deductions(order_id, release_record_id) - restock_inventory(...) -
adjust_inventory(...)
All stock-changing functions use row locks and idempotency keys.

13.10 Retention - schedule_file_retention(order_id) - cleanup_due_files()
There is no automatic release-record purge function.


14. REQUIRED TRIGGERS
Trigger                     Purpose
set_updated_at Maintains updated_at
validate_profile_role_branch Enforces profile role/branch rules
validate_branch_pause_actor Verifies pause/resume actor
validate_service_contract Enforces service-specific rules
validate_coverage_range Prevents overlapping coverage ranges
validate_photo_option Enforces package/loose/studio behavior
validate_photo_rate Verifies material/category relationship



                                                                   SwiftPress | Clean Consolidated Revision | Page 38
~~~

## Version 3.2 PDF Page 39

~~~text
SwiftPress Final Physical Database Schema Design v3.2


validate_document_rate Verifies service/tier relationship
validate_tarpaulin_size Verifies normalized dimensions
validate_tarpaulin_rate Verifies active size/material
validate_submission_owner_and_service Enforces ownership and eligibility
lock_submission_branch_after_first_file Locks branch after first upload
validate_service_file_limit Enforces max files and size
validate_finishing_selection Enforces finishing rules
validate_tarpaulin_details Enforces Tarpaulin configuration
validate_tarpaulin_addon Enforces add-on exclusivity and units
prevent_locked_submission_mutation Protects locked data
prevent_order_snapshot_mutation Protects historical order data
prevent_direct_order_status_update Requires workflow functions
prevent_terminal_payment_mutation Protects terminal payment rows
prevent_direct_queue_mutation Requires queue functions
prevent_direct_estimate_mutation Requires estimate functions
validate_claim_token_state Enforces active/invalidated states
prevent_append_only_mutation Protects audit ledgers
initialize_branch_inventory Creates stock rows for a new branch
     initialize_item_for_branches                  Creates stock rows for a new inventory
                                                   item
    Direct table privileges, function ownership, and RLS are the primary security boundary.
    A user-settable transaction flag must not be the only mechanism that identifies a trusted
    operation.



15. ROW LEVEL SECURITY REQUIREMENTS
RLS must be enabled on all 40 application tables.

15.1 Anonymous Users Anonymous users receive: - No direct access to base tables - Read access
only to approved public-safe views - Guest access only through token-validating protected
functions

15.2 Registered Customers Customers may read their own: - profiles - order_submissions -
order_files - submission_finishing_items - submission_tarpaulin_details -
submission_tarpaulin_addons - file_analyses - file_page_analyses - submission_cost_items -
orders - payments - order_estimates - notifications - push_subscriptions
    Customers cannot directly:
       - Create finalized orders
       - Mark payments successful
       - Set queue positions
       - Change order status

-    Create claim tokens
-    Read token hashes
-    Deduct inventory




                                                                            SwiftPress | Clean Consolidated Revision | Page 39
~~~

## Version 3.2 PDF Page 40

~~~text
SwiftPress Final Physical Database Schema Design v3.2


15.3 Guest Customers Guest access occurs only through SECURITY DEFINER functions that
validate: - Session ID - Presented token - Token hash - Session status - Expiration - Branch -
Submission or order ownership No broad anonymous table policy is permitted.

15.4 Branch Admin A Branch Admin may access only records belonging to the assigned branch.
The effective rule is: - record.branch_id = current_branch_id()
A Branch Admin cannot modify global configuration. Workflow writes occur through protected functions.

15.5 Super Admin The Super Admin may: - Read all branches - Read all branch-scoped
operational records - Manage global configuration - Manage branches and staff - Restock and
adjust inventory - Run protected workflow functions

15.6 Protected Tables Direct application INSERT, UPDATE, and DELETE must be denied for: -
order_status_history - submission_cost_items - queue_entries - order_estimates -
claim_tokens - release_records
-        inventory_transactions


16. FOREIGN-KEY DELETE POLICY
-        The default historical policy is:
-        ON DELETE RESTRICT
        SwiftPress normally deactivates records instead of deleting them.
        Use RESTRICT for:
           - Branches
           - Profiles
           - Services
           - Pricing records
           - Orders
           - Payments
           - Files
           - Status history
           - Queue records
           - Estimates
           - Claim tokens
           - Release records
           - Inventory transactions
        Temporary draft cleanup must be performed by an approved cleanup function in the correct
        dependency order rather than broad cascade deletion.



17. DEPENDENCY-SAFE TABLE CREATION ORDER
The authoritative dependency-safe creation order is:
    Position                                                       Application table

    1                                                              branches

    2                                                              profiles

    3                                                              shop_settings

    4                                                              services

    5                                                              coverage_tiers

    6                                                              photo_print_options




                                                                                    SwiftPress | Clean Consolidated Revision | Page 40
~~~

## Version 3.2 PDF Page 41

~~~text
SwiftPress Final Physical Database Schema Design v3.2


 Position                                               Application table

 7                                                      finishing_options

 8                                                      inventory_items

 9                                                      document_print_rates

 10                                                     book_binding_rates

 11                                                     photo_print_rates

 12                                                     finishing_rates

 13                                                     tarpaulin_settings

 14                                                     tarpaulin_sizes

 15                                                     tarpaulin_materials

 16                                                     tarpaulin_rates

 17                                                     tarpaulin_addon_options

 18                                                     tarpaulin_addon_rates

 19                                                     etc_baselines

 20                                                     guest_sessions

 21                                                     order_submissions

 22                                                     orders

 23                                                     order_files

 24                                                     submission_finishing_items

 25                                                     submission_tarpaulin_details

 26                                                     submission_tarpaulin_addons

 27                                                     file_analyses

 28                                                     file_page_analyses

 29                                                     submission_cost_items

 30                                                     payments

 31                                                     queue_entries

 32                                                     order_estimates

 33                                                     order_status_history

 34                                                     claim_tokens




                                                                          SwiftPress | Clean Consolidated Revision | Page 41
~~~

## Version 3.2 PDF Page 42

~~~text
SwiftPress Final Physical Database Schema Design v3.2


 Position   Application table
 35         release_records
 36         notifications
 37         push_subscriptions
 38         branch_inventory
 39         inventory_usage_rules
 40         inventory_transactions


18. MIGRATION PLAN AND CURRENT IMPLEMENTATION STATE
18.1 Completed Structural Migrations
 No.  Migration                                                   Scope
 1    20260724124422_extensions.sql                               pgcrypto extension
 2    20260727103139_create_enum_types.sql                        27 base enum types
 3    20260727184706_add_tarpaulin_enum_support.sql               Tarpaulin and related enum support
 4    20260728190402_create_foundational_identity_tables.sql      branches, profiles, shop_settings
 5    20260728214641_create_services_and_standard_pricing.sql     services and Standard configuration/rates
 6    20260729120001_create_tarpaulin_configuration.sql           Tarpaulin configuration and etc_baselines
 7    20260729165453_create_sessions_and_submissions.sql          guest_sessions and order_submissions
 8    20260729210435_create_orders.sql                            orders
 9    20260730092146_create_order_files.sql                       order_files
 10   20260730151919_create_submission_finishing_items.sql        submission_finishing_items
 11   20260730174215_create_submission_tarpaulin_details.sql      submission_tarpaulin_details
 12   20260731131408_create_submission_tarpaulin_addons.sql       submission_tarpaulin_addons
 13   20260731170934_create_file_analyses.sql                     file_analyses
 14   20260731194609_create_file_page_analyses.sql                file_page_analyses
 15   20260731221510_create_submission_cost_items.sql             submission_cost_items
 16   20260731231801_create_payments.sql                          payments
 17   20260801192556_create_queue_entries.sql                     queue_entries
 18   20260802132445_create_order_estimates.sql                   order_estimates
 19   20260802150543_create_order_status_history.sql              order_status_history
 20   20260803064151_create_claim_tokens.sql                      claim_tokens
 21   20260803155000_create_release_records.sql                   release_records
 22   20260803183000_create_notifications.sql                     notifications
 23   20260803193800_create_push_subscriptions.sql                push_subscriptions
 24   20260803215500_create_branch_inventory.sql                  branch_inventory

All completed structural migrations are immutable.

                                                                                SwiftPress | Clean Consolidated Revision | Page 42
~~~

## Version 3.2 PDF Page 43

~~~text
SwiftPress Final Physical Database Schema Design v3.2


18.2 Current Verified State
Metric                                      Verified value
Completed migration files                   24
Implemented application tables              38 of 40
Permanent database tests                    21
Passing permanent assertions                1,266
Latest implementation commit                99a92c4797a37ab7eec07b1a5929a0d123bba579
Latest documentation commit                 bac8c11da757f8353518675772046fee7db56b7b
Next dependency-safe table                  inventory_usage_rules
Remote Supabase deployment                  Not performed

18.3 Remaining Dependency-Safe Work
1. Create inventory_usage_rules using the corrected immutable active-selector index in this Version 3.2 contract.
2. Create inventory_transactions.
3. Implement maintenance helpers and protected workflow functions.
4. Implement selector validation, lifecycle, immutability, append-only, and direct-write-protection triggers.
5. Create public-safe and reporting views.
6. Enable RLS and create policies.
7. Insert approved seed and provisional configuration data.
8. Generate database types after schema stabilization.
9. Deploy remotely only after explicit approval.

18.4 Durable Test Governance
  - Permanent tests verify stable object contracts and required named objects.
  - Permanent tests must not freeze temporary table counts, test-file counts, empty-table state, disabled RLS, or the permanent
    absence of future approved indexes, triggers, functions, or policies.
  - Fixture data must be isolated, conflict-safe, explicitly validated, and rolled back.
  - User-defined triggers may be disabled only inside the test transaction when necessary to keep structural tests durable;
    PostgreSQL internal foreign-key triggers remain active.
  - Tests for inventory_usage_rules may verify the corrected active uniqueness contract, but must not encode an invented
    selector-family truth table before the protected validation phase is approved.


19. FINAL DATABASE CONTRACT
This Version 3.2 document is the single clean consolidated physical database contract for SwiftPress. It fully replaces Version
3.1 and all earlier physical-schema text.
  - The architecture contains exactly 40 application tables, excluding auth.users.
  - Completed migrations are immutable.
  - The canonical project source is the Git-tracked Markdown file; the PDF is a generated local archival rendering.

                                                                                SwiftPress | Clean Consolidated Revision | Page 43
~~~

## Version 3.2 PDF Page 44

~~~text
SwiftPress Final Physical Database Schema Design v3.2


  - Current implemented structures follow their committed migrations.
  - Unimplemented structures must follow this Version 3.2 design and the Final Consolidated System Specification Version 3.1.
  - The inventory_usage_rules active-selector unique index must use the corrected immutable typed-enum/null-flag definition in
    Section 10; enum-to-text casts are superseded and must not be implemented.
  - Service-selector family compatibility and irrelevant-selector null enforcement remain mandatory. They must be implemented
    through protected validation functions and triggers because the approved design does not define a complete row-local truth
    table and CHECK constraints cannot inspect parent configuration tables.
  - Cross-table business rules must be enforced through protected functions and triggers where row-local constraints are
    insufficient.
  - Payment success, totals, queue positions, order statuses, estimates, claim-token validity, and inventory deductions must
    never be trusted to the frontend.
  - Historical and audit records must follow the approved immutable or append-only rules.
  - RLS, policies, safe function ownership, explicit safe search_path, restricted execution, and direct-write protection remain
    mandatory before production deployment.
  - The archived PDF must be regenerated whenever the canonical Git-tracked Markdown changes; divergent copies must not be
    treated as separate authorities.


                                                                              SwiftPress | Clean Consolidated Revision | Page 44
~~~
