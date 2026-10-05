# SwiftPress Final Consolidated System Specification v3.1

> **Status:** Git-tracked implementation companion to the Version 3.1 source PDF. The PDF remains authoritative for the historical Version 3.1 baseline. Explicit approved post-v3.1 amendments recorded in this Markdown supersede conflicting Version 3.1 statements for current SwiftPress implementation and verification.
>
> **Source PDF filename:** `SwiftPress_Final_Consolidated_System_Specification_v3.1.pdf`
>
> **Internal title/version:** Version 3.1
>
> **Filename/version mismatch:** None detected.
>
> **Conversion method and reliability:** Extracted from the PDF text layer with page layout preserved. No OCR was used. Running headers, footers, page numbers, line wrapping, table-cell wrapping, bullet glyphs, and source numbering are retained. Where the PDF visually wraps a logical identifier across lines, this companion preserves that source-page wrap rather than silently joining or correcting it. Consult the PDF for authoritative visual interpretation.

---

## Current Approved Post-v3.1 Implementation Amendments

## V5 Physical Ink, Defaults, ETC and Customer Analysis — October 4, 2026

**IMPLEMENTED LOCALLY — AWAITING ARCHITECTURE/HUMAN REVIEW.** Approved baseline:
`database-architecture` at `cb13bbc79537db27da95adc820c26fe24aaa530a`.
The additive migration is `20261004120000_v5_physical_ink_etc_defaults_correction.sql`;
permanent Test 197 covers V5. Exactly 40 public base tables remain. This amendment
supersedes the October 3 physical coverage-divided-by-five model and Photo ETC.
It does not change historical Version 3.1 text, immutable V4 migrations, analyzer
algorithms/identities, customer pricing, or the Standard queue fairness policy.
No Git closure, hosted migration, deployment, or production acceptance is claimed.

### Provenance and reasoning

| Category | Meaning and V5 basis |
| --- | --- |
| A — Epson reference fact | The reviewed Epson Philippines **L3210** source supplies 003-family context: approximately 4,500 Black pages and 7,500 composite color yield, with ISO/content/settings/use caveats. It is not an L3250 product-page citation. |
| B — Derived arithmetic | Human/JCM's 65 mL shop basis divided by 4,500 gives approximately 0.0144 mL; divided by 7,500 gives approximately 0.0087 mL. These references anchor provisional estimates, not exact measured channel usage. |
| C — SwiftPress provisional assumption | Four physical tiers, equal ACTUAL_COLOR CMYK allocation, Book allocation, Photo estimates, Tarpaulin estimates and operational ETC are Human-approved V5 defaults pending shop measurement. |
| D — Human/JCM physical fact | Standard shop Bottle capacity is 65 mL. The pooled low-stock threshold reference is 65 mL per channel. Openings are separately counted; capacity never fabricates stock. |

The 90-second Photo/4R anchor is a Human-approved provisional operational reference;
this package does not invent an Epson declaration or source citation for it.
Tarpaulin 0.1750 mL/channel/square foot and Photo mL/piece are engineering estimates,
not Epson-declared consumption. The composite color yield does not declare a real
25/25/25/25 printer-channel split.

### Physical page ink defaults

| Physical tier | Existing page coverage | B&W Black mL/page | ACTUAL_COLOR total mL/page | ACTUAL_COLOR mL per K/C/M/Y channel |
| --- | --- | ---: | ---: | ---: |
| Minimum | 0.00–25.00% | 0.0144 | 0.0348 | 0.0087 |
| Quarter Page | over 25.00–50.00% | 0.0288 | 0.0696 | 0.0174 |
| Half Page | over 50.00–75.00% | 0.0432 | 0.1044 | 0.0261 |
| Whole Page | over 75.00–100.00% | 0.0576 | 0.1392 | 0.0348 |

Choose a fixed physical tier per nonblank page, then multiply by copies. The
1×/2×/3×/4× escalation is SwiftPress policy. Genuine blank pages consume zero ink.
B&W uses existing `black_coverage_pct` to choose its physical tier. Colored
MONOCHROME uses that B&W tier and Black only. ACTUAL_COLOR and compatibility
SCANNED pages use existing `colored_coverage_pct` and equal estimated K/C/M/Y.
Whole-page grayscale `black_coverage_pct` is not exact K usage for ACTUAL_COLOR.
`colored_pricing_coverage_pct` and its existing pricing boundaries are unchanged.

### Book, Photo and Tarpaulin ink

Book Binding consumes locked production pages × copies × **0.0288 total mL/page**:
Black **0.0144** (50%), Cyan/Magenta/Yellow **0.0048 each** (one sixth each).
Printing/binding pricing stays unchanged.

| Photo produced physical size | Each K/C/M/Y channel mL/piece | Total CMYK mL/piece |
| --- | ---: | ---: |
| 1×1 | 0.0021 | 0.0084 |
| 2×2 | 0.0083 | 0.0332 |
| Passport 35×45 mm | 0.0051 | 0.0204 |
| Cute 2×3 | 0.0125 | 0.0500 |
| Wallet 2.5×3.5 | 0.0182 | 0.0728 |
| 3R | 0.0365 | 0.1460 |
| 4R | 0.0500 | 0.2000 |
| 5R | 0.0729 | 0.2916 |
| 8R | 0.1667 | 0.6668 |

Photo stays outside AFA. Packages consume locked component counts; Combination
remains two 2×2 plus six 1×1 pieces per set, with no separate Combination ink SKU.
Existing Photo paper A4-equivalent coefficients remain: package 1×1 **0.0796**,
2×2 **0.2000**, Passport **0.1389**, Combination **0.1682**, Cute **0.0834**,
Wallet **0.1112**, 3R **0.2500**, 4R/5R **0.5000**, 8R **1.0000**.
Tests retain a 0.6000 paper deduction and 99.4000 from 100.0000.

Tarpaulin uses its separate pool: **0.1750 mL per square foot per K/C/M/Y channel**,
**0.7000 total**, multiplied by locked printed area and order quantity. Its
historical aggregate allowance is never split or converted into physical channels.

### Materialized defaults, custom estimates and pooled stock

Blank consumption estimates mean use the system provisional default; invalid
nonblank values reject. Saving/cutover materializes numbers into existing rule
JSON, with `source=system_default`, `default_version=1`, `provisional=true`, or
`source=custom`. Photo records provenance per size/channel. V5 ledger metadata
records the effective model/provenance. Runtime never dynamically substitutes a
later default for already materialized numeric values.

Migration preserves sensible V4 custom values; invalid/nonfinite/nonpositive,
unrepresentable or physically oversized values fall back to the V5 default.
Validation uses trustworthy configured physical container capacity. The largest
mapped tier must fit its channel's container; Book checks its allocated channel
amounts and Photo/Tarpaulin check each consumption-unit estimate. Missing trusted
capacity uses defaults when migrating legacy data. B&W/equal-color legacy custom
baselines become the Minimum reference with fixed 1×/2×/3×/4× tiers. Valid explicit
Book, Photo and Tarpaulin estimates remain custom. Stocks, thresholds, valid
containers, physical openings, historical ledger rows and locked snapshots remain.

Standard Black/Cyan/Magenta/Yellow share one **pooled branch mL balance** across
B&W, Colored, Book and Photo. Three 65 mL bottles mean 195 mL pooled stock, including
ink in use. Thresholds compare pooled remaining mL, never one installed/open bottle.
Package metadata supports conversion, restock and reporting; no individual-container
tracking is introduced. For a shop-confirmed SC-S7130 800 mL Pack, the reference
package/pooled threshold is 800 mL; this repository contains no independently
confirmed shop package capacity, so Tarpaulin container inputs remain explicit.
No Tarpaulin capacity, opening balance or historical conversion is manufactured.

Inactive physical pools retain legacy authority until explicit atomic four-channel
cutover with counted openings for every branch; zero must be explicit. Positive
openings use existing System ledger rules. Expected-state maintenance and the
shared/exclusive physical-ink advisory lock remain. Human whole-selected-unit
conversion stays exact; automatic ink is quantized once per item/order to four decimals.

### One authoritative operational ETC path

| Service | Setup/manual component | Print component |
| --- | --- | --- |
| B&W | 60 seconds/order | 6 seconds/printed page/copy |
| Colored | 60 seconds/order | 12 seconds/printed page/copy |
| Book Binding | Existing setup/binding labor, initially 900 seconds, plus existing finishing labor | 12 seconds/locked production page/copy |
| Tarpaulin | Existing approval anchoring, separate lane, pause and add-on window behavior | 86,400-second minimum and maximum production window |

| Photo production option | Print seconds |
| --- | ---: |
| Each 1×1, 2×2, Passport or Combination package set | 90 |
| Cute loose piece | 45 |
| Wallet loose piece | 45 |
| 3R loose piece | 60 |
| 4R loose piece | 90 |
| 5R loose piece | 120 |
| 8R loose piece | 180 |

Package ETC is **420 seconds/order preparation + existing selected add-on seconds
+ 90 × sets**; included physical pieces do not multiply grouped print time.
Existing add-ons retain **240 seconds each once per order**. One set without
add-ons is 510 seconds, two sets 600. Loose Photo has no package preparation.

Photo option JSON (`per_set_seconds`/`per_piece_seconds`, `preparation_seconds`)
is the single editable runtime authority. Global Configuration > Photo Details
exposes protected expected-state ETC editing in V5. Generic Photo preparation and
per-piece ETC baselines are retired as history. Both Registered and Guest costing
read the same option configuration and lock `etc_seconds`; duration continues to
read the locked value. Existing locked submissions/orders are not recalculated.

### Customer presentation and compatibility

Registered and Guest B&W combine technical columns into **Page Content**:
`[actual tier] content — [pricing coverage]% detected`; blank is
`Blank — no content detected`. Actual visual-only tiers remain visible. Visual
Content and Logo remain separate with unchanged surcharge semantics.

Colored combines analysis/coverage into **Color on Page**:
`[actual current pricing tier] color — [pricing coverage]% detected`, without a
redundant “Color color” label. MONOCHROME reads `Black & white only — no color detected`;
BLANK reads `Blank — no color detected`. Pricing stays a separate column.
Both paths explain that detected color coverage is used for pricing.

Deploy the compatible application first, then the additive database migration.
The version-1 physical configuration response additively signals
`physical_model_version=5` and canonical defaults. Without that signal, V4 controls
remain; V5 blank/default and Photo ETC editing stay gated. Only PGRST202/42883
missing-function responses mean unavailable; malformed present responses and
other errors fail closed. No new customer-facing physical-ink snapshot fields,
base tables, browser table grants or service-role authority are introduced.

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
`deaf16bb6540a006b674ba02c45d3dbdd934e240` found that Confirmed Orders
were paginated by `created_at` before effective Standard Queue # projection.
It also found a correctly projected Queue #1 Start failed inside the protected
mutation path with SQLSTATE `23505` on
`queue_active_branch_lane_position_uidx` during active same-lane normalization.
Protected selection independently chose the same order, and Standard capacity
was 3 with 0 in use. The failed transaction rolled back, leaving the order
Confirmed. A direct SQL Editor diagnostic call to protected
`public.swiftpress_order_duration_seconds(uuid)` returned SQLSTATE `42501`,
`permission denied for function swiftpress_order_duration_seconds`, because
that diagnostic execution context lacked direct `EXECUTE` authority. This was
diagnostic context only. The actual Branch Admin Start Processing failure was
SQLSTATE `23505`, `duplicate key value violates unique constraint
queue_active_branch_lane_position_uidx`, inside
`public.swiftpress_start_next_standard_order(uuid,text)` during active Standard
same-lane queue-position normalization; rollback preserved the target order as
Confirmed. The helper remains protected.

Confirmed Branch Admin lists now use the protected effective Standard schedule
for database ordering and pagination. Tarpaulin retains its independent lane
and persisted position. The protected Start engine renumbers only remaining
active Standard positions in ascending order. No manual priority control or
production preemption is introduced. Human local verification passed Tests 188
(87/87), 187 (37/37), 153 (64/64), and 159 (53/53), plus TypeScript,
production build, and `git diff --check`. Neither corrected function has a
database-lint finding; overall lint remains nonzero only for the unrelated
`public.release_registered_customer_file_analysis_attempt`
`pg_catalog.greatest(...)` baseline finding. Independent source, security, and
eight-path scope review found no defect. The verifier's build and database
execution was blocked by its environment; the Human Technical Lead completed
those checks successfully and considers verification complete. This prior
correction is integrated into `database-architecture`; its migration is hosted,
and Vercel production is READY on `cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7`.
Renewed production QA found the Order Detail projection follow-up above.

### Human-Approved Standard Queue Clarification — September 29, 2026

Standard Queue contains B&W Print, Colored Print, Book Binding, and Photo
Print. Walk-in orders have non-preemptive priority and are automatically
directed to the top of the queue. After five consecutive Walk-in orders, one
waiting online/Registered order is selected next. A Branch Admin may start
only the next eligible order. Queue positions are system-controlled; manual
priority overrides are prohibited.

New Walk-ins never overtake earlier Walk-ins. Walk-ins remain FIFO among
themselves, and Registered orders remain FIFO among themselves. The effective
staff-visible queue sequence is derived by the protected backend, including
the five-Walk-in Registered turn. After that Registered turn, Walk-in priority
resumes. An order already Processing is never preempted. Tarpaulin remains in
its separate lane. The historical Version 3.1 transcription below is unchanged.

The Version 3.1 source PDF and the reproduced Version 3.1 page body below remain
the historical clean functional baseline.

This Git-tracked amendment section records explicit Human Technical Lead
decisions and completed implementation contracts approved after the Version 3.1
baseline.

For current SwiftPress implementation, verification, onboarding, maintenance,
and future module development:

1. An explicit amendment in this section supersedes any conflicting Version 3.1
   baseline statement.
2. The historical Version 3.1 body must not be interpreted as a second current
   authority when an amendment explicitly replaces its behavior.
3. Historical words such as "current", "next", "not implemented", "provisional",
   migration counts, test counts, deployment states, and handoff checkpoints
   inside the reproduced Version 3.1 body refer to the August 3, 2026 baseline
   unless a current amendment says otherwise.
4. Current module-completion state, exact Git checkpoints, migration state,
   deployment state, and verification totals must be read from
   `docs/development-progress.md` and current repository evidence.
5. Applied migrations remain immutable implementation history.
6. A later implementation must reuse completed shared architecture rather than
   recreating or redesigning it merely because the historical Version 3.1 body
   predates that architecture.
7. When an actual unexplained conflict remains after applying this amendment
   layer and current repository evidence, implementation must stop and the
   conflict must be escalated to the Human Technical Lead.

The amendments below therefore form the current functional overlay on top of
the historical Version 3.1 baseline.

### Current Technology and Deployment Architecture Amendment — September 5, 2026

The historical Version 3.1 Technology Stack remains useful as the original
functional baseline, but the current implemented/deployment architecture is
more specific.

Current approved application baseline:

- Next.js App Router:
  version `16.2.10`
- React:
  version `19.2.4`
- TypeScript:
  strict mode
- Tailwind CSS:
  version `4`
- Authentication:
  Supabase Authentication
- Database:
  Supabase PostgreSQL
- File Storage:
  Supabase private Storage
- Live application status:
  Supabase Realtime where applicable
- Automated File Analysis / validation services:
  Python and FastAPI
- Web application deployment:
  Vercel
- External Python compute:
  Microsoft Azure

The authoritative deployment split is:

#### Vercel

Vercel hosts the SwiftPress Next.js web application.

Vercel remains responsible for the web/application deployment boundary.

#### Supabase

Supabase remains authoritative for:

- Authentication;
- PostgreSQL application data;
- private Storage;
- durable AFA work-state persistence; and
- approved Realtime behavior.

Supabase must not be replaced by the external compute platform.

#### Microsoft Azure

Microsoft Azure is the approved external compute platform for SwiftPress
Python/FastAPI validator and analyzer workloads.

Azure is a compute extension to the SwiftPress architecture.

It is not a replacement for:

- Vercel;
- Supabase Authentication;
- Supabase PostgreSQL; or
- Supabase private Storage.

Oracle Cloud Infrastructure, Render, Hostinger, or another compute platform
must not replace the approved Azure architecture without an explicit later
Human Technical Lead decision.

External analyzer workers consume durable Supabase/PostgreSQL AFA work state.

They must not become the authoritative source for:

- customer identity;
- payment state;
- final totals;
- order status;
- queue state;
- claim validity;
- release evidence;
- inventory state; or
- durable job ownership outside the approved database worker contract.

Current server-only application configuration includes protected endpoint and
shared-secret environment variables for validator/analyzer communication.

Secret values must never appear in source code, browser code, documentation,
logs, or customer-visible responses.

The approved analyzer workload lanes remain:

- `interactive`
- `general`

Independent worker `0 → N → 0` autoscaling remains a separate infrastructure
follow-up.

That infrastructure work must not redesign the frozen B&W V8 or Colored V5
analysis contracts.

### Cross-Service and Closed-Service Functional Amendments — September 5, 2026

The following approved contracts supersede conflicting historical Version 3.1
statements for current implementation.

#### Current Registered-Customer Service Completion Boundary

The completed and frozen Registered-Customer service verticals are:

1. Book Binding
2. B&W Print
3. Colored Print
4. Photo Print

Their accepted service-specific pricing, analysis where applicable,
configuration, production-artifact behavior, authoritative costing, Proceed
locking, payment finalization, queue integration, ETC, customer order
visibility, production lifecycle, claim/release behavior, inventory behavior,
and accepted security boundaries must be reused rather than independently
redesigned.

A completed service contract may be reopened only for a concrete verified
regression or an explicitly approved bounded architecture change.

The remaining Registered-Customer orderable service vertical is:

`tarpaulin_printing`

The following remain separate incomplete or deferred system scope:

- Guest/Walk-in Customer
- complete Branch Admin application/module
- Super Admin
- consolidated reporting
- final system-wide QA
- final security acceptance
- final accessibility acceptance
- final production/acceptance closure

Completion of four Registered-Customer service verticals does not mean the
entire SwiftPress system is complete.

---

#### Shared Canonical Production-Artifact Contract

The August 26, 2026 canonical-production-artifact correction supersedes any
Version 3.1 interpretation that treats a generated DOCX PDF as preview-only or
keeps the original DOCX as the production/printing source after successful
conversion.

The shared canonical document pipeline applies to:

- Book Binding
- B&W Print
- Colored Print

For DOCX:

`original DOCX`
→ private source/provenance

`validated LibreOffice-generated PDF`
→ canonical production artifact

For direct PDF:

`uploaded PDF`
→ canonical production artifact

The permanent production invariant is:

`customer preview`
=
`AFA input where applicable`
=
`canonical page count`
=
`applicable pricing / ETC / inventory production basis`
=
`Proceed-locked production artifact`
=
`Customer Order Details artifact`
=
`Branch Admin Secure File Viewer artifact`
=
`printed production artifact`

The original DOCX remains privately retained only as source/provenance according
to the applicable retention policy.

After successful canonical conversion, the original DOCX is not the production
or printing file.

Proceed locks the canonical artifact identity/fingerprint.

Historical locked, paid, or Completed records must not be silently regenerated
or rewritten when the canonical implementation changes.

Post-lock artifact substitution must fail closed.

Future Tarpaulin DOCX handling must reuse the same canonical conversion and
production-artifact architecture where applicable, while Tarpaulin remains
outside AFA.

Photo Print remains outside the DOCX/PDF canonical-document pipeline because
its approved source formats are JPG/JPEG/PNG and its validated original image
is its production artifact.

For DOCX customer uploads, the exact warning remains:

`DOCX layout may change during conversion. Review the PDF preview before proceeding. For exact layout, upload a PDF.`

The warning is not shown for a direct PDF.

---

#### Secure Canonical PDF Viewer Contract

Canonical production PDFs remain in private Storage and are resolved through an
authenticated and authorized server-side boundary.

Registered Customer:

- may view only authorized own canonical files;
- may view the canonical PDF during mutable Analysis/Review before Proceed;
- may view the same retained canonical PDF from Order Details;
- may use the expanded viewer; and
- may download that customer's own canonical production PDF.

Branch Admin:

- may view only canonical files for authorized orders in the assigned branch;
- may use the embedded viewer;
- may use the expanded viewer;
- may print the canonical production PDF;
- is not provided a SwiftPress Download control; and
- is not provided SwiftPress Save or Save As controls.

The operating system or browser print dialog may independently expose a
"Save to PDF" printer destination. That is outside the SwiftPress application
Download-control requirement.

The viewer must not require:

- a public customer-file URL;
- a permanent signed customer-file URL;
- browser authority over private Storage bucket/object paths; or
- browser exposure of a Supabase service-role credential.

For a DOCX-origin production file, the customer/staff display filename uses the
original safe filename with `.pdf` as the production extension.

Internal architecture terminology such as `canonical` must not be used as the
customer- or staff-facing filename.

---

### B&W Print V8 Amendment

The current approved B&W analyzer is:

`bw-printable-visual-v8`

The locked B&W pricing/production snapshot is:

version `4`

This contract supersedes the historical Version 3.1 B&W model that treated
"With logo or graphic" as one ordinary page-price category.

#### B&W Blank Rule

A genuine blank source page:

- remains represented in source page numbering;
- remains represented in AFA results;
- is labeled exactly `BLANK`;
- has customer price PHP 0.00;
- receives no ordinary visual surcharge;
- receives no logo surcharge;
- consumes no production paper;
- consumes no toner;
- consumes no page-attributable finishing;
- contributes no per-page production ETC; and
- is skipped from printable physical production.

Source page count and printable production page count are therefore distinct.

An all-blank B&W submission contains no printable production content and cannot
Proceed.

#### B&W Nonblank Base Rates

For a nonblank page, customer base pricing is determined from the approved
commercial-coverage value:

| Commercial coverage | Base price per page |
|---|---:|
| 0.00–25.00% | PHP 1.50 |
| 25.01–50.00% | PHP 3.00 |
| 50.01–75.00% | PHP 4.00 |
| 75.01–100.00% | PHP 5.00 |

A nonblank page whose displayed percentage rounds to 0.00% remains a nonblank
Minimum/base page.

#### Ordinary Visual Surcharge

For an eligible mixed text-and-ordinary-visual page:

| Ordinary non-logo visual union | Additional surcharge |
|---|---:|
| 0.00–8.57% | PHP 0.00 |
| 8.58–13.29% | PHP 1.00 |
| 13.30–19.95% | PHP 2.00 |
| 19.96–100.00% | PHP 3.00 |

The ordinary visual amount is a surcharge only.

It is not a replacement page price.

#### B&W Composition Rules

- Text-only page:
  normal commercial-coverage base price.

- Mixed text + ordinary visual:
  text/base price + applicable ordinary visual surcharge.

- Visual-only page or page without qualifying text:
  visual union determines the normal base tier;
  no separate ordinary visual surcharge is added.

- Mixed text + confirmed logo:
  text/base price + PHP 2.00 confirmed-logo surcharge once for the page.

- Confirmed logo region:
  excluded from ordinary visual union before ordinary visual-surcharge
  evaluation.

- Mixed text + confirmed logo + other ordinary visual:
  text/base price
  + PHP 2.00 confirmed-logo surcharge
  + applicable ordinary non-logo visual surcharge.

- Visual-only confirmed logo:
  the logo participates in the visual-only base union;
  there is no separate PHP 2.00 logo surcharge and no separate ordinary visual
  surcharge.

Bold text contributes naturally to coverage and does not receive a separate
surcharge or multiplier.

The approved vector-visual contract preserves the V8 clipped/spatial-union
behavior, minimum treatment for qualifying hairlines, and exclusion of
invisible/white/nonprinting malformed artifacts according to the frozen
analyzer contract.

#### B&W Pricing Versus Physical Inventory Coverage

SwiftPress preserves separate purposes for B&W coverage:

- commercial coverage:
  customer pricing;
- `black_coverage_pct`:
  physical black-toner/ink inventory consumption.

Physical inventory must not derive toner consumption from a customer pricing
tier alone.

#### B&W Post-Cost Authority

After the immutable B&W V8 pricing/production snapshot is locked, downstream
behavior uses the trusted snapshot for already-snapshotted production facts.

This applies to the accepted B&W paths for:

- payment output guards;
- PayMongo finalization;
- authoritative order creation;
- ETC;
- Standard Queue production counts;
- release production counts;
- paper consumption;
- toner consumption; and
- applicable lamination consumption.

Later downstream B&W operations must not reconstruct those already-locked
production facts from mutable/raw AFA data.

---

### Colored Print V5 Amendment

The current approved Colored analyzer is:

`colored-printable-color-v5`

This contract supersedes the historical Version 3.1 two-tier
Minimum-versus-Whole model and the historical provisional 50% boundary.

#### Colored Page Classification

A source page is treated as one of the approved production/pricing families:

- `BLANK`
- `MONOCHROME`
- actual color

BLANK:

- customer price PHP 0.00;
- skipped from printable production;
- consumes no page-attributable paper/ink;
- contributes no per-page production ETC.

An all-blank Colored submission cannot Proceed.

MONOCHROME:

- represents a black/grayscale-only printable page inside a Colored order;
- customer-facing pricing family is:
  `Monochrome — B&W Pricing`;
- the page follows the compatible B&W commercial pricing path rather than an
  actual-color tier.

Actual-color pages use the approved Colored V5 customer coverage tiers:

| Colored pricing coverage | Price per page |
|---|---:|
| >0.00–17.29% | PHP 5.00 |
| 17.30–26.73% | PHP 8.00 |
| 26.74–40.97% | PHP 10.00 |
| 40.98–100.00% | PHP 15.00 |

Customer tier classification uses two-decimal coverage.

There is no independent logo, graphic, image, or scanned-content customer
surcharge in Colored Print.

Such content is represented through the approved V5 printable-color coverage
contract.

#### Colored Coverage Rules

The frozen Colored V5 analysis contract includes:

- whole-page denominator;
- exclusion of `#FFFFFF`;
- the approved near-black text exclusion;
- gray/chromatic text handling under the V5 contract;
- raster black content contributing to physical black coverage;
- no exclusion of otherwise printable raster content merely because OCR text
  is invisible; and
- two-decimal customer pricing coverage.

#### Colored Paper and Stock Contract

Approved Standard Bond selections:

- Short
- A4
- Long

Approved C2S sizes:

- A4
- A5

Approved C2S stock variants:

- C2S Glossy 120 gsm
- C2S Glossy 150 gsm
- C2S Matte 150 gsm

The current approved Colored page rate is coverage-based.

C2S selection does not add an independent customer premium surcharge under the
current frozen pricing contract.

#### Colored ETC

The accepted Colored ETC contract includes:

- Standard setup:
  60 seconds per order;
- printable page/copy:
  6 seconds;
- true blank:
  0 page-production seconds;
- Staple:
  30 seconds per applicable order;
- Folder:
  30 seconds per applicable order; and
- Lamination:
  180 seconds per selected printable piece.

#### Colored Pricing Versus Physical Inventory Coverage

SwiftPress distinguishes:

- `colored_pricing_coverage_pct`:
  customer Colored pricing classification;
- `colored_coverage_pct`:
  physical colored-ink consumption evidence; and
- `black_coverage_pct`:
  physical black-ink/toner consumption evidence.

Inventory consumption must use the physical coverage fields.

`colored_pricing_coverage_pct` must not be treated as a physical ink-consumption
measurement.

---

### Historical Registered-Order Branch Amendment

A Registered Customer's currently selected branch is a preference/context for
new ordering work.

Once an order is finalized:

- the order's persisted `branch_id` is the permanent historical branch of that
  order;
- changing the customer's currently selected branch does not rewrite the
  historical order branch;
- changing the current selected branch does not hide an otherwise authorized
  historical customer order;
- customer historical-order visibility remains ownership-based; and
- Branch Admin authorization remains restricted by the order's persisted branch
  and the administrator's assigned branch.

Historical order branch identity must not be rewritten merely because a
customer changes branch for a later order.

---

### Narrow Registered-Customer Pre-Proceed Cancellation Amendment

The historical Version 3.1 blanket statement that customer cancellation is not
supported is superseded only by the following narrow Registered-Customer
pre-Proceed lifecycle.

The approved cancellation applies to active Registered-Customer draft
submissions for the implemented document-service family where the protected
cancellation contract is available.

The current bounded contract covers:

- B&W Print
- Colored Print
- Book Binding

The narrow cancellation:

- is allowed only before Proceed;
- requires the configuration to remain unlocked;
- occurs before successful payment/final order creation;
- retires the active pre-order workflow through protected operations;
- reuses the existing submission lifecycle value `expired`;
- does not introduce an `order_status = cancelled`;
- does not cancel a successful payment;
- does not cancel a finalized order;
- does not authorize Branch Admin administrative cancellation; and
- does not authorize Super Admin administrative cancellation.

The narrow pre-Proceed cancellation contract must not automatically be extended
to Photo Print, Tarpaulin Printing, Guest/Walk-in, or a finalized order without
a separately approved contract.

After Proceed/payment/finalized order creation, customer cancellation remains
outside the currently approved lifecycle.

Administrative order cancellation also remains outside the approved lifecycle.

---

### Durable Automated File Analysis Work Amendment

AFA continues to apply only to:

- B&W Print
- Colored Print
- Book Binding

AFA does not apply to:

- Photo Print
- Tarpaulin Printing

The current AFA lifecycle remains:

- queued
- processing
- completed
- failed

No fabricated `not_required` analysis state is used.

`file_analyses` also serves as the durable persisted work-state authority for
AFA.

The current worker architecture supports:

- durable queued work;
- worker ownership;
- processing leases;
- lease expiration;
- lease renewal;
- bounded attempt/retry state;
- stale-work recovery;
- protected success/failure completion;
- idempotent recovery after ambiguous execution outcomes; and
- workload separation between `interactive` and `general` analyzer lanes.

The application must not treat an in-memory HTTP request queue as the
authoritative durable analysis queue.

Supabase/PostgreSQL remains the durable AFA work-state authority.

External analyzer workers execute the analysis work through protected backend
boundaries.

The analyzer worker lanes still have a separate infrastructure follow-up for
independent:

`0 → N → 0`

autoscaling.

That infrastructure follow-up does not reopen the frozen B&W or Colored
analysis algorithms.

---

### Current Handoff Interpretation of the Historical Version 3.1 Body

For current onboarding and implementation, the following historical Version 3.1
statements are explicitly superseded where they conflict with the amendments
above:

- the old B&W "With logo or graphic" pricing model;
- the old B&W page-category interpretation superseded by V8;
- the old Colored Short/Long/A4 Minimum-versus-Whole pricing model;
- the old provisional Colored 50% boundary;
- the statement that Colored Print is a future consumer of the shared canonical
  DOCX/PDF architecture;
- any statement treating generated DOCX PDF as preview-only;
- any statement treating the original DOCX as the production/printing source
  after successful canonical conversion;
- the blanket statement that all customer cancellation is unsupported;
- any old handoff state reporting fewer than 40 implemented application tables;
- the historical Migration 19 / 33-of-40 handoff checkpoint;
- any old statement that Book Binding, B&W Print, Colored Print, or Photo Print
  remains an unfinished Registered-Customer vertical.

The historical Version 3.1 body remains useful for original functional scope and
historical comparison, but current implementation must apply this amendment
layer first.

### Registered-Customer Photo Print Amendment — September 5, 2026

#### Service Model

Photo Print remains one top-level orderable service:

`photo_print`

It contains two non-mixable internal modes:

1. Package
2. Loose Photo Print

Photo Studio remains display-only and is never orderable.

#### Source File Contract

Each Photo submission accepts exactly one customer source image.

Accepted formats:

- JPG
- JPEG
- PNG

Maximum files:

`1`

Photo Print is validation-only.

Photo Print does not use:

- AFA
- DOCX conversion
- canonical document PDF processing
- document page-count analysis
- B&W/Colored coverage analysis

#### Setup Workflow

Photo selection, Package/Loose selection, upload, and configuration are handled
within the Photo-specific setup flow.

Photo Print does not use the document-service:

`Upload → Analysis → Configuration`

sequence.

When a customer switches Package ↔ Loose after upload:

- retain the uploaded source photo
- clear incompatible configuration
- require the new mode's required configuration

#### Package Definitions and Pricing

1×1:

- 7 × 1×1 pieces per complete set
- PHP 30 per set

2×2:

- 4 × 2×2 pieces per complete set
- PHP 50 per set

Passport:

- 5 passport pieces per complete set
- PHP 50 per set

Combination:

- 2 × 2×2 pieces
- 6 × 1×1 pieces
- 8 total pieces per complete set
- PHP 60 per set

Package quantity means complete sets.

All Package orders use:

`Matte Photo Paper`

White Background is:

- required
- included
- not customer-selectable
- no surcharge

#### Package Add-Ons

With Name:

`+PHP 10`

Formal Attire:

`+PHP 20`

Toga:

`+PHP 70`

Each selected add-on is charged once per order/photo, not once per set.

With Name is independent.

Formal Attire and Toga are mutually exclusive.

Valid:

- With Name
- Formal Attire
- Toga
- With Name + Formal Attire
- With Name + Toga

Invalid:

- Formal Attire + Toga
- With Name + Formal Attire + Toga

When With Name is selected, a nonblank exact Name to Display is required.

The customer-entered Name to Display is preserved as entered.

#### Approved Photo Dimensions

- Cute — 2 × 3 in
- Wallet — 2.5 × 3.5 in
- Passport — approximately 1.4 × 1.8 in / 35 × 45 mm / 3.5 × 4.5 cm
- 1×1 — 1 × 1 in
- 2×2 — 2 × 2 in
- 3R — 3.5 × 5 in
- 4R — 4 × 6 in
- 5R — 5 × 7 in
- 8R — 8 × 10 in

#### Loose Photo Print Rates

| Size | Glossy | Matte |
|---|---:|---:|
| Cute | PHP 4 | PHP 5 |
| Wallet | PHP 5 | PHP 7 |
| 3R | PHP 8 | PHP 10 |
| 4R | PHP 10 | PHP 12 |
| 5R | PHP 15 | PHP 18 |
| 8R | PHP 50 | PHP 70 |

Exactly one Photo material is selected for Loose Photo Print.

Loose quantity represents identical physical copies/pieces.

#### ETC

Package ETC:

`420 seconds + (240 seconds × valid selected add-on count) + (45 seconds × physical produced pieces)`

Loose ETC:

`45 seconds × physical pieces`

Generic document finishing controls do not apply to Photo Print.

#### Review and Proceed

Photo Print uses a Photo-specific read-only Review.

Photo Review does not display:

- AFA
- document coverage
- canonical document page-count semantics

Proceed locks:

- selected Photo mode
- source-file identity
- authoritative configuration
- quantity
- authoritative pricing

#### Payment

Photo Print reuses the established Registered-Customer PayMongo architecture.

Browser return is not proof of payment.

Signed PayMongo webhook/finalization remains payment authority.

#### Queue and Production

Photo Print uses the Standard Queue.

Branch Admin production instructions identify the exact locked Photo
configuration.

Branch Admin may securely retrieve the private original customer photo.

Permanent/public original-photo URLs are prohibited.

Photo completion does not itself schedule deletion of the original source
photo.

### Superseded Version 3.1 Photo Statements

For current implementation, the September 5, 2026 amendment supersedes
conflicting Version 3.1 Photo statements including:

- provisional Package material = Glossy
- old Package variant pricing that combines Name, White Background, Formal
  Attire, or Toga into alternative final Package prices
- any interpretation allowing Formal Attire and Toga simultaneously
- any Photo maximum-files value greater than one
- generic document finishing applied to Photo Print
- any workflow that sends Photo Print through AFA
- any interpretation that the generic Registered-Customer file-retention
  baseline authorizes Photo completion itself to schedule or delete the
  original customer photo; Photo completion does not itself schedule or delete
  that original, and broader Photo original-file retention remains separate
  later retention work

### Registered-Customer Tarpaulin Printing Amendment — September 7, 2026

This amendment supersedes conflicting historical Version 3.1 Tarpaulin
statements for current SwiftPress implementation.

#### Current Registered-Customer Completion Boundary

Registered-Customer customer-side service development is complete across all
five approved orderable services:

1. Book Binding
2. B&W Print
3. Colored Print
4. Photo Print
5. Tarpaulin Printing

Book Binding, B&W Print, Colored Print, and Photo Print remain frozen for their
accepted Registered-Customer scopes.

Tarpaulin Printing is:

`FUNCTIONALLY IMPLEMENTED, HOSTED, AND CUSTOMER-QA ACCEPTED — BRANCH ADMIN HUMAN QA DEFERRED TO COLLECTIVE BRANCH ADMIN MODULE QA`

Tarpaulin must not yet be described as fully frozen or fully
production-accepted until its deferred Branch Admin Human Browser QA passes.

The remaining incomplete functional modules include:

- Guest/Walk-in
- complete Branch Admin
- Super Admin

Completion of Registered-Customer customer-side service development does not
mean the complete SwiftPress system is finished.

---

#### Tarpaulin Eligibility and Processing Model

Service code:

`tarpaulin_printing`

Tarpaulin Printing is:

- orderable
- globally configurable
- Registered-Customer-only
- unavailable to Guest/Walk-in
- validation-only
- outside AFA
- assigned to the Tarpaulin queue lane
- estimated using `production_window`

No `file_analyses` row is created for Tarpaulin.

---

#### Tarpaulin File Contract

Accepted formats:

- PDF
- DOCX
- PNG
- JPG
- JPEG

Maximum files:

`1`

Maximum file size:

`100 MiB`

Printable-content requirement:

exactly one printable design/page.

Multi-page PDF:

rejected.

DOCX whose generated canonical PDF contains more than one page:

rejected.

Text-only content is allowed.

A file is not invalid merely because it contains only text.

---

#### Tarpaulin Canonical Production Artifact

Tarpaulin extends the shared canonical production-artifact architecture while
remaining outside AFA.

Original customer bytes remain private immutable provenance.

Direct PDF:

validated uploaded PDF
→ canonical production artifact.

PNG/JPG/JPEG:

validated uploaded image
→ canonical production artifact.

For direct PDF/images:

canonical SHA equals the trusted validated file SHA.

DOCX:

private immutable original DOCX
→ LibreOffice conversion
→ generated PDF
→ customer reviews generated PDF
→ generated PDF becomes canonical production artifact.

Proceed locks the exact canonical production artifact.

The browser must not receive canonical-write authority.

The customer-facing DOCX warning remains:

`DOCX layout may change during conversion. Review the PDF preview before proceeding. For exact layout, upload a PDF.`

---

#### Tarpaulin Dimensions

Measurement unit:

`ft`

Minimum dimensions:

`1 × 1 ft`

Maximum normalized supported dimensions:

`10 × 25 ft`

Dimension increment:

`1 ft`

Minimum billable area:

`1 square foot`

Maximum quantity:

`10`

Recommended resolution:

`150 DPI`

Production-day basis:

`calendar_days`

The normalized short-side × long-side pair is used as the pricing identity.

The customer's selected width × height orientation is preserved separately.

Only active configured sizes may be ordered.

---

#### Supported Fixed Sizes

Current active size set:

1. 1×1
2. 2×3
3. 2×4
4. 2×5
5. 3×4
6. 3×5
7. 3×6
8. 4×6
9. 4×8
10. 5×8
11. 5×10
12. 6×10
13. 6×12
14. 6×15
15. 6×20
16. 6×25
17. 8×10
18. 8×20
19. 10×10
20. 10×20
21. 10×25

Current active size count:

`21`

No missing size may be produced through price interpolation.

---

#### Materials

Current active materials:

- 10 oz Economy Vinyl
- 13 oz Standard Scrim Vinyl
- 15 oz Heavy-Duty Vinyl

Current default:

`13 oz Standard Scrim Vinyl`

18 oz material is not part of the current approved scope.

---

#### Fixed Size-and-Material Pricing

Tarpaulin pricing uses explicit stored fixed size/material rate records.

Current active rate count:

`63`

No runtime material-percentage multiplier is authoritative.

No missing size/material rate may be interpolated.

Current fixed rates:

| Size | 10 oz | 13 oz | 15 oz |
|---|---:|---:|---:|
| 1×1 | PHP 150 | PHP 170 | PHP 190 |
| 2×3 | PHP 150 | PHP 170 | PHP 190 |
| 2×4 | PHP 180 | PHP 210 | PHP 230 |
| 2×5 | PHP 210 | PHP 240 | PHP 270 |
| 3×4 | PHP 250 | PHP 290 | PHP 320 |
| 3×5 | PHP 290 | PHP 330 | PHP 370 |
| 3×6 | PHP 340 | PHP 390 | PHP 430 |
| 4×6 | PHP 440 | PHP 510 | PHP 560 |
| 4×8 | PHP 570 | PHP 660 | PHP 720 |
| 5×8 | PHP 690 | PHP 790 | PHP 880 |
| 5×10 | PHP 850 | PHP 980 | PHP 1,080 |
| 6×10 | PHP 1,010 | PHP 1,160 | PHP 1,280 |
| 6×12 | PHP 1,210 | PHP 1,390 | PHP 1,540 |
| 6×15 | PHP 1,490 | PHP 1,710 | PHP 1,890 |
| 6×20 | PHP 1,970 | PHP 2,270 | PHP 2,500 |
| 6×25 | PHP 2,450 | PHP 2,820 | PHP 3,110 |
| 8×10 | PHP 1,330 | PHP 1,530 | PHP 1,690 |
| 8×20 | PHP 2,610 | PHP 3,000 | PHP 3,310 |
| 10×10 | PHP 1,650 | PHP 1,900 | PHP 2,100 |
| 10×20 | PHP 3,250 | PHP 3,740 | PHP 4,130 |
| 10×25 | PHP 4,050 | PHP 4,660 | PHP 5,140 |

---

#### Quantity

Quantity must be a positive whole number.

Minimum:

`1`

Maximum:

`10`

Every quantity represents an identical physical copy of the same:

- design
- dimensions
- orientation
- material
- add-ons

Different designs, sizes, or materials require separate orders.

No automatic bulk discount is applied.

---

#### Eyelets

Four Corner Eyelets:

- active
- default
- included in base
- PHP 0 customer charge
- four physically installed per Tarpaulin

Perimeter Eyelets:

- optional
- approximately every 2 linear feet

Perimeter:

`2 × (width + height)`

Installed eyelets per Tarpaulin:

`max(4, ceil(perimeter / 2))`

Chargeable eyelets per Tarpaulin:

`max(installed eyelets - 4, 0)`

Customer charge:

`chargeable eyelets × quantity × PHP 5`

All physically installed eyelets consume inventory.

Custom eyelet placement is not supported.

---

#### Hemming

Default:

No Hemming.

Optional:

All-Side Hemming.

Customer charge:

`PHP 10 per linear foot`

Charge basis:

`2 × (width + height) × quantity × PHP 10`

Pole pockets are not supported.

Custom folding is not supported.

---

#### Layout / Design

Layout / Design charge:

`PHP 300`

Charging basis:

once per submission.

The charge does not multiply by quantity.

Approved workflow:

1. Registered Customer completes configuration.
2. Customer pays first.
3. Order becomes Confirmed.
4. Authorized Branch Admin prepares a protected revised artwork.
5. Customer reviews the exact revision.
6. Customer explicitly approves the exact revision version and SHA.
7. Approved revision becomes the production canonical artifact.
8. Production may begin.

Start Processing remains blocked until exact customer approval exists.

Staff revision formats:

- PDF
- PNG
- JPEG

DOCX is not an approved staff revision format.

The original customer artifact remains immutable provenance.

---

#### Production Window

Print-ready:

expected completion is 1 calendar day from successful payment / Confirmed
baseline.

Layout / Design before customer approval:

estimate is unavailable.

Customer-facing reason:

`Awaiting customer approval of revised artwork`

After exact Layout / Design approval:

earliest readiness:

approval + 1 calendar day.

latest readiness:

approval + 2 calendar days.

Tarpaulin production windows are isolated from Standard Queue ETC.

Tarpaulin orders do not delay Standard ETC.

Tarpaulin jobs are not automatically treated as sequential multi-day blocks.

Queue Pause may make a Tarpaulin estimate unavailable without merging the
Tarpaulin lane into the Standard lane.

Rush service is not implemented.

---

#### Inventory

Current Tarpaulin inventory tracks:

- 10 oz Economy Vinyl — square foot
- 13 oz Standard Scrim Vinyl — square foot
- 15 oz Heavy-Duty Vinyl — square foot
- Tarpaulin Eyelets / Grommets — piece
- Banner Hem Tape — linear foot
- Large-Format Eco-Solvent Ink Allowance — milliliter

Vinyl:

printed square-foot area.

Eyelets:

all physically installed eyelets.

Hem tape:

hemmed perimeter.

Current ink allowance:

`1.0 milliliter per printed square foot`

Layout / Design:

no physical inventory consumption.

Current implementation does not create separate Cyan, Magenta, Yellow, and
Black Tarpaulin ink inventory items.

Current implementation does not track Tarpaulin washers or packaging materials.

Roll conversion remains excluded until actual roll dimensions and an approved
conversion contract are available.

---

#### Payment and Order Finalization

Registered-Customer Tarpaulin reuses the existing trusted PayMongo online GCash
architecture.

Browser return is not payment authority.

Signed PayMongo webhook/finalization remains authoritative.

Successful finalization creates the authoritative Registered-Customer order and
Tarpaulin queue/estimate state through protected backend/database operations.

Tarpaulin cannot use the Guest/Walk-in Cash or counter-GCash payment path.

---

#### Customer and Staff Artwork Access

Customer Order Details may securely display the authorized Tarpaulin production
artwork.

Private Storage remains authoritative.

No permanent public customer artwork URL is permitted.

Layout / Design staff revision viewing remains protected by exact order,
branch, version, and SHA authority.

---

#### Customer-Facing Internal Configuration Language

Database rows may retain internal provisional/configuration metadata required
by the implementation.

Customer UI must not expose internal phrases such as:

- provisional for development
- provisional for defense
- development / defense fixed price

Customer-facing UI presents the configured service, selections, rates, and
production expectations without exposing internal project-development labels.

---

#### Existing Artwork-Modification Exclusions

The existing Version 3.1 Tarpaulin exclusions remain applicable:

SwiftPress does not automatically:

- redesign customer artwork
- remove backgrounds
- intelligently resize content
- create customer artwork
- correct spelling
- modify customer content

---

#### Superseded Version 3.1 Tarpaulin Statements

For current implementation, this September 7, 2026 amendment supersedes
conflicting historical Version 3.1 statements including:

- maximum Tarpaulin dimensions of only 6×25 ft
- an initial active size set containing only 1×1 and 6×25
- `10 oz Standard` as the default material
- `13 oz Heavy-Duty`
- `15 oz Blackout`
- runtime or seed-derived 15% / 30% material-premium interpretation
- DOCX conversion treated as preview-only
- print-ready production of 2–5 days
- Layout / Design production of 3–7 days
- Tarpaulin ETC examples based on the old 2–5 / 3–7 day windows
- sequential five-day-block wording
- old broad CMYK/washers/packaging inventory suggestions where they conflict
  with the implemented six-item inventory contract
- any current-state statement that Tarpaulin Printing remains an unfinished
  Registered-Customer service vertical

## Source PDF Page 1

~~~text
SwiftPress Final Consolidated System Specification v3.1



                                                   SWIFTPRESS

   FINAL CONSOLIDATED SYSTEM SPECIFICATION
                                             Clean Consolidated Revision


        Version                        3.1

        Document Status                Final Consolidated Functional Specification

        System Type                    Single-Shop, Multi-Branch Progressive Web Application

        Currency                       Philippine Peso (PHP)

        Revision Date                  August 3, 2026

        Supersedes                     Version 3.0 and all earlier functional-specification text



         This is a clean consolidated source of truth. Approved revisions are integrated directly, and superseded
                                       statements are omitted rather than appended.




                                                                                   SwiftPress | Clean Consolidated Revision | Page 1
~~~

## Source PDF Page 2

~~~text
SwiftPress Final Consolidated System Specification v3.1



Contents
 Section                                                  Title

 1                                                        Document Control And Authority

 2                                                        System Overview

 3                                                        Problem Addressed By Swiftpress

 4                                                        Technology Stack

 5                                                        User Types And Access Control

 6                                                        Branch Selection And Locking

 7                                                        Service Catalog And Availability

 8                                                        Order Types And Order Creation

 9                                                        Complete System-Wide Order Workflow

 10                                                       Secure File Upload And Validation

 11                                                       Automated File Analysis

 12                                                       Automated Cost Computation

 13                                                       Read-Only Confirmation And Configuration Locking

 14                                                       Complete Service Pricing

 15                                                       Tarpaulin Printing Specification

 16                                                       Payment And Final Order Creation

 17                                                       Order Status Lifecycle

 18                                                       Standard And Tarpaulin Queue Management

 19                                                       Estimated Time Of Completion

 20                                                       Branch Queue Pause

 21                                                       Order Tracking And Notifications

 22                                                       Claim Token And Secure Release

 23                                                       Private File Storage And Retention

 24                                                       Guest-Session Lifecycle

 25                                                       Suggestive Job Batching

 26                                                       Inventory Management



                                                                         SwiftPress | Clean Consolidated Revision | Page 2
~~~

## Source PDF Page 3

~~~text
SwiftPress Final Consolidated System Specification v3.1


 Section                                                  Title

 27                                                       Reporting And Exports

 28                                                       Configuration And Provisional Values

 29                                                       Customer And Administrative Experience

 30                                                       Security And Data Integrity

 31                                                       Required Atomic Operations

 32                                                       Final Application Database Architecture Summary

 33                                                       Explicitly Excluded Features

 34                                                       Development Handoff Governance

 35                                                       Final Acceptance Statement




                                                                         SwiftPress | Clean Consolidated Revision | Page 3
~~~

## Source PDF Page 4

~~~text
SwiftPress Final Consolidated System Specification v3.1



1. DOCUMENT CONTROL AND AUTHORITY
1.1 Purpose
This document defines the complete approved functional behavior of SwiftPress for clients, evaluators, developers, testers,
administrators, and future contributors. It integrates the approved functional scope and all approved clarifications recorded
through Migration 19.
      Defines what SwiftPress is and the operational problems it addresses.
      Defines registered, walk-in, Branch Admin, and Super Admin behavior.
      Defines file, submission, payment, order, queue, estimate, claiming, inventory, notification, and reporting workflows.
      Defines Automated File Analysis, Automated Cost Computation, Standard-service behavior, and Tarpaulin-specific
       behavior.
      Distinguishes fixed, configurable, provisional, deferred, and explicitly excluded requirements.

1.2 Consolidation Status
Version 3.1 fully replaces Version 3.0 and all earlier functional-specification versions. It does not append an older baseline.
Every superseded statement has been removed or rewritten into the current approved rule.

1.3 Related Authoritative Documents
1.     Final Consolidated System Specification Version 3.1 - functional behavior and business rules.
2.     Final Physical Database Schema Design Version 3.1 - PostgreSQL structures and database controls.
3.     SwiftPress Development Progress Report dated August 3, 2026 - verified implementation state and next task.
4.     Committed Supabase migrations and repository code - authoritative for already implemented objects.

1.4 Conflict Resolution and Migration Immutability
5.     Committed migrations govern database objects already implemented.
6.     The Final Physical Database Schema Design governs database structures not yet implemented.
7.     This specification governs system behavior and business requirements.
8.     The Development Progress Report governs current implementation status.
A committed migration is immutable. Any later correction must be introduced through a new timestamped migration. No
completed migration may be silently edited.

1.5 Approved Consolidated Clarifications
    Area                                                             Current approved rule

    ETC basis                                                       Use controlled calculation_basis text values: per_page, per_piece,
                                                                    per_order, per_selected_piece, production_window.

    Photo Print ETC                                                 45 seconds per produced piece, represented with calculation_basis
                                                                    = per_piece.

    AFA ownership                                                   AFA applies only to B&W Print, Colored Print, and Book Binding. Its
                                                                    lifecycle state exists only in file_analyses.status.

    Non-AFA files                                                   Photo Print and Tarpaulin files use validation only and do not receive
                                                                    file_analyses rows.

    Estimate pairing                                                Standard uses queue_based; Tarpaulin uses production_window.
                                                                    Trusted functions validate the pairing against order and service data.

    Pending walk-in expiry                                          The current approved contract does not yet define a dedicated
                                                                    expired/cancelled order state or expiration timestamp. This remains
                                                                    an explicit unresolved decision.

    Security layering                                               Structural tables and indexes are implemented first; protected
                                                                    functions, lifecycle/protection triggers, views, RLS, policies, and




                                                                                      SwiftPress | Clean Consolidated Revision | Page 4
~~~

## Source PDF Page 5

~~~text
SwiftPress Final Consolidated System Specification v3.1


    Area                                                           Current approved rule

                                                                   approved seed data follow dependency-safe phases.

    Durable tests                                                  Permanent tests verify stable contracts without freezing temporary
                                                                   counts, empty-state assumptions, disabled RLS, or absence of
                                                                   future approved security objects.




2. SYSTEM OVERVIEW
SwiftPress is a cloud-based Progressive Web Application that manages printing-service transactions from file submission until
order release.
One SwiftPress deployment belongs to one printing business. The business may operate multiple physical branches under the
same system.

Customers may submit orders through
      A verified registered-customer account
      A temporary walk-in interface opened by scanning a branch QR code

SwiftPress supports the complete workflow
Customer Access → Branch and Service Selection
       → File Upload → File Validation → Automated File Analysis, when applicable → Automated Cost Computation
        → Customer Review → Configuration and Cost Locking → Payment → Order Creation or Confirmation →
           Queueing → Production → Order Tracking → Secure Claiming → Inventory Deduction → Reporting
The system is not only an online submission form. It connects customer ordering, branch operations, payment control,
document analysis, cost calculation, production scheduling, file security, inventory accountability, and reporting in one
coordinated platform.


3. PROBLEM ADDRESSED BY SWIFTPRESS
Traditional printing transactions often require staff to manually
      Open and inspect every document
      Count document pages
      Identify logos, graphics, and colored content
      Determine the correct page price
      Ask customers repeatedly about copies, paper size, materials, and finishing
      Calculate order totals
      Organize paid jobs manually
      Estimate waiting and completion times
      Verify customers when releasing orders
      Record material consumption
      Prepare operational and financial reports

These activities may create
      Inconsistent pricing
      Calculation mistakes
      Long counter transactions
      Unclear queue order
      Unfair job prioritization
      Weak customer-file security
      Missing inventory records
      Incomplete audit trails
      Inaccurate reports




                                                                                     SwiftPress | Clean Consolidated Revision | Page 5
~~~

## Source PDF Page 6

~~~text
SwiftPress Final Consolidated System Specification v3.1


SwiftPress automates repeatable tasks while preserving authorized administrative control over payments, production, inventory,
and release.


4. TECHNOLOGY STACK
System Area              Approved Technology
Web application Next.js App Router
User interface React
Application language TypeScript

Authentication            Supabase Authentication
Database Supabase PostgreSQL
File storage Supabase private Storage
Live status updates Supabase Realtime
Automated File Analysis Python and FastAPI
Web deployment Vercel
    Local database                  Supabase CLI and Docker
    development                     Desktop

Supabase Authentication owns account credentials, email verification, password recovery, and authenticated sessions.
Application-specific profile and authorization information is stored separately in SwiftPress database tables.


5. USER TYPES AND ACCESS CONTROL
5.1 Registered Customer A Registered Customer has a verified SwiftPress account.
A Registered Customer can
   Sign up and verify an account
   Sign in securely
   Select an active branch
   Select any service allowed for registered ordering
   Upload supported files
   Review file validation and AFA results
   Configure an order
   View an automatically calculated cost
   Pay through online GCash
   Track order status
   Receive in-app and Web Push notifications
   View the claim QR Code and PIN
   View previous orders
   Manage approved profile information
A finalized registered order does not exist before successful online payment.
This prevents unpaid online submissions from entering the production queue.

5.2 Guest or Walk-in Customer A Guest Customer does not have a permanent SwiftPress account.
The Guest Customer accesses SwiftPress by scanning a QR code displayed at a physical branch.

A Guest Customer can
   Start a temporary branch-linked session
   Select an eligible walk-in service
   Upload supported files
   Configure an order
   View Automated Cost Computation results
   Create a Pending walk-in order

                                                                                SwiftPress | Clean Consolidated Revision | Page 6
~~~

## Source PDF Page 7

~~~text
SwiftPress Final Consolidated System Specification v3.1


   Pay using Cash or counter GCash
   Track the order through the temporary interface
   View the claim QR Code or PIN
   Claim the order after payment and production are completed
Tarpaulin Printing is not available to Guest Customers.

5.3 Branch Admin Each active branch must have exactly one active Branch Admin.
A Branch Admin can
     ● Access the assigned branch only
     ● View Pending, Confirmed, Processing, Ready for Claiming, and Completed branch
        orders
     ● Confirm Cash and counter GCash payments
     ● View the Standard and Tarpaulin queue lanes
     ● Start the next eligible order in the appropriate lane
     ● View authorized customer files securely
     ● Mark completed production as Ready for Claiming
     ● Verify claim QR Codes and PINs
     ● Release Ready for Claiming orders
     ● Manage branch inventory
     ● View branch inventory transactions
     ● View release records
     ● Generate branch reports


A Branch Admin cannot
   Access another branch
   Switch to another branch
   Modify global rates
   Modify global service configuration
   Create or deactivate staff accounts
   Access consolidated all-branch reports
Branch Admin assignment is stored directly through the profile’s branch reference. No separate Branch Admin assignment table
is used.

5.4 Super Admin Only one active Super Admin may exist in a SwiftPress deployment.
The Super Admin can
   Access all branches
   Switch between branch views
   View consolidated all-branch information
   Manage branches
   Create and deactivate Branch Admin accounts
   Manage service activation
   Manage global prices and configuration
   Configure Tarpaulin sizes, materials, rates, and add-ons
   Manage shop branding
   Review all inventories
   Generate consolidated reports
The Super Admin is not permanently assigned to one branch.


6. BRANCH SELECTION AND LOCKING
6.1 Registered Customer Branch Selection A Registered Customer must select an active branch
before starting an order.
The selected branch
   Applies to the current ordering session
   Is not permanently stored as the customer’s assigned branch
   May be changed before the first file upload


                                                                              SwiftPress | Clean Consolidated Revision | Page 7
~~~

## Source PDF Page 8

~~~text
SwiftPress Final Consolidated System Specification v3.1


   Becomes locked when the first file is uploaded
   Is copied permanently into the finalized order
After the branch is locked, the customer must create a new submission to use another branch.

6.2 Guest Branch Selection The Guest Customer’s branch is determined by the physical QR code
scanned at the branch.
The Guest Customer cannot change the branch from the temporary interface.

The following remain linked to the scanned branch
   Guest session
   Submission
   Uploaded files
   Pending order
   Payment
   Queue entry
   Estimate
   Release record
   Inventory deductions

6.3 Inactive Branches An inactive branch:
      ● An inactive branch cannot accept new customer submissions or create new customer
         orders. An inactive branch may receive its initial or replacement Branch Admin
         assignment only through a protected Super Admin operation. The branch may be
         activated only after exactly one active Branch Admin has been assigned. Deactivation
         does not delete historical orders, payments, files, release records, inventory
         transactions, or reports

Branch deactivation must not delete historical records.


7. SERVICE CATALOG AND AVAILABILITY
SwiftPress contains five orderable services.
Service Main Purpose Registered Guest Processing
B&W Print Black-and-white document printing Yes Yes AFA
    Colored Print    Printing documents with colored            Yes          Yes    AFA
                     content
    Book Binding Printing and binding document sets             Yes          Yes    Page-count
                                                                                    AFA

Photo Print Photo packages and Loose Prints Yes Yes Validation only
Tarpaulin Large-format fixed-size printing Yes No Validation only Printing

7.1 Photo Studio Photo Studio is display-only pricing information.
It is not an orderable SwiftPress service.

Photo Studio must not enter
   Service selection
   File upload
   Cost calculation
   Payment
   Order creation
   Queueing
   ETC
   Claiming
   Inventory deduction
   Operational service reports




                                                                               SwiftPress | Clean Consolidated Revision | Page 8
~~~

## Source PDF Page 9

~~~text
SwiftPress Final Consolidated System Specification v3.1


7.2 Scanned Document Scanned Document is not part of SwiftPress.
It must not appear in
   Service configuration
   Upload guidance
   Rates
   Orders
   Queueing
   Inventory
   Reports
   Database seed data
   Customer pages
   Administrative workflows
An image-only or unsupported scanned PDF submitted to an AFA-based service may be rejected, but the customer must not be
redirected to a Scanned Document service.

7.3 Service Activation and Deactivation The Super Admin may activate or deactivate an orderable
service.
Deactivating a service
      ●   Blocks new submissions for that service
      ●   Prevents unlocked drafts from proceeding
      ●   Does not cancel paid or finalized orders
      ●   Does not remove existing queue entries
      ●   Does not delete estimates, files, payments, cost items, status history, inventory
           transactions, release records, or reports

Existing orders continue through their normal lifecycle.
Tarpaulin Printing is active by default and may be globally deactivated.
Service availability is global under the current scope. Branch-specific service activation is not included.


8. ORDER TYPES AND ORDER CREATION
8.1 Registered or Online Order A registered order:
   Belongs to a verified Registered Customer
   Uses online GCash
   Does not exist as a finalized order before successful payment
   Is created directly with the status Confirmed

8.2 Walk-in Order A walk-in order:
   Belongs to a temporary guest session
   Is created as Pending before payment
   Uses Cash or counter GCash
   Becomes Confirmed after Branch Admin verification

8.3 One Service per Order Every order contains exactly one service.
A customer cannot combine B&W Print, Photo Print, and another service inside one order.
Separate services require separate submissions and orders.

8.4 File Composition B&W Print, Colored Print, Book Binding, and Photo Print may contain
multiple files.
All files inside one submission use the same
   Service
   Branch


                                                                                    SwiftPress | Clean Consolidated Revision | Page 9
~~~

## Source PDF Page 10

~~~text
SwiftPress Final Consolidated System Specification v3.1


   Paper-size selection, where applicable
   Copy or quantity configuration
   Shared finishing configuration, except targeted Lamination selections
Tarpaulin Printing allows exactly one uploaded file and one printable design.

Setting                              Provisional Default
Maximum B&W files per submission 10
Maximum Colored Print files per submission 10
Maximum Book Binding files per submission 10
Maximum Photo Print files per submission 10
Maximum Tarpaulin files per submission 1

8.5 Tarpaulin Quantity Tarpaulin quantity means identical physical copies of the same:
   Design
   Dimensions
   Material
   Add-ons
Different designs, sizes, or materials require separate orders.

8.6 Cancellation Customer cancellation and administrative cancellation are not supported.
No cancellation status or cancellation-rate report is included.


9. COMPLETE SYSTEM-WIDE ORDER WORKFLOW
A normal SwiftPress transaction follows this sequence
      1. The customer enters through a registered account or branch QR session.
      2. SwiftPress identifies the selected or scanned branch.
      3. The customer selects an active and eligible service.
      4. The customer uploads the required file or files.
      5. The first upload locks the selected branch.
      6. SwiftPress validates each file.
      7. AFA analyzes supported document services.
      8. The customer selects copies, quantity, paper size, material, package, and finishing.
      9. Automated Cost Computation applies current configuration and rates.
      10.SwiftPress creates an itemized cost breakdown.
      11.The customer views a read-only preview and cost summary.
      12.The customer may return to the configuration stage before Proceed.
      13.Selecting Proceed locks the files, selections, analysis snapshot, cost items, and total.
      14.Payment is completed or verified.
      15.A registered order is created as Confirmed, or a Pending walk-in order becomes
          Confirmed.
      16.The Confirmed order enters the correct queue lane.
      17.SwiftPress creates the applicable estimate.
      18.The Branch Admin starts only the next eligible order in the same lane.
      19.The order becomes Processing.
      20.After production, the Branch Admin marks the order Ready for Claiming.
      21.SwiftPress removes its active estimate and generates a secure claim token.
      22.The customer presents the QR Code or PIN.
      23.The Branch Admin verifies and releases the order.
      24.SwiftPress marks the order Completed.
      25.Inventory is deducted.
      26.Release and status records are created.
      27.Notifications and guest-session termination occur.
      28.File retention and deletion rules are applied.




                                                                                SwiftPress | Clean Consolidated Revision | Page 10
~~~

## Source PDF Page 11

~~~text
SwiftPress Final Consolidated System Specification v3.1



10. SECURE FILE UPLOAD AND VALIDATION
10.1 Purpose File validation protects customers and the shop from unsupported, unreadable,
corrupted, or unsafe submissions.
Validation occurs before AFA and Automated Cost Computation.

10.2 Common Validation Every uploaded file is checked for:
   Accepted extension
   Accepted MIME type
   Non-zero size
   Maximum file size
   Readability
   Corruption
   Password protection
   Compatibility with the selected service
   Successful preview generation
   Applicable file-count limits
A failed file cannot proceed to pricing or payment.

10.3 Accepted Formats Service                         Accepted Formats
B&W Print PDF, DOCX
Colored Print PDF, DOCX
Book Binding PDF, DOCX
Photo Print JPG, JPEG, PNG
Tarpaulin Printing PDF, DOCX, PNG, JPG, JPEG
The default maximum file size is 100 MB per file.

10.4 DOCX Canonical Production Artifact Processing

For a supported DOCX upload, SwiftPress:
      1. Stores the original DOCX privately as immutable source/provenance.
      2. Validates the original DOCX through the trusted file-validation path.
      3. Converts the validated DOCX to PDF using the approved server-side
         LibreOffice conversion process.
      4. Validates the generated PDF before it becomes usable.
      5. Calculates and stores the trusted SHA-256 fingerprint of the generated
         PDF.
      6. Treats the generated PDF as the canonical production artifact.
      7. Shows that exact canonical PDF to the customer before Proceed.
      8. Uses that exact canonical PDF as AFA input where AFA applies.
      9. Uses the canonical PDF page count and analysis as the basis for
         applicable pricing, ETC, inventory, finishing, and production
         calculations.
      10. Locks the canonical production-artifact identity when the customer
          selects Proceed.
      11. Uses that same canonical PDF in Customer Order Details while the file
          is retained.
      12. Uses that same canonical PDF in the authorized Branch Admin Secure
          File Viewer.
      13. Uses that canonical PDF as the production and printing file rather
          than the original DOCX.

The original DOCX remains privately retained as source/provenance according to
the applicable retention policy. After successful canonical conversion, it is
not the production file.

For a direct PDF upload, the uploaded PDF itself is the canonical production
artifact and no document conversion is required.

The permanent production-artifact invariant is:

Customer preview
= AFA input where applicable
= canonical page count
= applicable pricing/ETC/inventory production basis
= Proceed-locked production artifact
= Customer Order Details file
= Branch Admin Secure File Viewer file
= printed production file.

This shared canonical-artifact architecture currently applies to the
implemented B&W Print and Book Binding document workflows and must be reused by
future DOCX-capable service implementations, including Colored Print and
Tarpaulin Printing where applicable. Photo Print does not accept DOCX and is
not part of this document-conversion contract.

Historical locked, paid, or Completed orders are not silently regenerated or
rewritten when the canonical-artifact implementation changes.

For DOCX files, SwiftPress displays the following customer warning before
Proceed:

"DOCX layout may change during conversion. Review the PDF preview before proceeding. For exact layout, upload a PDF."

The DOCX conversion warning is not displayed for a direct PDF upload.


11. AUTOMATED FILE ANALYSIS
11.1 Definition Automated File Analysis, or AFA, is an automated document-inspection process.
It is not a chatbot and does not create or rewrite customer content.
AFA examines supported documents to identify printing characteristics required by Automated Cost Computation.
AFA results are stored as structured file-level and, where applicable, page-level information rather than only as a final total.

11.2 Services Using AFA AFA applies to:
   B&W Print
   Colored Print
   Book Binding

AFA does not apply to
   Photo Print
   Tarpaulin Printing




                                                                                  SwiftPress | Clean Consolidated Revision | Page 11
~~~

## Source PDF Page 12

~~~text
SwiftPress Final Consolidated System Specification v3.1


11.3 Processing Multiple Files For a multi-file submission:
   Each file is validated independently.
   Each eligible file is analyzed independently.
   Results are combined under the shared submission configuration.

11.4 B&W Print Analysis SwiftPress examines every page for:
   Text
   Logos
   Images
   Graphics
   Printable page coverage

A genuinely blank page is an explicit AFA content state evaluated before ordinary
percentage-tier classification. It remains represented in the source document,
source page numbering, and AFA results, but it is excluded from printable
production output.

A blank B&W page:
- has 0.00% commercial coverage;
- has a customer page price of PHP 0.00;
- receives no visual surcharge;
- receives no logo surcharge;
- consumes no production paper;
- consumes no toner;
- consumes no page-attributable per-piece finishing;
- contributes no per-page production time to ETC; and
- is not included in printable production page count.

SwiftPress therefore distinguishes source page count from printable production
page count.

Minimum remains the 0.00–25.00% tier for every NONBLANK page in that range,
including nonblank content whose displayed percentage rounds to 0.00%.

An all-blank B&W submission contains no printable production content and must
not be allowed to Proceed to payment.

The customer-facing B&W Analysis result uses the exact Base Analysis label:

BLANK

A page is assigned one of the following categories
   Minimum text without logo
   With logo or graphic
   Quarter-page coverage
   Half-page coverage
   Whole-page coverage
A detected logo, graphic, or image uses the graphic category.
Each page may receive a different classification. Automated Cost Computation uses that classification and the applicable active
rate to create the page’s cost item.

11.5 Colored Print Analysis SwiftPress examines each page for:
   Colored text
   Colored images
   Colored logos
   Colored shapes
   Any printable element that is not purely black and white

The result is combined with the selected paper size
   Short
   Long
   A4
The provisional boundary between Minimum and Whole Page classification is 50% colored printable coverage. The Super
Admin may replace this provisional threshold through approved configuration.

11.6 Book Binding Analysis For Book Binding, SwiftPress:
     1. Validates every file.
     2. Determines the total number of pages.
     3. Combines page count with the selected paper size.
     4. Determines the base price.
     5. Calculates additional 50-page blocks.
     6. Applies the title/name surcharge when required.

Book Binding does not use B&W or Colored page-coverage pricing.

11.7 Results Displayed to the Customer AFA results may show:
   File name
   File-analysis status
   Total pages
   Page number
   Coverage classification
   Graphic indicator
   Colored-content indicator
   Page price
   File subtotal
   Combined document subtotal


                                                                              SwiftPress | Clean Consolidated Revision | Page 12
~~~

## Source PDF Page 13

~~~text
SwiftPress Final Consolidated System Specification v3.1


The combined review screen may display the AFA classification beside its corresponding page price, file subtotal, and
document subtotal. The prices come from Automated Cost Computation, not from AFA itself. The customer cannot directly edit
AFA results.

11.8 Failure Handling AFA may fail when:
   A file is corrupted
   A file is password-protected
   The format is unsupported
   Preview generation fails
   The document is an unsupported image-only file
   The analysis service cannot interpret the file
A required AFA service cannot proceed while analysis is Queued, Processing, or Failed
SwiftPress must not silently assign an arbitrary classification or price.

11.6 Authoritative AFA Data Model
AFA applies only to B&W Print, Colored Print, and Book Binding. Each eligible uploaded file receives one file_analyses row,
with file_page_analyses rows when page-level classifications are required. Photo Print and Tarpaulin Printing use file validation
only and do not receive file_analyses rows. order_files stores file identity, storage, validation, retention, and ownership
metadata; it does not duplicate AFA lifecycle state.


12. AUTOMATED COST COMPUTATION
12.1 Definition Automated Cost Computation is the trusted pricing engine that determines the
amount a customer must pay.
It combines
   AFA results
   Configured rates
   Copies
   Quantity
   Paper size
   Photo package
   Photo material
   Tarpaulin size
   Tarpaulin material
   Finishing selections
   Tarpaulin add-ons
The frontend does not have authority to determine the final total.

12.2 Relationship Between Validation, AFA, and Pricing Feature                                              Responsibility
File Validation Determines whether the file can be accepted
AFA Determines document printing characteristics
Automated Cost Computation Applies rates to characteristics and selections
Confirmation Screen Explains the resulting charges
Submission Locking Preserves the accepted cost before payment




                                                                                SwiftPress | Clean Consolidated Revision | Page 13
~~~

## Source PDF Page 14

~~~text
SwiftPress Final Consolidated System Specification v3.1


12.3 B&W Formula B&W Total = (Sum of all classified page rates × Copies) + Finishing Charges

12.4 Colored Print Formula Colored Print Total = (Sum of applicable page rates for the selected
paper size × Copies) + Finishing Charges

12.5 Book Binding Formula Book Binding Total = Base Amount + Additional Page-Block Charges +
One Applicable Cover Surcharge + Other Approved Charges

12.6 Photo Package Formula Photo Package Total = Selected Final Package Price × Package
Quantity + Applicable Finishing
Package variants are final prices. They are not surcharges added to the base package.

12.7 Loose Print Formula Loose Print Total = Selected Size-and-Material Rate × Quantity +
Applicable Finishing

12.8 Tarpaulin Formula Tarpaulin Total = Fixed Size-and-Material Rate × Quantity + Eyelet Charges
+ Hemming Charges + Layout/Design Charge
Layout/design is charged once per submission.

12.9 Itemized Cost Records Cost items include:
   Document page
   Book Binding base
   Additional binding block
   Cover surcharge
   Photo package
   Photo Loose Print
   Staple
   Folder
   Lamination
   Tarpaulin print
   Tarpaulin eyelets
   Tarpaulin hemming
   Tarpaulin layout/design

The itemized cost breakdown preserves
   Description
   Quantity
   Unit amount
   Line amount
   Relevant metadata
   Whether a provisional configuration was used


13. READ-ONLY CONFIRMATION AND CONFIGURATION LOCKING
The confirmation screen displays
   Selected branch
   Selected service
   Uploaded files
   File previews
   AFA results
   Copies or quantity
   Paper size
   Photo package and material

                                                                             SwiftPress | Clean Consolidated Revision | Page 14
~~~

## Source PDF Page 15

~~~text
SwiftPress Final Consolidated System Specification v3.1


   Finishing
   Tarpaulin dimensions, material, and add-ons
   Cost items
   Total amount
The screen is read-only.
Before Proceed, the customer may return to configuration and recalculate.

After Proceed
   Branch is locked
   Service is locked
   Files are locked
   Copies and quantity are locked
   Materials and finishing are locked
   Analysis results used for pricing are preserved
   Cost items are immutable
   Total is immutable
Later rate changes do not alter the locked submission or historical order.


14. COMPLETE SERVICE PRICING
14.1 B&W Print B&W price does not vary by paper size.
           Classification              Price per
                                         Page

Blank PHP 0.00
Minimum text without logo PHP 1.50
With logo or graphic PHP 2.00
Quarter-page coverage PHP 3.00
Half-page coverage PHP 4.00
Whole-page coverage PHP 5.00

14.2 Colored Print Paper              Minimum             Whole Size                  Page
Short PHP 4.00 PHP 15.00
Long PHP 5.00 PHP 20.00
A4 PHP 5.00 PHP 20.00

14.3 Book Binding Rule                          Price
Short, up to 200 pages PHP 350.00
Long, up to 200 pages PHP 400.00
A4, up to 200 pages PHP 400.00
Every additional 50-page block PHP 50.00
    Title/name surcharge                  PHP 20.00
                                          once


The cover surcharge applies once when either
   The title reaches two lines, or
   The cover contains five or more names
The surcharge is not doubled when both conditions are met.

The provisional partial-block policy is
Any started additional 50-page block is charged as one complete block.




                                                                             SwiftPress | Clean Consolidated Revision | Page 15
~~~

## Source PDF Page 16

~~~text
SwiftPress Final Consolidated System Specification v3.1


14.4 Photo Print Packages
                  Package                        Base           Name + White         Formal       Toga
                                                                 Background           Attire

2×2 — 4 pieces PHP 50 PHP 60 PHP 70 PHP 120
1×1 — 7 pieces PHP 30 PHP 40 PHP 50 PHP 100
Passport — 5 pieces PHP 50 PHP 60 PHP 70 PHP 120
Combination: 2 pcs 2×2 + 6 pcs PHP 60 PHP 70 PHP 80 PHP 130 1×1
The provisional default package material is Glossy.
The material affects inventory consumption but does not change the package price.

14.5 Photo Print Loose Prints Size                  Glossy       Matte
Cute Size PHP 4 PHP 5
Wallet Size PHP 5 PHP 7
3R PHP 8 PHP 10
4R PHP 10 PHP 12
5R PHP 15 PHP 18
8R PHP 50 PHP 70

14.6 Photo Studio Display-Only Prices Displayed Offering                             Displayed Price
2×2 — 4 pieces PHP 70
2×2 with soft-copy option PHP 80
1×1 — 7 pieces PHP 50
1×1 with soft-copy option PHP 60
1×1 with formal attire — 7 pieces PHP 70
1×1 formal attire with soft-copy option PHP 80

14.7 Standard Finishing Finishing                       Price           Charging Rule
Staple PHP 0.00 Per copy
Folder PHP 7.00 Customer-selected quantity
Lamination PHP 30.00 Per selected file/page or image
None PHP 0.00 No finishing record
Lamination requires a target file and page, except when the target is one standalone JPG or PNG image.
Folder is not tracked as inventory under the current scope.


15. TARPAULIN PRINTING SPECIFICATION
15.1 Eligibility Tarpaulin Printing is:
   Orderable
   Enabled by default
   Globally disableable
   Available only to Registered Customers
   Unavailable to Guest Customers
   Validation-only
   Separate from AFA page-coverage processing




                                                                               SwiftPress | Clean Consolidated Revision | Page 16
~~~

## Source PDF Page 17

~~~text
SwiftPress Final Consolidated System Specification v3.1


15.2 File Rules
Setting                  Rule
Accepted formats PDF, DOCX, PNG, JPG, JPEG
Maximum files Exactly one
Printable content Exactly one design or page
Maximum size 100 MB
Multi-page PDF/DOCX Rejected
DOCX Converted to PDF for preview
AFA Not used

15.3 Dimensions Setting                                Default
Measurement unit Feet
Minimum dimensions 1 × 1 ft
Maximum dimensions 6 × 25 ft
Minimum billable area 1 square foot
Dimension increment 1 foot, provisional
Maximum quantity 10, provisional
Recommended resolution 150 DPI, provisional
Tarpaulin prices use supported fixed sizes.
Dimensions are normalized for pricing, while the customer’s selected width-and-height orientation is preserved.
For example, 2 × 3 and 3 × 2 may reference the same pricing size while retaining different artwork orientation.

15.4 Initial Supported Sizes The initial active size list includes:
      1 × 1 ft
      6 × 25 ft
The Super Admin may add other supported fixed sizes within the configured minimum and maximum dimensions.
Every added size requires explicit fixed material rates.

15.5 Materials Material                Initial Status
10 oz Standard Active and default
13 oz Heavy-Duty Active/configurable
15 oz Blackout Active/configurable
Only one active material may be the default.

15.6 Fixed Pricing Approved 10 oz example rates:
Size           Fixed Price
1 × 1 ft PHP 150.00
6 × 25 ft PHP 2,450.00
The system must not interpolate prices between these sizes.
Every offered size-and-material combination requires its own stored fixed rate.

Provisional material rates may be seeded using
      13 oz: 15% above the corresponding 10 oz rate
      15 oz: 30% above the corresponding 10 oz rate



                                                                                  SwiftPress | Clean Consolidated Revision | Page 17
~~~

## Source PDF Page 18

~~~text
SwiftPress Final Consolidated System Specification v3.1


The calculated provisional amounts must be stored as explicit fixed rate records. The checkout process must not dynamically
apply the multiplier.

15.7 Quantity
   Minimum quantity is 1.
   Quantity must be a positive whole number.
   Default maximum quantity is 10.
   Every quantity represents an identical copy.
   No automatic bulk discount is applied.

15.8 Eyelets Option                             Rule
Four-corner eyelets Included by default
Perimeter eyelets every 2 feet Optional
Custom placement Not supported

The provisional perimeter-eyelet charge is
PHP 5.00 per eyelet

15.9 Hemming and Folding Option                                    Rule
No hemming Default
All four sides hemmed Optional
Pole pocket Not supported
Custom folding Not supported

The provisional all-side hemming charge is
PHP 10.00 per linear foot

15.10 Layout and Design Setting                              Value
Charge PHP 300.00
Charging basis Once per submission
Additional time 1–2 days
Layout/design does not multiply by quantity.

15.11 Production Window Configuration                        Expected Production
Print-ready artwork 2–5 days
With layout/design 3–7 days
The provisional production-day basis is calendar days.
The Super Admin may change it to business days through configuration.

15.12 Aspect Ratio and Resolution SwiftPress compares the uploaded design’s aspect ratio to the
selected Tarpaulin orientation.
The system may display
   Aspect-ratio mismatch warning
   Low-resolution warning
   Preview confirmation requirement
SwiftPress does not guarantee clear production from low-resolution artwork.

It does not automatically
   Redesign artwork


                                                                              SwiftPress | Clean Consolidated Revision | Page 18
~~~

## Source PDF Page 19

~~~text
SwiftPress Final Consolidated System Specification v3.1


   Remove backgrounds
   Resize content intelligently
   Create a layout
   Correct customer spelling
   Modify customer content


16. PAYMENT AND FINAL ORDER CREATION
16.1 Registered Payment Registered Customers use online GCash.
Successful payment must be verified through trusted provider or backend processing.

A protected idempotent operation creates
   Successful payment
   Confirmed order
   Status-history record
   Correct queue-lane entry
   Estimate, when available
   Customer notification
A repeated payment callback must not create duplicate orders.

16.2 Failed Registered Payment When payment:
   Fails
   Expires
   Times out
   Cannot be verified
No finalized order is created.
The locked submission may remain available for an approved retry period.

16.3 Walk-in Payment Walk-in payment methods are:
   Cash
   Counter GCash
The walk-in order exists as Pending before payment.
The Branch Admin verifies payment.

Successful verification
   Records the successful payment
   Changes Pending to Confirmed
   Adds status history
   Creates a Standard-lane queue entry
   Creates an estimate when available
Tarpaulin cannot use this workflow.

16.4 Revenue Revenue is derived only from successful payment records.
No separate revenue table is created.
Historical revenue uses the amount and paid timestamp of the successful payment.


17. ORDER STATUS LIFECYCLE
Status                           Meaning
Pending Walk-in order exists but payment is not verified
Confirmed Payment has been verified
Processing The next eligible order is being produced


                                                                            SwiftPress | Clean Consolidated Revision | Page 19
~~~

## Source PDF Page 20

~~~text
SwiftPress Final Consolidated System Specification v3.1


Ready for Claiming Production is complete and the claim token is active
Completed The order has been released successfully
Registered orders begin as Confirmed.
Walk-in orders begin as Pending.
Only Confirmed orders have active queue entries.

17.4 Pending Walk-in Payment Expiration
SwiftPress must eventually distinguish a Pending walk-in order still within its payment window from an unpaid order whose
payment window has expired. The current approved order-status contract has no dedicated expired or cancelled order status
and no payment-deadline or expiration timestamp on orders. No implementation may invent this contract without explicit
approval.


18. STANDARD AND TARPAULIN QUEUE MANAGEMENT
18.1 General Rules ● Queue positions are controlled by the system. ● Manual drag-and-drop is
prohibited. ● Manual priority overrides are prohibited. ● A Branch Admin may start only the
next eligible order. ● An order already Processing is never preempted.

18.2 Standard Lane The Standard lane contains:
   B&W Print
   Colored Print
   Book Binding
   Photo Print
Walk-in orders have non-preemptive priority.
After five consecutive walk-in orders, one waiting online order is selected next.
This prevents online-order starvation.

18.3 Tarpaulin Lane Tarpaulin Printing uses a separate lane.
A Tarpaulin order
   Does not occupy a Standard position
   Does not participate in walk-in priority
   Does not count toward the five-walk-in rule
   Does not delay Standard ETC
   May be Processing at the same time as a Standard order

18.4 Start Processing The protected Start Processing operation must:
      1. Verify the order is Confirmed.
      2. Verify the branch.
      3. Verify the queue lane.
      4. Verify the order is next within that lane.
      5. Change the order to Processing.
      6. Record status history.
      7. Remove the active queue entry.
      8. Normalize positions only in the same lane.
      9. Recalculate only affected estimates in the same lane.



19. ESTIMATED TIME OF COMPLETION
19.1 Standard ETC Standard ETC uses:
   Remaining Standard work ahead
   The order’s own estimated duration


                                                                                    SwiftPress | Clean Consolidated Revision | Page 20
~~~

## Source PDF Page 21

~~~text
SwiftPress Final Consolidated System Specification v3.1


      Service setup duration
      Page or piece processing duration
      Applicable finishing duration
      Branch Queue Pause state
Tarpaulin orders are excluded.

19.2 Provisional Standard ETC Baselines Activity                          Provisional Default
B&W Print 3 seconds per page
Colored Print 6 seconds per page
Standard setup 60 seconds
Book Binding setup 900 seconds
Book Binding processing 5 seconds per page
Photo Print 45 seconds per piece
Staple 30 seconds per order
Folder 30 seconds per order
Lamination 180 seconds per selected piece
These values are configurable by the Super Admin.

19.3 Tarpaulin ETC Isolation The Tarpaulin 2–5-day or 3–7-day range must never be added to the
ETC of a Standard order.
Example
      B&W job: 10 minutes
      Tarpaulin job: 2–5 days
      Colored job: 15 minutes
The Colored job’s estimate uses Standard workload only. It must not show a wait of several days because of the Tarpaulin
order.

19.4 Tarpaulin Orders Behind Other Tarpaulin Orders Tarpaulin orders are not automatically
treated as sequential five-day blocks.
Until a detailed production-capacity model is approved, every Tarpaulin order receives its configured production window rather
than adding the previous order’s full maximum duration.

19.5 Estimate Lifecycle An estimate is:
      Created when an order becomes Confirmed
      Updated while Confirmed or Processing
      Marked unavailable during Queue Pause
      Deleted when the order becomes Ready for Claiming

Tarpaulin estimates use
      Earliest expected readiness
      Latest expected readiness

19.6 Authoritative ETC Baseline Representation
    Activity                                Calculation basis                         Provisional default

    B&W Print                               per_page                                  3 seconds per page

    Colored Print                           per_page                                  6 seconds per page

    Standard setup                          per_order                                 60 seconds per order



                                                                               SwiftPress | Clean Consolidated Revision | Page 21
~~~

## Source PDF Page 22

~~~text
SwiftPress Final Consolidated System Specification v3.1


    Activity                                Calculation basis                         Provisional default

    Book Binding setup                      per_order                                 900 seconds per order

    Book Binding processing                 per_page                                  5 seconds per page

    Photo Print                             per_piece                                 45 seconds per produced piece

    Staple                                  per_order                                 30 seconds per order

    Folder                                  per_order                                 30 seconds per order

    Lamination                              per_selected_piece                        180 seconds per selected piece

    Tarpaulin production window             production_window                         Configured earliest/latest day range



Each active order may have one current order_estimates record. The structural record enforces nonnegative durations,
readiness-window order, and available/unavailable field integrity. Trusted estimate functions derive and validate Standard
queue-based or Tarpaulin production-window behavior from authoritative order and service data. Tarpaulin duration never
enters Standard ETC.


20. BRANCH QUEUE PAUSE
Queue Pause is branch-scoped.
The current branch pause applies to estimate availability for both lanes.

Queue Pause
      Does not delete queue entries
      Does not change positions
      Does not merge lanes
      Does not change order status
      Does not add Tarpaulin time to Standard ETC
While paused, estimates are marked unavailable.
When resumed, estimates are recalculated.
No separate queue-state table is used.


21. ORDER TRACKING AND NOTIFICATIONS
Customers track
      Pending
      Confirmed
      Processing
      Ready for Claiming
      Completed

Registered Customers receive
      In-app notifications
      Supported Web Push notifications

Notification events include
      Confirmed
      Ready for Claiming
      Completed
Guest Customers receive Realtime updates through the temporary session.



                                                                               SwiftPress | Clean Consolidated Revision | Page 22
~~~

## Source PDF Page 23

~~~text
SwiftPress Final Consolidated System Specification v3.1



22. CLAIM TOKEN AND SECURE RELEASE
22.1 Token Representation When an order becomes Ready for Claiming, SwiftPress generates:
   A QR Code
   A 6–8 digit PIN
Both represent the same token.

22.2 Token Lifecycle A claim token:
   Has no automatic time expiration
   Is active only for a Ready for Claiming order
   Is invalidated when the order is Completed
   Is invalidated when regenerated
   Has only one active generation per order

22.3 Token Security An active token uses:
   A secure verification hash
   An encrypted display representation
   A safe token fingerprint

After invalidation
   The decryptable representation is cleared
   The fingerprint may remain
   Audit information remains

22.4 Release Verification
SwiftPress verifies
   Token validity
   Order status
   Payment success
   Branch ownership
   Branch Admin authorization
A Branch Admin cannot release an order from another branch.

22.5 Successful Release A successful release:
   Changes Ready for Claiming to Completed
   Creates status history
   Invalidates the token
   Creates a release record
   Deducts inventory
   Creates inventory transactions
   Sends notifications
   Terminates or sanitizes a guest session
   Applies file-retention rules


23. PRIVATE FILE STORAGE AND RETENTION
23.1 Storage All customer files are stored in private Supabase Storage.
PostgreSQL stores
   Bucket references
   Object paths
   File names
   MIME types


                                                              SwiftPress | Clean Consolidated Revision | Page 23
~~~

## Source PDF Page 24

~~~text
SwiftPress Final Consolidated System Specification v3.1


   File sizes
   Validation status
   Preview references
   Retention information
Files are not stored directly inside PostgreSQL.

23.2 File URLs SwiftPress must not store:
   Public customer-file URLs
   Permanent signed URLs
Temporary signed URLs expire after approximately 60 seconds.

23.3 Access Rules ● Registered Customers access only their own files. ● Guest files are
accessible only through the valid guest session. ● Branch Admins access only files belonging to
their branch. ● Super Admin may access authorized files across branches.

23.3.1 Secure Canonical PDF Viewer

Protected production PDFs are displayed through the SwiftPress-controlled PDF
viewer using PDF.js.

The viewer obtains PDF bytes through the authenticated and authorized
server-side canonical-file boundary. Private Supabase Storage bucket names and
object paths are not used as browser-authoritative file locations.

The Secure File Viewer does not require:
- a public customer-file URL;
- a permanent signed Storage URL; or
- browser access to the Supabase service-role credential.

Registered Customer:
- may view only files authorized for that customer;
- may inspect the canonical production PDF during the mutable Analysis/Review
  stage before Proceed;
- may view the same canonical PDF from Customer Order Details while retained;
- may open the expanded file viewer; and
- may download that customer's own canonical production PDF.

Branch Admin:
- may view only files belonging to an authorized order in the assigned branch;
- may use the embedded and expanded Secure File Viewer;
- may print the canonical production PDF; and
- is not provided a SwiftPress Download, Save, or Save As control.

The Branch Admin no-download requirement is an application-control requirement
and is not absolute DRM. A browser or operating-system print dialog may
independently expose printer destinations such as "Save to PDF"; those controls
are outside the SwiftPress viewer.

For a DOCX-origin file, the viewer displays and prints the canonical generated
PDF rather than the original DOCX.

The production display filename for a successfully converted DOCX uses the
original safe filename with a .pdf extension.

Example:

Chapters-1-3-Template.docx
→
Chapters-1-3-Template.pdf

The expanded viewer browser title uses:

<production-pdf-filename> | SwiftPress

Internal architecture terminology such as "canonical" must not be used as the
customer- or staff-facing file title.

Viewer capabilities and filename authority are derived from trusted
authenticated server-side context. Browser-controlled query parameters,
client state, or user-provided filename values are not authoritative.

23.4 Registered File Retention Registered-customer files are deleted 30 days after Completion.
Tarpaulin files use the registered retention rule.

23.5 Guest File Retention Guest files are deleted:
   At Completion, or
   At the 72-hour fallback
Safe metadata may remain after physical deletion.

23.6 Safe Remaining Metadata Remaining metadata may include:
   Original file name
   Safe file type
   File size
   Submission and order relationship
   Deletion timestamp
   Deletion reason
Storage object paths are cleared when appropriate.


24. GUEST-SESSION LIFECYCLE
24.1 Initial Session A guest starts an Open session by scanning a branch QR code.
The initial submission deadline is 30 minutes.

24.2 Anchored Session After a walk-in order is created, the session becomes anchored to the
order.
The anchored session continues until
   The order is Completed, or
   The 72-hour fallback is reached

24.3 Termination and Sanitization After termination:
   Temporary credentials are removed or invalidated
   Temporary session data is sanitized
   Files follow retention rules
   Permanent order, payment, status, release, and reporting records remain intact




                                                                             SwiftPress | Clean Consolidated Revision | Page 24
~~~

## Source PDF Page 25

~~~text
SwiftPress Final Consolidated System Specification v3.1



25. SUGGESTIVE JOB BATCHING
Suggestive Job Batching is advisory only.

Suggestions may be derived from
   Confirmed orders
   Queue entries
   Service
   Paper size
   Locked configuration
   Finishing selections

A suggestion
   Does not change queue position
   Does not change priority
   Does not automatically start production
   Does not create a permanent batch record
Tarpaulin is excluded from Standard batching unless a future Tarpaulin-specific rule is approved.


26. INVENTORY MANAGEMENT
26.1 Branch Scope Inventory belongs to a branch.
Each branch has separate
   Quantity on hand
   Minimum threshold
   Transactions
   Deductions
   Restocks
   Adjustments

26.2 Standard Inventory SwiftPress tracks:
   Short Bond Paper
   Long Bond Paper
   A4 Bond Paper
   Black ink or toner
   Colored ink or toner
   Glossy photo paper
   Matte photo paper
   Binding materials
   Staples
   Lamination film
Folder is not stock-tracked.

26.3 Tarpaulin Inventory SwiftPress may track:
   10 oz Tarpaulin media
   13 oz Tarpaulin media
   15 oz Tarpaulin media
   Cyan eco-solvent ink
   Magenta eco-solvent ink
   Yellow eco-solvent ink
   Black eco-solvent ink
   Eyelets or grommets
   Washers
   Hem tape or adhesive
   Packaging materials


                                                                               SwiftPress | Clean Consolidated Revision | Page 25
~~~

## Source PDF Page 26

~~~text
SwiftPress Final Consolidated System Specification v3.1


Equipment is not inventory.

26.4 Inventory Units Supported units include:
   Sheet
   Ream
   Piece
   Set
   Page-yield unit
   Unit
   Square foot
   Linear foot
   Milliliter
   Roll

Paper conversion
500 sheets = 1 ream

26.5 Deduction Inventory is deducted during successful release.
Each transaction records
   Item
   Branch
   Order
   Quantity before
   Quantity change
   Quantity after
   Transaction type
   Timestamp
   Responsible actor, where applicable

26.6 Low Stock Low-stock status is derived when:
Quantity on Hand ≤ Minimum Threshold
The provisional default minimum threshold is 1 base unit unless a more specific value is configured.
No permanent low-stock-alert table is created.


27. REPORTING AND EXPORTS
Reports are derived from authoritative operational records.

Reports may include
   Total orders received
   Current order-status counts
   Confirmed orders
   Completed orders
   Registered versus walk-in ratio
   Unique Registered Customers
   Walk-in sessions
   Revenue by service
   Revenue by branch
   Revenue by payment method
   Average order value
   Highest-volume service
   Highest-revenue service
   Pages and pieces produced
   Paper use
   Photo-paper use


                                                                               SwiftPress | Clean Consolidated Revision | Page 26
~~~

## Source PDF Page 27

~~~text
SwiftPress Final Consolidated System Specification v3.1


   Ink consumption
   Finishing use
   Tarpaulin-media use
   Eyelet and hemming use
   Peak order hours
   Queue wait time
   Processing time
   Turnaround time
   Tarpaulin production-window performance
   Current inventory
   Low-stock items
   Inventory movements
   Release activity
   Branch comparison
Tarpaulin performance is reported separately from Standard queue performance.

27.1 Authoritative Timestamps Report Activity                                Timestamp
Order received Order creation time
Confirmed Confirmed time
Completed Completed time
Revenue Successful payment paid time
Inventory movement Inventory transaction creation time
Status activity Status-history time
Release activity Release-record occurrence time

Reports may be exported as
   PDF
   CSV

27.2 Derived Data SwiftPress does not create permanent tables for:
   Reports
   Revenue
   Batches
   Low-stock alerts

27.3 Reporting Layer Architecture (Database Views) SwiftPress does not create permanent
reporting tables.
Instead, reports are generated through read-only database views built from authoritative operational records.

Reporting views
   Do not store duplicated transactional data.
   Do not modify operational records.
   Always reflect the current state of the system.
   Maintain a single source of truth through existing transaction tables.
The reporting layer does not increase the approved 40 application table count.
Required Reporting Views vw_daily_sales

Purpose
Generates daily revenue summaries.

Source tables
   payments
   orders


                                                                                 SwiftPress | Clean Consolidated Revision | Page 27
~~~

## Source PDF Page 28

~~~text
SwiftPress Final Consolidated System Specification v3.1


   branches

Provides
   Successful payment count
   Total revenue
   Revenue by branch
   Payment method breakdown
vw_service_performance

Purpose
Measures service demand and operational performance.

Source tables
   services
   orders
   payments
   order_status_history

Provides
   Order volume per service
   Completion count
   Revenue contribution
   Processing performance

Includes
   B&W Print
   Colored Print
   Book Binding
   Photo Print
   Tarpaulin Printing
vw_branch_performance

Purpose
Provides branch-level operational comparison.

Source tables
   branches
   orders
   payments
   inventory_transactions

Provides
   Branch order volume
   Revenue
   Inventory usage
   Service activity

Access
Super Admin only.
vw_inventory_status

Purpose
Displays current inventory condition.

Source tables
   inventory_items
   branch_inventory


                                                          SwiftPress | Clean Consolidated Revision | Page 28
~~~

## Source PDF Page 29

~~~text
SwiftPress Final Consolidated System Specification v3.1


Provides
   Current quantity
   Minimum threshold
   Stock availability status
vw_inventory_movement

Purpose
Displays inventory changes.

Source tables
   inventory_transactions
   inventory_items
   branches

Provides
   Restock activity
   Automatic deductions
   Manual adjustments
   Transaction history
vw_tarpaulin_production

Purpose
Provides Tarpaulin Printing production monitoring.

Tarpaulin requires a separate reporting view because
   Production takes 2–5 days.
   It uses a separate production window.
   It does not participate in Standard Queue ETC calculations.

Source tables
   orders
   submission_tarpaulin_details
   order_status_history
   order_estimates

Provides
   Tarpaulin order status
   Dimensions
   Material
   Add-ons
   Production window
vw_customer_activity

Purpose
Provides administrative customer activity analysis.

Source tables
   profiles
   orders
   payments

Provides
   Customer order count
   Spending history
   Last activity
Customers cannot access this view.



                                                                  SwiftPress | Clean Consolidated Revision | Page 29
~~~

## Source PDF Page 30

~~~text
SwiftPress Final Consolidated System Specification v3.1


vw_queue_performance

Purpose
Measures queue efficiency.

Source tables
   queue_entries
   orders
   order_estimates

Provides
   Queue waiting time
   Processing duration
   Completed orders

Important
Tarpaulin Printing is excluded from Standard Queue performance calculations.

Tarpaulin performance is measured separately through
vw_tarpaulin_production

27.4 Reporting Security Requirements All reporting views must follow the same access
restrictions as the operational data.
Super Admin Can access:
   All branches
   Consolidated reports
   All financial and operational reports
Branch Admin Can access only:
   Assigned branch records
   Assigned branch reports
Customer Cannot access administrative reporting views.

Customers may only access their own
   Orders
   Payments
   Status information


28. CONFIGURATION AND PROVISIONAL VALUES
28.1 General Rule Every required operational configuration must have a usable value.
When a final client value is not available
   SwiftPress uses a documented provisional default
   The value is marked provisional
   The Super Admin may replace it
   Transactions record whether a provisional value was used
   Existing locked transactions preserve the original value
Required calculations must not depend on unexplained NULL values.

28.2 Approved Provisional Defaults Setting                                     Default
Book Binding partial-block policy Charge any started block
Photo package material Glossy
Colored Minimum/Whole threshold 50%


                                                                               SwiftPress | Clean Consolidated Revision | Page 30
~~~

## Source PDF Page 31

~~~text
SwiftPress Final Consolidated System Specification v3.1


Tarpaulin dimension increment 1 ft
Tarpaulin maximum quantity 10
Tarpaulin recommended resolution 150 DPI
Tarpaulin production-day basis Calendar days
13 oz material premium 15% provisional
15 oz material premium 30% provisional
Perimeter eyelet PHP 5 per eyelet
All-side hemming PHP 10 per linear foot
Standard setup duration 60 seconds
B&W processing 3 seconds per page
Colored processing 6 seconds per page
Book Binding setup 900 seconds
Book Binding processing 5 seconds per page
Photo Print processing 45 seconds per piece
Staple duration 30 seconds per order
Folder duration 30 seconds per order
Lamination duration 180 seconds per piece
Inventory threshold 1 base unit


29. CUSTOMER AND ADMINISTRATIVE EXPERIENCE
29.1 Registered Customer Pages ● Landing Page ● Sign Up ● Sign In ● Email Verification ●
Forgot Password ● Branch Selection ● Dashboard ● Service Selection ● File Upload ●
Configuration ● Preview and Cost Breakdown ● Online Payment ● Order Tracking ● Order
Details ● Claim Order ● Order History ● Notifications ● Profile

29.2 Guest Pages ● Branch QR Session ● Service Selection ● File Upload ● Configuration ●
Cost Review
   Pending Payment
   Order Tracking
   Claim Order
   Session Expired or Terminated
Tarpaulin may be hidden or displayed as Registered Customers Only, but Guest Customers cannot proceed with it.

29.3 Branch Admin Pages ● Sign In ● Branch Dashboard ● Order Management ● Payment
Verification ● Standard Queue ● Tarpaulin Queue ● Suggestive Batching ● Order Details ●
Secure File Viewer ● Mark Ready ● QR Scanner ● PIN Verification ● Inventory ● Inventory
Transactions ● Release Records ● Branch Reports

29.4 Super Admin Pages The Super Admin has all authorized Branch Admin views plus:
   Branch Selector
   Consolidated Dashboard
   Consolidated Reports
   Shop Settings
   Service Management
   Standard Pricing


                                                                           SwiftPress | Clean Consolidated Revision | Page 31
~~~

## Source PDF Page 32

~~~text
SwiftPress Final Consolidated System Specification v3.1


   Photo Pricing
   Book Binding Rules
   Tarpaulin Settings
   Tarpaulin Sizes
   Tarpaulin Materials
   Tarpaulin Rates
   Tarpaulin Add-ons
   Branch Management
   Staff Management
   Consolidated Inventory


30. SECURITY AND DATA INTEGRITY
SwiftPress uses
   Supabase Authentication
   Role-based authorization
   Branch-scoped Row Level Security
   Private Storage
   Short-lived signed URLs
   Protected database operations
   Immutable transaction snapshots
   Append-only audit records
   Idempotent payment handling
   Claim-token hashing and encryption
   Atomic queue, release, and inventory operations

The frontend cannot authoritatively set
   Payment success
   Final total
   Order status
   Queue position
   Estimate
   Claim-token validity
   Inventory deduction
   Revenue
Configuration records are normally deactivated rather than deleted.
Money uses exact decimal database types.


31. REQUIRED ATOMIC OPERATIONS
31.1 Registered Payment Success One atomic operation must:
   Verify idempotency
   Record payment
   Create the Confirmed order
   Create status history
   Create queue entry
   Create estimate
   Create notification

31.2 Walk-in Payment Confirmation One atomic operation must:
   Record verified payment
   Change Pending to Confirmed
   Create status history
   Create Standard queue entry
   Create estimate



                                                                      SwiftPress | Clean Consolidated Revision | Page 32
~~~

## Source PDF Page 33

~~~text
SwiftPress Final Consolidated System Specification v3.1


31.3 Start Processing One atomic operation must:
        Verify the next eligible order in the same lane
        Change status to Processing
        Record history
        Remove queue entry
        Normalize same-lane positions
        Recalculate same-lane estimates

31.4 Mark Ready One atomic operation must:
        Change status to Ready for Claiming
        Record history
        Delete the current estimate
        Generate the claim token
        Send notification

31.5 Release One atomic operation must:
        Verify token and branch
        Complete the order
        Record history
        Invalidate the token
        Create a release record
        Deduct inventory
        Create inventory transactions
        Notify the customer
        Terminate or sanitize the guest session
        Apply file-retention rules


32. FINAL APPLICATION DATABASE ARCHITECTURE SUMMARY
The final architecture contains exactly 40 SwiftPress application tables. Supabase-managed auth.users is not counted. The
table sequence below is the approved dependency-safe implementation order used by the Development Progress Report and
migration tasks.
    Position                                                  Application table

    1                                                         branches

    2                                                         profiles

    3                                                         shop_settings

    4                                                         services

    5                                                         coverage_tiers

    6                                                         photo_print_options

    7                                                         finishing_options

    8                                                         inventory_items

    9                                                         document_print_rates

    10                                                        book_binding_rates

    11                                                        photo_print_rates




                                                                               SwiftPress | Clean Consolidated Revision | Page 33
~~~

## Source PDF Page 34

~~~text
SwiftPress Final Consolidated System Specification v3.1


 Position                                                 Application table

 12                                                       finishing_rates

 13                                                       tarpaulin_settings

 14                                                       tarpaulin_sizes

 15                                                       tarpaulin_materials

 16                                                       tarpaulin_rates

 17                                                       tarpaulin_addon_options

 18                                                       tarpaulin_addon_rates

 19                                                       etc_baselines

 20                                                       guest_sessions

 21                                                       order_submissions

 22                                                       orders

 23                                                       order_files

 24                                                       submission_finishing_items

 25                                                       submission_tarpaulin_details

 26                                                       submission_tarpaulin_addons

 27                                                       file_analyses

 28                                                       file_page_analyses

 29                                                       submission_cost_items

 30                                                       payments

 31                                                       queue_entries

 32                                                       order_estimates

 33                                                       order_status_history

 34                                                       claim_tokens

 35                                                       release_records

 36                                                       notifications

 37                                                       push_subscriptions

 38                                                       branch_inventory

 39                                                       inventory_usage_rules




                                                                            SwiftPress | Clean Consolidated Revision | Page 34
~~~

## Source PDF Page 35

~~~text
SwiftPress Final Consolidated System Specification v3.1


    Position                                                     Application table

    40                                                           inventory_transactions




33. EXPLICITLY EXCLUDED FEATURES
SwiftPress does not include
        Scanned Document service
        AI chatbot
        Customer cancellation
        Administrative cancellation
        Manual queue drag-and-drop
        Arbitrary priority override
        Photo Studio online ordering
        Photo Studio file upload
        Photo Studio payment
        Photo Studio inventory deduction
        Photo Studio queueing
        Photo Studio automated email delivery
        Permanent reports table
        Permanent revenue table
        Permanent batches table
        Permanent low-stock-alert table
        Separate Branch Admin assignment table
        Separate branch queue-state table
        Printer-model management tables
        Folder inventory tracking
        Branch-specific Tarpaulin activation
        Custom Tarpaulin eyelet placement
        Tarpaulin pole pockets
        Custom Tarpaulin folding


34. DEVELOPMENT HANDOFF GOVERNANCE
This Version 3.1 document transfers the complete current functional contract without requiring access to earlier discussions or
superseded specification versions.

34.1 Required Handoff Sources
        Final Physical Database Schema Design Version 3.1
        SwiftPress Development Progress Report dated August 3, 2026
        Committed migrations and permanent database tests
        Repository code on the database-architecture branch

34.2 Verified Handoff State
    Item                                                         Verified state

    Completed migrations                                         19

    Implemented application tables                               33 of 40

    Permanent database tests                                     16

    Passing permanent assertions                                 1,001

    Latest verified commit                                       2fa9ab570d6ba9ff4736fbf380b7cfd2085eaa6b



                                                                                SwiftPress | Clean Consolidated Revision | Page 35
~~~

## Source PDF Page 36

~~~text
SwiftPress Final Consolidated System Specification v3.1


    Item                                                            Verified state




    Next table task                                                 claim_tokens

    Remote Supabase deployment                                      Not performed




34.3 Mandatory Governance
      Completed migrations are immutable.
      New corrections require new timestamped migrations.
      Do not reintroduce excluded features.
      Do not add Tarpaulin production duration to Standard ETC.
      Do not trust frontend totals, payment success, queue positions, order statuses, estimates, token validity, or inventory
       deductions.
      Do not deploy migrations remotely before the approved local reset, lint, test, catalog-review, and Git-review process is
       complete.


35. FINAL ACCEPTANCE STATEMENT
This Version 3.1 document is the single clean consolidated functional specification for SwiftPress. It fully replaces earlier
specification text and preserves the complete approved scope without attaching a superseded baseline.
      Single-shop, multi-branch operation
      Registered and walk-in ordering
      Five orderable services
      Photo Studio display-only behavior
      Automated File Analysis for approved services only
      Automated Cost Computation
      Immutable pricing and snapshots
      Online and counter payment workflows
      Standard and Tarpaulin queue isolation
      Tarpaulin production-window isolation
      Secure private file storage
      Secure QR/PIN claiming
      Inventory deduction and transaction recording
      Notifications and reports
      Protected atomic database workflows and future RLS enforcement
All approved features remain mandatory unless explicitly changed through the project approval process.




                                                                                    SwiftPress | Clean Consolidated Revision | Page 36
~~~
