# SwiftPress Development Progress Report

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

## V5 Physical Ink, Defaults, ETC and Customer Analysis - October 4, 2026

**LOCAL IMPLEMENTATION - AWAITING ARCHITECTURE REVIEW.** Human-approved starting
branch `database-architecture`, HEAD/origin
`cb13bbc79537db27da95adc820c26fe24aaa530a`. Initial local state was only
`?? supabase/snippets/`; its existing SQL snippet remains untouched.

New files: `supabase/migrations/20261004120000_v5_physical_ink_etc_defaults_correction.sql`
and `supabase/tests/database/197_v5_physical_ink_etc_defaults_correction.test.sql`.
V4 migrations remain byte-identical; the public base-table contract remains 40.
No analyzer, pricing, payment, claim-token, queue fairness, Storage or Azure
deployment change is included. No Git write or hosted mutation was performed.

V5 materializes approved provisional defaults and custom provenance in existing
rule JSON, preserves sensible V4 custom values, and replaces invalid legacy
estimates. Blank new estimate inputs select defaults; invalid nonblank inputs
reject. Page ink uses fixed four-tier physical magnitudes, Colored actual/scanned
uses equal provisional CMYK including Black, and monochrome remains Black only.
Book, Photo and Tarpaulin retain their approved locked production quantities.
Stock remains pooled mL; counted openings, atomic cutover, exact selected-unit
conversion, existing containers and historical ledger/snapshot preservation remain.

The authoritative ETC paths now use B&W 6 seconds/page, Colored/Book 12 seconds/page,
and Photo preparation 420 seconds plus 90 seconds/package set, with the approved
loose-piece times and once-order add-ons. The protected expected-state Photo ETC
editor updates that same configuration. Tarpaulin's one-day window is unchanged.
Registered and Guest analysis share the approved Page Content/Color on Page wording.
The specification's `V5 Physical Ink, Defaults, ETC and Customer Analysis` amendment
records exact values, arithmetic, provisional assumptions and Human/shop facts.

Local verification preserves QA data: `npx supabase migration up --local` applied
the additive migration; final migration source was also executed with its terminal
`COMMIT` replaced by `ROLLBACK`, followed by the final local Photo RPC replacement.
The requested full reset was rejected by automatic approval review; the Human
explicitly chose additive verification instead. No database reset was performed.

Focused SQL verification uses UTF-8 source piped to
`docker exec -i supabase_db_swiftpress psql -U postgres -d postgres -v ON_ERROR_STOP=1 -At`.
Each suite rolls back its fixtures. All 12 pass, totaling **953 assertions**:

| Test | Assertions |
| --- | ---: |
| 051 | 68 |
| 053 | 63 |
| 075 | 72 |
| 153 | 64 |
| 166 | 60 |
| 178 | 43 |
| 183 | 104 |
| 193 | 35 |
| 194 | 43 |
| 195 | 185 |
| 196 | 88 |
| 197 | 128 |

The original 1,049 total was an arithmetic reporting error: the original suites
summed to 949. This correction adds four Photo ETC security checks in Test 183,
bringing the aggregate to 953; only the affected suites were rerun.

Only superseded ETC/calibration/metadata expectations were updated in Tests 051,
075, 183, 195 and 196. Tests 193/194 are unchanged; Photo paper still deducts
0.6000 and leaves 99.4000 from 100.0000.

`node --test --test-isolation=none lib/inventory/physical-inventory-configuration.test.mjs lib/order/registered-customer-colored-print.test.mjs lib/order/registered-customer-photo-print.test.mjs`
passes 37 tests. The parameterized-route B&W helper is run with
`node -e "import('./app/order/draft/%5BsubmissionId%5D/analysis/bw-page-base-analysis-label.test.mjs')"`
and passes nine tests. `npx tsc --noEmit`, `npm run lint`, `npm run build` and
`git diff --check` pass. The build generates all 47 static pages, using only local
public Supabase configuration in process memory; no environment file was changed.
Catalog checks confirm 40 tables, 17 existing RLS-enabled tables, internal V5
helpers unavailable to browser roles, and no temporary CREATE/SET/INHERIT owner
authority. Baseline Supabase administration memberships are preserved.

Architecture review, independent verification when requested, Human browser QA,
Human Git closure and application-first/database-second hosted release remain
separate. This entry does not approve its own implementation.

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
Pre-migration unlocked drafts with generic Folder retain their selection and
quantity. Once physical finishing availability appears, resaving or recalculating
requires an explicit Short or Long choice; no size or price is inferred.
Locked historical snapshots remain unchanged.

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


### Architecture correction pass 1 ? October 3, 2026

Implemented locally only; awaiting ChatGPT Architecture re-review. The intentionally
dirty package was preserved on `module-inventory-finishing-corrections`; HEAD and
`origin/database-architecture` remain `81fffac145b91cd46d5d1fbe73550b859676d2aa`.
No staged changes, Git writes, deployment or hosted mutations occurred.

Both Manual Adjustment forms now offer Base and configured Reporting/Package units.
Current trusted server inventory metadata determines conversion using exact arithmetic;
the resulting Base magnitude must be whole, with no rounding. Sign is applied after
conversion. Threshold remains Base-only; Restock behavior is preserved.
Normalization rejects nonzero stock without ledger provenance, retaining mismatch
rejection, exact coherent-ledger System reconciliation and zero-stock threshold-only
normalization. Black rules and transactions identify `black_coverage_provisional`;
only C/M/Y use `equal_cmy_per_channel`. Physical model validation preserves atomic
cutover and equal C/M/Y calibration. Release metadata constructs semantic keys once
and excludes ink-specific claims from paper and physical finishing deductions.

Fresh CLI 2.116.0 `supabase db reset --local` succeeded; both new migrations applied
in order. Catalog has exactly 40 public base tables. Protected ownership/search paths,
strict System constraints and browser stock-write denial pass.

| Test | Pass / assertions |
| --- | ---: |
| 012 | 62/62 |
| 023 | 93/93 |
| 050 | 30/30 |
| 051 | 68/68 |
| 059 | 95/95 |
| 065 | 21/21 |
| 156 | 51/51 |
| 157 | 77/77 |
| 184 | 74/74 |
| 185 | 77/77 |
| 193 (unchanged) | 35/35 |
| 194 (unchanged) | 43/43 |
| 195 | 179/179 |

Required tests: 905/905. Supabase CLI ran Tests 012?194 successfully; the first Test
195 run stopped after 155 passing assertions on a newly added source-lookup assertion.
That assertion was corrected. A subsequent CLI connection timed out; direct local
Docker `psql` completed every required file, including Test 195 with no failure or
SQL error and a complete TAP plan. Separate unchanged Test 049 remains 80/83,
failing only assertions 20, 25 and 29 as previously recorded.

TypeScript and focused ESLint pass. New adjustment-action tests pass 18/18; existing
Colored/shared analysis parser tests pass 5/5 (23/23 together). Direct B&W/Colored
finishing parser checks pass 15/15 across all six physical variants, duplicate
availability rejection, generic Folder exclusion and fractional quantity rejection. Existing Guest
regression remains 30/33 with the same stale label/navigation assertions on unchanged
source. The single production build compiled and completed TypeScript, then failed
prerendering `/branch-selection` and `/staff/colored-print` with:
`Supabase public environment variables are not configured.` No environment values
were fabricated. `git diff --check` passes.

Exactly these files changed during this correction pass (the pre-existing package
manifest below is broader):

- `app/staff/inventory/actions.ts`
- `app/staff/inventory/inventory-restock-card.tsx`
- `app/super-admin/inventory/actions.ts`
- `components/super-admin/inventory-administration.tsx`
- `lib/staff/inventory-adjustment-actions.test.mjs` (new)
- `supabase/migrations/20261002121000_correct_inventory_finishing_semantics.sql`
- `supabase/tests/database/195_inventory_finishing_semantics_correction.test.sql`
- `AGENTS.md`
- `docs/architecture/physical-database-schema.md`
- `docs/development-progress.md`
- `docs/vertical-implementation-plan.md`

File hashes confirm that the analyzer, Tests 193/194, applied Lamination/Tarpaulin
migrations, package files, queue/payment/file-removal/recovery, CSS and navigation
were preserved. Final intentionally dirty working-tree manifest:

```text
 M AGENTS.md
 M app/guest/order/draft/[submissionId]/configuration/actions.ts
 M app/guest/order/draft/[submissionId]/configuration/bw-print-form.tsx
 M app/guest/order/draft/[submissionId]/configuration/colored-print-form.tsx
 M app/order/draft/[submissionId]/configuration/actions.ts
 M app/order/draft/[submissionId]/configuration/bw-print-configuration-form.tsx
 M app/staff/inventory-transactions/page.tsx
 M app/staff/inventory/actions.ts
 M app/staff/inventory/inventory-restock-card.tsx
 M app/staff/reports/page.tsx
 M app/super-admin/configuration/actions.ts
 M app/super-admin/inventory/actions.ts
 M app/super-admin/inventory/page.tsx
 M app/super-admin/reports/export/route.ts
 M app/super-admin/reports/print/page.tsx
 M components/super-admin/inventory-administration.tsx
 M components/super-admin/reporting-and-export.tsx
 M docs/architecture/physical-database-schema.md
 M docs/development-progress.md
 M docs/vertical-implementation-plan.md
 M lib/order/registered-customer-bw-print.ts
 M lib/order/registered-customer-colored-print.test.mjs
 M lib/order/registered-customer-colored-print.ts
 M lib/staff/branch-admin-reports.ts
 M lib/super-admin/global-configuration.ts
 M lib/super-admin/inventory-administration.ts
 M lib/super-admin/reporting-and-export.ts
 M supabase/tests/database/012_submission_cost_items.test.sql
 M supabase/tests/database/023_inventory_transactions.test.sql
 M supabase/tests/database/050_registered_customer_book_binding_vertical.test.sql
 M supabase/tests/database/051_registered_customer_bw_print_vertical.test.sql
 M supabase/tests/database/059_registered_customer_colored_print_vertical.test.sql
 M supabase/tests/database/065_authorized_branch_inventory_restock.test.sql
 M supabase/tests/database/156_branch_admin_inventory_transactions.test.sql
 M supabase/tests/database/157_branch_admin_reports.test.sql
 M supabase/tests/database/169_guest_colored_cost_integration.test.sql
 M supabase/tests/database/184_super_admin_inventory_administration.test.sql
 M supabase/tests/database/185_super_admin_reporting_and_export.test.sql
?? components/order/finishing-selection.tsx
?? components/super-admin/physical-ink-cutover.tsx
?? lib/order/finishing-semantics.ts
?? lib/staff/inventory-adjustment-actions.test.mjs
?? supabase/migrations/20261002120000_extend_inventory_finishing_enum_contract.sql
?? supabase/migrations/20261002121000_correct_inventory_finishing_semantics.sql
?? supabase/tests/database/195_inventory_finishing_semantics_correction.test.sql
```

### Local implementation evidence — October 2, 2026

Local Supabase CLI 2.116.0 reset applied every migration successfully, including
both additive correction migrations. Final focused verification ran all 27 tests:
1,605 assertions, 1,602 passed, three failed, all within unchanged Test 049.
The other 26 files passed all 1,522 assertions. Individual results:

| Permanent test | Assertions | Result |
| --- | ---: | --- |
| 007 | 59 | PASS |
| 012 | 62 | PASS |
| 021 | 48 | PASS |
| 022 | 87 | PASS |
| 023 | 93 | PASS |
| 025 | 36 | PASS |
| 026 | 38 | PASS |
| 049 | 83 | 80/83; fails 20, 25, 29 |
| 050 | 30 | PASS |
| 051 | 68 | PASS |
| 059 | 95 | PASS |
| 065 | 21 | PASS |
| 156 | 51 | PASS |
| 157 | 77 | PASS |
| 160 | 46 | PASS |
| 168 | 49 | PASS |
| 169 | 52 | PASS |
| 173 | 8 | PASS |
| 174 | 30 | PASS |
| 176 | 41 | PASS |
| 177 | 34 | PASS |
| 183 | 104 | PASS |
| 184 | 74 | PASS |
| 185 | 77 | PASS |
| 193 | 35 | PASS |
| 194 | 43 | PASS |
| 195 | 168 | PASS |

Test 049 assertions 20/25/29 retain outdated cumulative privilege assumptions.
Pre-existing migration `20260916131000_integrate_guest_analysis_configuration.sql`
lines 1373–1374 grants the configuration owner narrow AFA reads; lines 3938–3939
grants Photo configuration money/snapshot updates. This package does not change
those grants or Test 049. The failures remain disclosed for Architecture.
Tests 050/051/059/065/169 received narrow current-contract fixture/assertion updates
for retired inventory, six variants, whole Human restocks, and Long Folder stock.
Test 012 also isolates its Tarpaulin size/rate fixtures from current seed identities.
Test 193 and Test 194 are unchanged (35/35 and 43/43).

TypeScript passed. Focused ESLint passed for the changed TS/TSX files. The affected
Colored parser suite passed 3/3. An isolated authenticated CSV-route check passed:
negative System Adjustment is exported numerically and reconciles net movement.
The existing Guest regression suite has 30/33 passing; three stale label/navigation
assertions concern unchanged source. Existing Registered RPC diagnostics has 3/6
passing; failures concern its missing Tarpaulin mock and old webhook RPC name in
unchanged source. These suites were preserved, rather than changing unrelated flow.

The single production build compiled and completed TypeScript, then failed during
prerendering `/account` and `/staff/bw-print`: `Supabase public environment variables
are not configured.` No deployment or browser acceptance is claimed.
Catalog verification returned 40 public base tables, all six new functions owned
by safe `swiftpress_inventory_finishing_owner` with SECURITY DEFINER and exact
`search_path=pg_catalog`, zero unsafe persistent memberships and no remaining
public-schema CREATE privilege for that owner. Test 195 verifies browser stock-write
denial, internal EXECUTE boundaries and Super Admin cutover role enforcement.

Exact local change manifest (38 modified, 6 created):

- `AGENTS.md`
- `app/guest/order/draft/[submissionId]/configuration/actions.ts`
- `app/guest/order/draft/[submissionId]/configuration/bw-print-form.tsx`
- `app/guest/order/draft/[submissionId]/configuration/colored-print-form.tsx`
- `app/order/draft/[submissionId]/configuration/actions.ts`
- `app/order/draft/[submissionId]/configuration/bw-print-configuration-form.tsx`
- `app/staff/inventory-transactions/page.tsx`
- `app/staff/inventory/actions.ts`
- `app/staff/inventory/inventory-restock-card.tsx`
- `app/staff/reports/page.tsx`
- `app/super-admin/configuration/actions.ts`
- `app/super-admin/inventory/actions.ts`
- `app/super-admin/inventory/page.tsx`
- `app/super-admin/reports/export/route.ts`
- `app/super-admin/reports/print/page.tsx`
- `components/super-admin/inventory-administration.tsx`
- `components/super-admin/reporting-and-export.tsx`
- `docs/architecture/physical-database-schema.md`
- `docs/development-progress.md`
- `docs/vertical-implementation-plan.md`
- `lib/order/registered-customer-bw-print.ts`
- `lib/order/registered-customer-colored-print.test.mjs`
- `lib/order/registered-customer-colored-print.ts`
- `lib/staff/branch-admin-reports.ts`
- `lib/super-admin/global-configuration.ts`
- `lib/super-admin/inventory-administration.ts`
- `lib/super-admin/reporting-and-export.ts`
- `supabase/tests/database/012_submission_cost_items.test.sql`
- `supabase/tests/database/023_inventory_transactions.test.sql`
- `supabase/tests/database/050_registered_customer_book_binding_vertical.test.sql`
- `supabase/tests/database/051_registered_customer_bw_print_vertical.test.sql`
- `supabase/tests/database/059_registered_customer_colored_print_vertical.test.sql`
- `supabase/tests/database/065_authorized_branch_inventory_restock.test.sql`
- `supabase/tests/database/156_branch_admin_inventory_transactions.test.sql`
- `supabase/tests/database/157_branch_admin_reports.test.sql`
- `supabase/tests/database/169_guest_colored_cost_integration.test.sql`
- `supabase/tests/database/184_super_admin_inventory_administration.test.sql`
- `supabase/tests/database/185_super_admin_reporting_and_export.test.sql`
- `components/order/finishing-selection.tsx`
- `components/super-admin/physical-ink-cutover.tsx`
- `lib/order/finishing-semantics.ts`
- `supabase/migrations/20261002120000_extend_inventory_finishing_enum_contract.sql`
- `supabase/migrations/20261002121000_correct_inventory_finishing_semantics.sql`
- `supabase/tests/database/195_inventory_finishing_semantics_correction.test.sql`

Git inspection confirms the starting branch and HEAD are unchanged, nothing is
staged, and diff whitespace checks pass. Applied migrations, analyzer source,
package files and protected Tests 193/194 are unchanged. No Git write, GitHub
mutation, hosted Supabase mutation, Vercel deployment/mutation or Azure mutation
was performed. This is implementation evidence for Architecture review, not
independent verification or Human-controlled Git/deployment closure.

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

## Branch Admin Standard Queue Production QA Correction — September 30, 2026

**VERIFIED AND HOSTED IN `cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7`**. Production QA after deployed
commit `deaf16bb6540a006b674ba02c45d3dbdd934e240` exposed two defects.
The Confirmed Orders list ordered and paginated by `created_at` before
overlaying effective Standard Queue #. Separately, a correctly projected
Queue #1 failed protected Start Processing with SQLSTATE `23505` on
`queue_active_branch_lane_position_uidx` during same-lane position
normalization. Protected mutation eligibility independently selected that same
order; Standard capacity was 3 with 0 in use. The transaction rolled back,
preserving the Confirmed order. A direct SQL Editor diagnostic call to protected
`public.swiftpress_order_duration_seconds(uuid)` returned SQLSTATE `42501`,
`permission denied for function swiftpress_order_duration_seconds`, because
that diagnostic execution context lacked direct `EXECUTE` authority. This was
diagnostic context only. The actual Branch Admin Start Processing failure was
SQLSTATE `23505`, `duplicate key value violates unique constraint
queue_active_branch_lane_position_uidx`, inside
`public.swiftpress_start_next_standard_order(uuid,text)` during active Standard
same-lane queue-position normalization; rollback preserved the target order as
Confirmed. The helper remains protected.

The additive hosted migration
`20260930073000_branch_admin_standard_queue_production_qa_correction.sql`
replaces the unsafe fixed-offset normalization with ascending row-by-row
normalization and orders Confirmed database results by the existing protected
effective Standard schedule before `LIMIT/OFFSET`. Tarpaulin remains a separate
lane with its persisted position. Human local verification passed Test 188
(87/87), Test 187 (37/37), Test 153 (64/64), Test 159 (53/53), TypeScript,
production build, and `git diff --check`. Neither corrected function has a
database-lint finding; overall lint remains nonzero only for the unrelated
`public.release_registered_customer_file_analysis_attempt`
`pg_catalog.greatest(...)` baseline finding. Independent source, security, and
eight-path scope review found no defect. The verifier's build and database
execution was blocked by its environment; the Human Technical Lead completed
those checks successfully and considers verification complete. The complete
repository test suite is not claimed as green. This prior correction is integrated into `database-architecture`; its migration is
hosted and Vercel production is READY on `cee6c0c0be04ec3bbbaa30d08dcf7d0aae84aaa7`.
Renewed production QA found the Order Detail projection follow-up above.

## Branch Admin Effective Standard Queue QA Defect — September 29, 2026

**INDEPENDENTLY VERIFIED LOCALLY / AWAITING HUMAN GIT INTEGRATION.**
Production QA found that staff views presented raw persisted
`queue_entries.position` as effective production priority even when protected
Start Processing selected a different Walk-in order. The Human-approved
correction adds `get_branch_standard_queue_schedule()` as a protected,
branch-scoped effective schedule and makes staff UI consume its Queue # and
start eligibility. Walk-ins remain FIFO ahead of waiting Registered orders,
with one earliest Registered turn after five consecutive Walk-in starts.
The existing Start Processing engine is preserved. No application table is
added; the 40-table contract remains. Permanent Test 187 is added because
Test 186 belongs to the parallel customer file-removal work.

Local verification completed with these results:

- clean local Supabase reset: PASS;
- migration
  `20260929230000_branch_admin_effective_standard_queue_projection.sql`:
  applied successfully in the clean local reset;
- Permanent Test 187: PASS — 37/37;
- Permanent Test 153: PASS — 64/64;
- Permanent Test 159: PASS — 53/53;
- production build: PASS;
- TypeScript: PASS;
- focused ESLint: PASS;
- `git diff --check`: PASS; and
- `get_branch_standard_queue_schedule()`: no database-lint finding.

LUNA independently verified the exact 11-path package boundary, unstaged
state, and review-patch identity/boundary: PASS. Architecture/security review,
queue-algorithm review, TypeScript, focused ESLint, production build, Test 187
(37/37), Test 153 (64/64), and Test 159 (53/53) all passed. No hosted
deployment or hosted database application occurred.

`supabase db lint --local --fail-on error` remains nonzero only because of the
pre-existing, out-of-scope `public.release_registered_customer_file_analysis_attempt`
`pg_catalog.greatest(...)` lint error. The complete permanent pgTAP suite is
not claimed as PASS: an earlier run exposed unrelated historical/baseline
failures and is not acceptance evidence for this queue package. This local
correction has not been staged, committed, pushed, merged, deployed, or applied
to hosted Supabase, Vercel, or Azure.

> **Current-state precedence:** This document intentionally retains historical
> package records. Older sections describe the verified project state at the
> time each package was completed. When an older section says a capability is
> not implemented, not committed, not pushed, or not deployed, use the newest
> Current Verified Project Checkpoint and newer committed repository evidence
> for the present project state.

## Current Verified Project Checkpoint — September 7, 2026

- Current phase:
  Phase 3 — Post-Table Database Implementation
- Current delivery approach:
  Vertical Implementation
- Current functional-module focus:
  Registered Customer customer-side service closure
- Registered-Customer customer-side orderable-service development:
  complete across all five approved services
- Most recently completed service branch:
  `module-tarpaulin-print`
- Tarpaulin functional implementation checkpoint:
  `c31850fe0347b77979258c9c3655441d6e952ecc`
- Tarpaulin implementation commit:
  `feat: complete registered customer tarpaulin print vertical`
- Current integration/deployment branch:
  `database-architecture`
- Tarpaulin integration:
  PASS — fast-forward
- Current integration HEAD:
  `faa3f185f44e855d517acb8f3c4656a22c73b605`
- Current integration HEAD commit:
  `chore: pin supabase cli to 2.116.0`
- Tarpaulin functional implementation checkpoint remains:
  `c31850fe0347b77979258c9c3655441d6e952ecc`
- Public SwiftPress application tables:
  exactly `40`
- Tarpaulin completion migration:
  `20260906160442_complete_registered_customer_tarpaulin_print.sql`
- Hosted Tarpaulin migration deployment:
  PASS
- Hosted migration occurrence:
  exactly once
- Tarpaulin permanent database test:
  `076_registered_customer_tarpaulin_vertical.test.sql`
- Tarpaulin layout-revision columns on `order_files`:
  `11`
- Tarpaulin revision index:
  `tarpaulin_revision_object_uidx`
- Active Tarpaulin sizes:
  `21`
- Active Tarpaulin materials:
  `3`
- Active Tarpaulin fixed rates:
  `63`
- Active Tarpaulin add-ons:
  `4`
- Default Tarpaulin material:
  `13 oz Standard Scrim Vinyl`
- Hosted expected Tarpaulin/shared target functions:
  `27`
- Hosted missing expected functions:
  `0`
- Hosted wrong target function owners:
  `0`
- Tarpaulin migration-specific RLS policies:
  `13`
- Hosted temporary owner-role schema CREATE privileges:
  revoked
- Hosted temporary postgres SET-role memberships:
  revoked
- Successful hosted Supabase CLI:
  `2.116.0`
- Hosted Tarpaulin deployment authentication:
  database-password path
- Repository Supabase CLI baseline hardening:
  COMPLETE
- Repository Supabase CLI exact pin:
  `2.116.0`
- Supabase CLI tooling commit:
  `faa3f185f44e855d517acb8f3c4656a22c73b605`
- Azure validator image:
  `swiftpressstgspkntz.azurecr.io/swiftpress-file-validator:c31850f`
- Azure validator digest:
  `sha256:25c705413638fae2165c8213d2bc1beeef3f18e34a69bb990f7f632d1aab3fa0`
- Azure validator ready revision:
  `ca-swiftpress-validator-stg--0000001`
- Azure validator `/healthz`:
  PASS
- Vercel staging project:
  `swiftpress-staging`
- Current Vercel source branch:
  `database-architecture`
- Current Vercel source SHA:
  `faa3f185f44e855d517acb8f3c4656a22c73b605`
- Current Vercel deployment:
  `dpl_DgGwExdkTCjz3nAPoM4M7sZjZnge`
- Current Vercel deployment state:
  READY
- Tarpaulin functional implementation SHA:
  `c31850fe0347b77979258c9c3655441d6e952ecc`
- Human local Tarpaulin customer-side browser QA:
  PASS
- Human hosted Tarpaulin customer-side browser QA:
  PASS
- Hosted direct JPG canonical-completion regression:
  PASS
- Hosted one-page/design validation:
  PASS
- Hosted multi-page PDF rejection:
  PASS
- Hosted secure canonical viewer:
  PASS
- Hosted PayMongo TEST / GCash payment:
  PASS
- Hosted signed PayMongo webhook:
  HTTP `200`
- Hosted customer Order Details:
  PASS
- Hosted Layout / Design customer pre-staff workflow:
  PASS
- Fresh hosted runtime error group during accepted QA:
  none
- Tarpaulin Branch Admin Human Browser QA:
  DEFERRED to collective Branch Admin module QA
- Registered-Customer Book Binding:
  complete and frozen for its accepted scope
- Registered-Customer B&W Print:
  complete and frozen for its accepted scope
- Registered-Customer Colored Print:
  complete and frozen for its accepted scope
- Registered-Customer Photo Print:
  complete and frozen for its accepted scope
- Registered-Customer Tarpaulin Printing:
  functionally implemented, hosted, and customer-QA accepted;
  not yet fully frozen because Branch Admin Human QA remains deferred
- Guest/Walk-in:
  incomplete
- Complete Branch Admin module:
  incomplete
- Collective Branch Admin Human QA:
  future work
- Super Admin:
  incomplete
- Consolidated reporting:
  incomplete
- Final complete-system security/accessibility/acceptance:
  future work

Current Tarpaulin closure wording:

`FUNCTIONALLY IMPLEMENTED, HOSTED, AND CUSTOMER-QA ACCEPTED — BRANCH ADMIN HUMAN QA DEFERRED TO COLLECTIVE BRANCH ADMIN MODULE QA`

The September 5, 2026 checkpoint below is retained as historical Photo Print
closure context.

## Registered-Customer Tarpaulin Printing Vertical Closure — September 7, 2026

### Status

`FUNCTIONALLY IMPLEMENTED — INTEGRATED — HOSTED — CUSTOMER-QA ACCEPTED — BRANCH ADMIN HUMAN QA DEFERRED`

Registered-Customer Tarpaulin Printing is closed for its approved customer-side
scope.

It must not yet be described as fully frozen or fully production-accepted
because Branch Admin Human Browser QA remains intentionally deferred.

### Service Contract

Service code:

`tarpaulin_printing`

Eligibility:

- Registered Customers only
- Guest/Walk-in forbidden

Processing model:

- validation-only
- no AFA
- separate Tarpaulin queue lane
- production-window estimate model

File contract:

- exactly one uploaded file/design
- exactly one printable page/design
- PDF
- DOCX
- PNG
- JPG
- JPEG
- maximum 100 MiB

Multi-page PDF or DOCX is rejected.

Pure-text content is not itself invalid.

### Canonical Production Artifact

Original customer bytes remain private immutable provenance.

Direct PDF:

validated original PDF
→ canonical production artifact.

PNG/JPG/JPEG:

validated original image
→ canonical production artifact.

For direct PDF/images:

canonical SHA equals the trusted validated file SHA.

DOCX:

private immutable original
→ LibreOffice conversion
→ generated PDF
→ customer review
→ canonical production artifact.

Proceed locks the canonical production artifact.

Tarpaulin remains outside AFA.

### Current Dimensions and Sizes

Measurement unit:

`ft`

Minimum dimensions:

`1 × 1 ft`

Maximum normalized dimensions:

`10 × 25 ft`

Dimension increment:

`1 ft`

Minimum billable area:

`1 sq ft`

Maximum quantity:

`10`

Recommended resolution:

`150 DPI`

Production-day basis:

`calendar_days`

Current active size count:

`21`

Supported normalized sizes:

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

Only active configured sizes may be selected.

The normalized short-side × long-side pair is the pricing identity.

The customer's selected width × height orientation remains preserved
separately.

### Materials and Pricing

Active materials:

- 10 oz Economy Vinyl
- 13 oz Standard Scrim Vinyl
- 15 oz Heavy-Duty Vinyl

Default material:

`13 oz Standard Scrim Vinyl`

Current active fixed rate records:

`63`

Tarpaulin checkout uses explicit stored size/material rates.

Runtime material percentage multiplication is forbidden.

Rate interpolation is forbidden.

### Quantity

Minimum:

`1`

Maximum:

`10`

Quantity represents identical copies of the same:

- design
- dimensions
- material
- finishing configuration

Different designs, sizes, or materials require separate orders.

### Eyelets

Four Corner Eyelets:

- default
- PHP 0 customer charge
- four physically installed per Tarpaulin

Perimeter Eyelets:

- optional
- approximately every 2 linear feet

Perimeter:

`2 × (width + height)`

Installed eyelets per Tarpaulin:

`max(4, ceil(perimeter / 2))`

Only installed eyelets beyond the included four are charged.

Charge:

`additional eyelets × quantity × PHP 5`

All physically installed eyelets consume inventory.

Custom placement is not supported.

### Hemming

Default:

No Hemming.

Optional:

All-Side Hemming.

Rate:

`PHP 10 per linear foot`

Charge basis:

`perimeter × quantity × PHP 10`

Pole pockets are not supported.

Custom folding is not supported.

### Layout / Design

Rate:

`PHP 300`

Charging basis:

once per submission.

The Layout / Design fee does not multiply by quantity.

Workflow:

1. Customer configures the Tarpaulin order.
2. Customer pays first.
3. Order becomes Confirmed.
4. Authorized Branch Admin creates or uploads the protected revised artwork.
5. Customer reviews the exact revision.
6. Customer approves the exact revision version and SHA.
7. The approved revision becomes the production canonical artifact.
8. Production may begin.

Before exact customer approval:

Start Processing remains blocked.

Staff revision formats are limited to:

- PDF
- PNG
- JPEG

DOCX is not a staff revision format.

### Production Window

Print-ready:

1 calendar day from successful payment / Confirmed baseline.

Layout / Design before customer approval:

estimate unavailable.

Customer-facing reason:

`Awaiting customer approval of revised artwork`

Layout / Design after exact approval:

- earliest:
  approval + 1 calendar day
- latest:
  approval + 2 calendar days

Tarpaulin production never contributes to Standard Queue ETC.

Rush service is not implemented.

### Inventory

Current Tarpaulin physical inventory items:

- 10 oz Economy Vinyl — square foot
- 13 oz Standard Scrim Vinyl — square foot
- 15 oz Heavy-Duty Vinyl — square foot
- Tarpaulin Eyelets / Grommets — piece
- Banner Hem Tape — linear foot
- Large-Format Eco-Solvent Ink Allowance — milliliter

Vinyl usage:

printed square-foot area.

Eyelet usage:

all physically installed eyelets.

Hem-tape usage:

hemmed perimeter.

Current ink allowance:

`1.0 mL per printed square foot`

Layout / Design consumes no physical inventory.

Roll conversion remains excluded until actual roll dimensions are approved.

### Initial Browser Defect and Bounded Repair

Initial Human Browser QA exposed one bounded direct-image canonical-completion
defect.

A fresh Tarpaulin PNG/JPG/JPEG could reach validation-valid state while
canonical SHA identity remained absent.

The bounded repair preserved the approved trust boundary:

- direct Tarpaulin images became canonical-required
- validator revalidated the private source
- trusted validator/backend recorded canonical completion
- canonical SHA equals trusted validated direct-image SHA
- historical valid/canonical-null state can reconcile
- customer browser has no canonical-write authority
- Continue remains disabled until canonical completion is verified

Focused repair verification passed.

Human local customer-side Tarpaulin QA then passed.

### Git Closure

Development branch:

`module-tarpaulin-print`

Integrated commit:

`c31850fe0347b77979258c9c3655441d6e952ecc`

Commit:

`feat: complete registered customer tarpaulin print vertical`

Integration branch:

`database-architecture`

Integration:

fast-forward PASS

### Hosted Database Closure

Migration:

`20260906160442_complete_registered_customer_tarpaulin_print.sql`

Permanent Test:

`076_registered_customer_tarpaulin_vertical.test.sql`

Public application tables:

exactly `40`

No 41st application table was introduced.

Hosted postdeployment verification confirmed:

- migration applied exactly once
- 40 application tables
- 11 Tarpaulin revision columns
- `tarpaulin_revision_object_uidx` present
- 21 active sizes
- 3 active materials
- 63 active rates
- 4 active add-ons
- 13 oz Standard Scrim Vinyl default
- 27 expected target functions
- no missing target functions
- no wrong target function owners
- 13 migration-specific RLS policies
- temporary owner-role CREATE privileges revoked
- temporary postgres SET-role memberships revoked

### Hosted Supabase CLI Resolution

The project-local Supabase CLI 2.109.1 exposed an affected passwordless
temporary-login-role / RESET ROLE interaction during the Tarpaulin migration.

Failed deployment attempts remained transactional.

Rollback verification confirmed no hosted Tarpaulin residue after those failed
attempts.

The migration was not modified.

No compensating migration was created.

The successful hosted deployment used:

`Supabase CLI 2.116.0`

through the database-password authentication path.

Repository Supabase CLI tooling hardening was subsequently completed.

Tooling commit:

`faa3f185f44e855d517acb8f3c4656a22c73b605`

The repository now pins exact:

`Supabase CLI 2.116.0`

through both `package.json` and `package-lock.json`.

### Azure Validator Deployment

Validator image:

`swiftpressstgspkntz.azurecr.io/swiftpress-file-validator:c31850f`

Digest:

`sha256:25c705413638fae2165c8213d2bc1beeef3f18e34a69bb990f7f632d1aab3fa0`

Container App:

`ca-swiftpress-validator-stg`

Ready revision:

`ca-swiftpress-validator-stg--0000001`

Health:

`/healthz`
→ `status=ok`
→ PASS

Existing CPU, memory, scaling, ingress, target port, managed identity,
environment-variable names, and secret names were preserved.

### Vercel Hosted State

Project:

`swiftpress-staging`

Deployment source branch:

`database-architecture`

Deployment source SHA:

`c31850fe0347b77979258c9c3655441d6e952ecc`

Deployment state:

READY

The project remains:

`STAGING / PRE-PRODUCTION`

### Hosted Customer Acceptance

Hosted Registered-Customer Tarpaulin customer QA:

PASS

Verified:

- service selection
- fresh direct JPG upload
- trusted direct-image canonical completion
- configuration
- authoritative fixed pricing
- Review
- Proceed
- secure canonical viewer
- PayMongo TEST / GCash payment
- signed PayMongo webhook HTTP 200
- Confirmed order
- customer Order Details
- print-ready production estimate

Multi-page validation:

PASS

A three-page PDF was correctly rejected because Tarpaulin accepts exactly one
printable page/design.

The rejection was not caused by text-only content.

Layout / Design customer flow:

PASS

Verified:

- PHP 300 charged once
- payment completed
- order became Confirmed
- revised-artwork approval wait state displayed
- production remained blocked pending approval

Fresh accepted hosted QA runtime window:

no runtime-error group.

### Branch Admin Human QA

Branch Admin Human Browser QA:

`DEFERRED`

This is an explicit Human Technical Lead decision.

It must not be rewritten as PASS.

The future collective Branch Admin QA will cover all five services and must
include:

- branch isolation
- queue visibility
- inventory
- Start Processing
- Ready for Claiming
- QR/PIN release
- Completed lifecycle
- service-specific staff actions
- Tarpaulin print-ready lifecycle
- Tarpaulin staff revision upload
- exact customer revision approval
- production unlock after approval

### Closure Decision

Registered-Customer Tarpaulin Printing is:

`FUNCTIONALLY IMPLEMENTED, HOSTED, AND CUSTOMER-QA ACCEPTED — BRANCH ADMIN HUMAN QA DEFERRED TO COLLECTIVE BRANCH ADMIN MODULE QA`

Do not reopen the completed customer-side Tarpaulin contract without a concrete
verified regression.

## Historical Verified Project Checkpoint — September 5, 2026

- Current phase:
  Phase 3 — Post-Table Database Implementation
- Current delivery approach:
  Vertical Implementation
- Current functional-module focus:
  Registered Customer
- Completed Registered-Customer service verticals:
  Book Binding + B&W Print + Colored Print + Photo Print
- Remaining Registered-Customer orderable service:
  Tarpaulin Printing
- Most recently completed service branch:
  `module-photo-print`
- Photo Print functional implementation checkpoint:
  `df9ace33e10e91c0204e586c3f714ac25977b016`
- Photo Print implementation commit:
  `feat: complete photo print vertical`
- Integrated/deployment branch:
  `database-architecture`
- Photo Print integration:
  PASS — fast-forward
- Hosted Supabase:
  synchronized through
  `20260903201251_complete_registered_customer_photo_print.sql`
- Hosted Photo migration deployment:
  PASS
- Hosted Supabase post-deployment dry-run:
  `Remote database is up to date.`
- Public SwiftPress application tables:
  exactly `40`
- Vercel staging project:
  `swiftpress-staging`
- Vercel Photo functional deployment:
  `dpl_e4vFqJh9UHxs4EkKiPjcwUP6PKSV`
- Vercel deployment source branch:
  `database-architecture`
- Vercel deployment source functional SHA:
  `df9ace33e10e91c0204e586c3f714ac25977b016`
- Vercel deployment state:
  READY
- Approved web-application host:
  Vercel
- Approved authentication/database/private-Storage platform:
  Supabase
- Approved external Python validator/AFA compute platform:
  Microsoft Azure
- Current platform boundary:
  Azure extends Python compute only and does not replace Vercel or Supabase
- Supabase durable AFA work-state authority:
  retained
- Deprecated/rejected current compute alternatives:
  OCI / Render / Hostinger are not the approved current Python compute target
  unless a later Human Technical Lead decision explicitly changes the
  architecture 
- Human local Photo Print QA:
  PASS
- Human deployed Photo Print QA:
  PASS
- Permanent Photo Test 075:
  `72 / 72 PASS`
- Test 030:
  `36 / 36 PASS`
- Test 031:
  `41 / 41 PASS`
- Photo-focused application/parser tests:
  PASS
- TypeScript:
  PASS
- focused ESLint:
  PASS
- production build:
  PASS
- `git diff --check`:
  PASS
- Registered-Customer Book Binding:
  complete and frozen
- Registered-Customer Colored Print:
  complete and frozen
- Registered-Customer B&W Print:
  complete and frozen
- Registered-Customer Photo Print:
  complete and frozen
- B&W analyzer:
  `bw-printable-visual-v8`
- B&W pricing snapshot:
  version `4`
- Colored analyzer:
  `colored-printable-color-v5`
- Canonical DOCX/PDF production-artifact contract:
  active across Book Binding, B&W Print, and Colored Print
- Known cross-cutting application follow-up:
  explicit target-timezone formatting for customer ETC timestamps
- Known tooling follow-up:
  exact Supabase CLI package-baseline hardening
- Known P4 cross-cutting security follow-up:
  Test 044 service-role direct-table-privilege verification gap
- Test 044:
  not introduced by Photo Print and does not reopen the Photo vertical
- Required infrastructure follow-up:
  independent analyzer-worker `0 → N → 0` autoscaling
- Explicitly outside the completed service verticals:
  Tarpaulin Printing;
  Guest/Walk-in;
  complete Branch Admin module;
  Super Admin;
  consolidated reporting;
  final system-wide QA/security/accessibility/acceptance

The Photo functional implementation checkpoint remains
`df9ace33e10e91c0204e586c3f714ac25977b016` after a later documentation-only
commit advances `database-architecture`.

## Registered-Customer Photo Print Vertical Closure — September 5, 2026

### Status

`COMPLETE — FROZEN — INTEGRATED — HOSTED — DEPLOYED — HUMAN QA PASS`

### Functional Scope

Registered-Customer Photo Print is closed for its approved service scope.

Photo Print remains one top-level service:

`photo_print`

It contains two mutually exclusive internal modes:

1. Package
2. Loose Photo Print

Exactly one customer source image is accepted per submission.

Accepted source formats:

- JPG
- JPEG
- PNG

Photo Print is validation-only.

It does not enter AFA and does not create Photo file-analysis or
page-analysis rows.

### Module Git Closure

Dedicated development branch:

`module-photo-print`

Functional implementation checkpoint:

`df9ace33e10e91c0204e586c3f714ac25977b016`

Implementation commit:

`feat: complete photo print vertical`

Module implementation Git closure:

PASS

Remote `module-photo-print`:

synchronized to the implementation checkpoint

`module-colored-print`:

remained at its previous closure checkpoint and was not moved by the Photo
implementation commit.

### Hosted Database Closure

Migration:

`20260903201251_complete_registered_customer_photo_print.sql`

Hosted deployment:

PASS

Post-deployment local/remote migration synchronization:

PASS

Post-deployment dry-run:

`Remote database is up to date.`

Public application tables:

exactly `40`

The migration does not introduce a 41st application table.

### Automated Verification

Permanent Photo Test 075:

`72 / 72 PASS`

Test 030:

`36 / 36 PASS`

Test 031:

`41 / 41 PASS`

Photo-focused application/parser tests:

PASS

TypeScript:

PASS

Focused ESLint:

PASS

Production build:

PASS

`git diff --check`:

PASS

### Package Contract

1×1:

- 7 × 1×1 pieces per set
- PHP 30 per complete set

2×2:

- 4 × 2×2 pieces per set
- PHP 50 per complete set

Passport:

- 5 passport pieces per set
- PHP 50 per complete set

Combination:

- 2 × 2×2 pieces
- 6 × 1×1 pieces
- 8 physical pieces per complete set
- PHP 60 per complete set

Package quantity means complete sets.

All Package orders use:

`Matte Photo Paper`

White Background is:

- required
- included
- no surcharge
- not customer-selectable

Package editing add-ons:

- With Name — PHP 10
- Formal Attire — PHP 20
- Toga — PHP 70

Each selected add-on is charged once per order/photo, not once per set.

With Name is independent.

Formal Attire and Toga are mutually exclusive.

Valid combinations include:

- With Name
- Formal Attire
- Toga
- With Name + Formal Attire
- With Name + Toga

Invalid combinations include:

- Formal Attire + Toga
- With Name + Formal Attire + Toga

With Name requires a nonblank exact Name to Display.

The customer's entered Name to Display is preserved rather than automatically
uppercased or normalized.

### Loose Photo Print Contract

Cute — 2 × 3 in:

- Glossy — PHP 4
- Matte — PHP 5

Wallet — 2.5 × 3.5 in:

- Glossy — PHP 5
- Matte — PHP 7

3R — 3.5 × 5 in:

- Glossy — PHP 8
- Matte — PHP 10

4R — 4 × 6 in:

- Glossy — PHP 10
- Matte — PHP 12

5R — 5 × 7 in:

- Glossy — PHP 15
- Matte — PHP 18

8R — 8 × 10 in:

- Glossy — PHP 50
- Matte — PHP 70

Loose quantity means physical identical copies/pieces.

### ETC

Package ETC:

`420 + (240 × valid selected add-on count) + (45 × physical produced pieces)`

Loose ETC:

`45 × physical pieces`

Photo Print does not use generic document finishing controls.

### Customer Workflow

Photo setup uses one Photo-specific page containing:

- Package/Loose selector
- source-photo upload
- Photo configuration

Photo Print does not use:

`Upload → Analysis → Configuration`

as a document-style workflow.

When Package ↔ Loose is changed after upload:

- the uploaded source photo remains
- incompatible configuration is cleared
- the new mode's required fields must be completed

Photo Print uses a Photo-specific Review.

It does not display:

- AFA
- page coverage
- document page-count analysis
- document-analysis terminology

Proceed locks:

- Photo mode
- source-file identity
- authoritative Photo configuration
- quantity
- authoritative price

### Payment and Finalization

Photo Print reuses the Registered-Customer PayMongo TEST architecture in the
staging environment.

Browser return is not payment authority.

Signed PayMongo webhook/finalization remains authoritative.

Authoritative costing remains server/database controlled.

### Queue and Staff Production

Photo Print uses the Standard Queue.

Branch Admin Package production instructions expose:

- package
- sets
- package components
- total physical output
- Matte Photo Paper
- required White Background
- selected add-ons
- exact Name to Display where applicable

Branch Admin Loose production instructions expose:

- selected size
- physical dimensions
- material
- physical copies/pieces

Branch Admin can securely retrieve the original customer image through the
authorization-controlled Photo original-file route.

The original source photo remains private.

No permanent/public original-photo URL is used.

Photo completion does not itself schedule or delete the original source photo.

### Inventory

The current implementation uses provisional hidden deterministic
A4-equivalent Photo inventory consumption.

Provisional inventory items:

- A4 Matte Photo Paper
- A4 Glossy Photo Paper

Loose coefficients:

- Cute — 0.0834
- Wallet — 0.1112
- 3R — 0.2500
- 4R — 0.5000
- 5R — 0.5000
- 8R — 1.0000

Package coefficients:

- 1×1 — 0.0796
- 2×2 — 0.2000
- Passport — 0.1389
- Combination — 0.1682

These are provisional implementation coefficients.

They are not client-confirmed physical stock dimensions.

### Human Acceptance

Local Human browser QA:

PASS

Deployed Human browser QA:

PASS

The accepted Photo workflow includes:

- Package setup
- Loose Photo Print setup
- one-photo upload constraint
- Package/Loose mode switching
- Photo-specific Review
- authoritative Package add-on pricing
- Formal/Toga mutual exclusion
- With Name validation
- corrected section-heading layout
- PayMongo/order finalization
- Standard Queue
- Branch Admin production instructions
- secure original-photo retrieval
- Processing
- Ready for Claiming
- release
- Completed

### Integration and Deployment

Integration branch:

`database-architecture`

Integration type:

fast-forward

Functional implementation checkpoint:

`df9ace33e10e91c0204e586c3f714ac25977b016`

Vercel staging project:

`swiftpress-staging`

Verified Photo functional deployment:

`dpl_e4vFqJh9UHxs4EkKiPjcwUP6PKSV`

Deployment source branch:

`database-architecture`

Deployment source SHA:

`df9ace33e10e91c0204e586c3f714ac25977b016`

Deployment target:

production target of the staging project

Deployment state:

READY

Stable staging URL:

`https://swiftpress-staging.vercel.app`

Deployed Human QA:

PASS

### Separate Cross-Cutting Follow-Up

Test 044 exposes a pre-existing service-role direct-table-privilege
verification gap.

Classification:

P4 cross-cutting security verification gap.

It was not introduced by the Photo implementation and does not reopen the
completed Photo Print vertical.

### Closure Decision

Registered-Customer Photo Print is frozen for its approved scope.

Do not reopen its pricing, configuration, payment, queue, staff, inventory, or
file-handling architecture without a concrete verified regression.

## Registered-Customer Book Binding + B&W Print + Colored Print Vertical Closure — September 3, 2026

### Status

`QA PASSED FOR APPROVED THREE-SERVICE SCOPE — INTEGRATED — DEPLOYED`

### Phase

Phase 3 — Post-Table Database Implementation.

### Functional Module

Registered Customer.

### Services Closed

1. Book Binding
2. B&W Print
3. Colored Print

### Architecture Decision

Book Binding, B&W Print, and Colored Print are closed as completed
Registered-Customer service verticals for their approved scope.

Their accepted service-specific analyzer, pricing, canonical-artifact,
authoritative costing, Proceed, payment-finalization, queue, ETC, and
release/inventory contracts must not be reopened merely because later modules
are being implemented.

A later verified defect may explicitly reopen only the affected bounded
contract.

### Final Implementation Checkpoint

Development branch:

`module-colored-print`

Integrated branch:

`database-architecture`

Implementation SHA:

`7281b70470ee41608275ae846f1fd0fb3b62bfca`

Implementation commit:

`fix: close B&W post-cost lifecycle hot paths`

The development and integrated branches were synchronized at this
implementation checkpoint.

### Hosted Database Closure

Final B&W lifecycle migration:

`20260903180000_close_bw_post_cost_lifecycle.sql`

Hosted deployment:

PASS

Post-deployment migration synchronization:

PASS

Post-deployment dry-run:

`Remote database is up to date.`

Public application-table contract:

exactly `40`

### Production Deployment Closure

Production branch:

`database-architecture`

Production implementation SHA:

`7281b70470ee41608275ae846f1fd0fb3b62bfca`

Vercel deployment state:

READY

### Final B&W Root Cause

The remaining B&W post-cost lifecycle still reconstructed trusted production
facts from protected raw AFA tables after the immutable B&W V8 pricing snapshot
already existed.

Affected downstream behavior included:

- payment output guards
- trusted PayMongo finalization
- authoritative order creation
- ETC duration
- Standard queue production counts
- release production counts
- paper inventory
- physical black-toner consumption
- lamination consumption

Migration 1800 moved already-snapshotted B&W production facts to the immutable
V8 snapshot.

The correction did not:

- change the B&W analyzer
- change B&W pricing
- weaken RLS
- grant the browser raw-analysis access
- increase timeout values as a substitute for fixing the root cause
- modify Book Binding
- modify Colored Print

### Production B&W Payment Recovery

The exact previously paid PayMongo Checkout Session that had repeatedly failed
before Migration 1800 was retried once after the corrected production
deployment.

Result:

- SwiftPress webhook:
  HTTP `200`
- payment:
  `successful`
- submission:
  `converted`
- authoritative order:
  created
- order status:
  `confirmed`
- Standard queue:
  entry present
- ETC:
  `available`
- unavailable reason:
  `NULL`

No replacement payment or duplicate order was required.

### Verification Results

Focused permanent database tests:

- Test 069:
  `6 / 6 PASS`
- Test 070:
  `30 / 30 PASS`
- Test 073:
  `48 / 48 PASS`
- Test 074:
  `50 / 50 PASS`

Focused application diagnostics:

- `6 / 6 PASS`

Application verification:

- TypeScript:
  PASS
- focused ESLint:
  PASS
- `git diff --check`:
  PASS

Database reconstruction:

- local reset through Migration 1800:
  PASS

Hosted Migration 1800 preflight:

- safety/catalog checks:
  `9 / 9 PASS`
- exact dry-run:
  only Migration 1800 pending

Hosted post-push closure:

- Migration 1800 synchronization:
  PASS
- remote dry-run:
  up to date

### Security and Data Integrity

The closure preserves:

- exactly 40 public application tables
- protected RLS boundaries
- no authenticated browser direct raw-analysis authority
- registered-order protected owner remains NOLOGIN
- registered-order protected owner remains NOINHERIT
- registered-order protected owner remains NOBYPASSRLS
- protected administrative membership remains grantor-safe
- protected functions retain safe search paths
- PayMongo finalizer retains bounded `statement_timeout=60s`
- PayMongo finalization remains idempotent
- release remains idempotent
- release and inventory evidence remain durable
- blank B&W pages consume no paper
- physical `black_coverage_pct` remains the toner basis
- page-attributable lamination consumes only selected printable pieces

### Human Acceptance Boundary

Book Binding and Colored Print are human-accepted as complete service
workflows.

B&W production customer/payment verification is complete through Confirmed,
Standard queue placement, and available ETC.

A legitimate Branch Admin application/account workflow is not yet available
for a fresh production-browser B&W Processing → Ready for Claiming → Release
execution.

That staff-browser acceptance step is deferred to the Branch Admin module.

The underlying B&W lifecycle is permanently covered by Test 074, so this
administrative UI dependency does not reopen the B&W service vertical.

### Deferred Cross-Cutting Work

Separate follow-up remains for:

- explicit Philippine-timezone rendering of customer ETC timestamps
- exact Supabase CLI package-baseline hardening
- independent analyzer worker `0 → N → 0` autoscaling

### Scope Not Closed

This entry does not declare completion of:

- Registered-Customer Photo Print
- Registered-Customer Tarpaulin Printing
- Guest/Walk-in Customer
- complete Branch Admin module
- Super Admin
- consolidated reporting
- final system-wide QA
- final security acceptance
- final accessibility acceptance
- final production acceptance

### Current QA Readiness

`QA PASSED FOR APPROVED REGISTERED-CUSTOMER THREE-SERVICE SCOPE`

The next implementation package requires a fresh dependency-safe Architecture
Review.

No next module is pre-authorized by this closure entry.

## Historical Verified Project Checkpoint — August 26, 2026

- Current phase:
  Phase 3 — Post-Table Database Implementation
- Current delivery approach:
  Vertical Implementation
- Current functional module:
  Registered Customer
- Current module branch:
  `module-bw-print`
- Latest completed functional vertical:
  Registered-Customer B&W Print
- Latest completed shared correction:
  canonical DOCX/PDF production-artifact contract, B&W blank-production
  correction, and controlled Secure PDF Viewer
- Current module checkpoint commit:
  `3afb873dbfa39dd386fa645287ffcef0cd7e1246`
- Current module checkpoint commit message:
  `feat: finalize canonical document workflow and secure viewer`
- Current checkpoint implementation size:
  57 files changed;
  3,620 insertions;
  119 deletions
- Previous B&W vertical implementation commit:
  `caa68dfb8cfb1b8187fec7a2fadbcb225ab2bc20`
- Implementation push:
  PASS
- Remote module branch:
  `origin/module-bw-print`
- Local/remote synchronization:
  PASS
- Local and remote module SHA:
  `3afb873dbfa39dd386fa645287ffcef0cd7e1246`
- Current `database-architecture` Git checkpoint:
  `3074f5c7e4f1939f066792090bfcaae2ac1863f0`
- `database-architecture` remained unchanged:
  PASS
- B&W merge into `database-architecture`:
  NOT performed
- B&W Vercel deployment:
  NOT performed
- B&W hosted Supabase deployment:
  NOT performed
- Current Vercel staging branch:
  `database-architecture`
- Registered-Customer Book Binding:
  complete end-to-end for its implemented scope and human-confirmed deployed
  to the SwiftPress Vercel staging environment
- Book Binding implementation branch checkpoint:
  `module-registered-customer` at `7e323bf`
- Exact current Book Binding Vercel deployment SHA:
  not independently re-verified
- B&W analyzer:
  `bw-printable-visual-v7`
- B&W pricing snapshot:
  version `3`
- B&W blank-production correction:
  implemented and verified
- Blank source pages:
  remain represented in AFA/source page numbering but are skipped from
  printable production
- Blank-page customer price:
  PHP `0.00`
- Blank-page production consumption:
  no paper, no toner, no page-attributable per-piece finishing, and no
  per-page production ETC
- All-blank B&W submissions:
  cannot Proceed
- Customer Base Analysis label for a blank page:
  `BLANK`
- Canonical DOCX production artifact:
  validated LibreOffice-generated PDF
- Original DOCX:
  retained privately as provenance
- Direct PDF:
  uploaded PDF remains canonical
- Customer canonical viewer:
  implemented through controlled PDF.js rendering
- Customer own canonical-PDF Download:
  allowed
- Branch Admin canonical viewer:
  View and Print allowed; SwiftPress Download/Save/Save As absent
- Registered-Customer B&W DOCX viewer human QA:
  PASS
- Registered-Customer Book Binding DOCX viewer human QA:
  PASS
- Registered-Customer own-file Download human QA:
  PASS
- Branch Admin/staff viewer automated verification:
  PASS
- Branch Admin/staff final browser viewer QA:
  DEFERRED — local Cloudflare/PayMongo webhook infrastructure is not currently
  running and no legitimate finalized local order is available
- B&W historical-order branch visibility:
  implemented and browser-accepted
- `/orders` historical branch display browser acceptance:
  PASS
- Order Details branch display browser acceptance:
  PASS
- Historical order remains visible after current branch change:
  PASS
- Historical persisted order branch remains unchanged:
  PASS
- PayMongo TEST workflow:
  previously human-verified end-to-end;
  no canonical/analyzer/viewer correction modified signed-webhook payment
  authority
- Application tables:
  exactly `40`
- Repository migration files:
  `61`
- Permanent database pgTAP files:
  `58`
- Permanent assertion plan:
  `2,854`
- Test 055:
  `47 / 47 PASS`
- Test 056:
  `28 / 28 PASS`
- Test 057:
  `29 / 29 PASS`
- Test 058:
  `53 / 53 PASS`
- Test 006 after approved schema-contract expectation correction:
  `72 / 72 PASS`
- Latest complete database-suite execution:
  56 files / 2,772 assertions;
  all assertions except the then-stale Test 006 schema-column expectation
  passed, including Test 014;
  Test 006 was subsequently corrected under its approved narrow exception and
  passed `72 / 72`
- Database lint after latest canonical/privilege corrections:
  PASS
- Application-table count:
  exactly `40`
- Complete canonical-analysis resolver privilege audit:
  PASS
- Resolver-referenced columns audited:
  `22`
- Remaining missing resolver privileges:
  NONE
- Next integration constraint:
  do not merge or push `module-bw-print` into `database-architecture` before
  August 29, 2026 unless explicitly authorized by the human Technical Lead

## Canonical Production Artifact, B&W Blank Production, and Secure Viewer Closure — August 26, 2026

### Status

`IMPLEMENTED — VERIFIED — CUSTOMER HUMAN QA PASS — COMMITTED — PUSHED`

### Git Closure

Branch:

`module-bw-print`

Commit:

`3afb873dbfa39dd386fa645287ffcef0cd7e1246`

Commit message:

`feat: finalize canonical document workflow and secure viewer`

Implementation size:

- 57 files changed
- 3,620 insertions
- 119 deletions

Remote:

`origin/module-bw-print`

Local/remote SHA equality:

PASS

`database-architecture`:

`3074f5c7e4f1939f066792090bfcaae2ac1863f0`

Integration into `database-architecture`:

NOT performed

Vercel deployment of this branch:

NOT performed

Hosted Supabase migration deployment for this branch:

NOT performed

Local-only configuration:

`supabase/config.toml`

remains intentionally modified for alternate local Supabase ports and was not
included in the implementation commit.

### B&W Blank Production Correction

Migration:

`20260825130000_correct_bw_blank_production_behavior.sql`

Permanent test:

`055_bw_blank_production_correction.test.sql`

Result:

`47 / 47 PASS`

Blank B&W source pages remain represented in source/AFA state but are skipped
from printable production.

Blank pages:
- price at PHP 0.00;
- receive no visual surcharge;
- receive no logo surcharge;
- consume no production paper;
- consume no toner;
- consume no page-attributable per-piece finishing; and
- contribute no per-page production ETC.

Source page count and printable production page count are separate.

All-blank B&W submissions cannot Proceed.

Customer-facing blank Base Analysis:

`BLANK`

B&W analyzer:

`bw-printable-visual-v7`

Bold text contributes naturally to commercial layout occupancy and toner
coverage without a separate surcharge or multiplier.

### Canonical Production Artifact

Migration:

`20260825140000_create_canonical_production_artifact_contract.sql`

Permanent test:

`056_canonical_production_artifact_contract.test.sql`

Result:

`28 / 28 PASS`

New physical column:

`public.order_files.canonical_sha256_hex`

Direct PDF:

uploaded PDF
=
canonical production artifact

DOCX:

original DOCX
=
private source/provenance

validated LibreOffice-generated PDF
=
canonical production artifact

The same DOCX-generated canonical PDF is used for:
- customer preview;
- AFA input where applicable;
- canonical page count;
- applicable pricing/ACC production basis;
- applicable ETC/inventory production basis;
- Proceed locking;
- Customer Order Details;
- Branch Admin viewing; and
- production printing.

Proceed locks canonical artifact identity/fingerprint.

Historical locked, paid, or Completed rows are not silently regenerated or
rewritten.

### Canonical Secure Viewer Resolver

Migration:

`20260826090000_create_canonical_secure_viewer_resolver.sql`

Permanent test:

`057_canonical_secure_viewer_resolver.test.sql`

Result:

`29 / 29 PASS`

Corrective migration:

`20260826100000_allow_canonical_secure_viewer_owner_resolution.sql`

The protected viewer preserves:
- authenticated authorization;
- private Storage;
- server-side artifact resolution;
- PDF magic-byte verification;
- canonical SHA-256 verification;
- customer isolation;
- Branch Admin branch isolation;
- no public customer-file URL;
- no permanent signed URL; and
- no browser service-role exposure.

### Canonical Analysis Owner Privilege Closure

Migration:

`20260826110000_complete_canonical_analysis_owner_privileges.sql`

Permanent test:

`058_canonical_analysis_owner_privilege_closure.test.sql`

Result:

`53 / 53 PASS`

Complete resolver privilege audit:

PASS

Resolver-referenced columns audited:

`22`

Remaining missing privileges:

NONE

The dedicated:

`swiftpress_file_analysis_owner`

received only:

`SELECT (preview_generated_at, sha256_hex)`

on:

`public.order_files`

No broad `order_files SELECT` was introduced.

No browser-role application-table grant was introduced.

No direct service-role application-table SELECT was introduced.

RLS was not disabled or weakened.

The canonical-analysis resolver was not weakened.

### Controlled PDF Viewer

Added dependency:

`pdfjs-dist@5.7.284`

The controlled viewer is shared across authorized customer and staff contexts.

Registered Customer:
- own-file view — allowed;
- draft Analysis/Review canonical view — allowed;
- expanded view — allowed;
- own canonical PDF Download — allowed.

Branch Admin:
- assigned-branch canonical view — allowed;
- embedded viewer — allowed;
- expanded viewer — allowed;
- Print — allowed;
- SwiftPress Download — absent;
- SwiftPress Save / Save As — absent.

Viewer capabilities are server-derived.

Client/browser role or Download escalation:

not possible under the verified capability contract.

The browser or operating-system print dialog may independently expose a
"Save to PDF" printer destination; that is outside the SwiftPress viewer's
Download-control requirement.

### Viewer Filename Contract

DOCX source:

`Chapters-1-3-Template.docx`

Production display filename:

`Chapters-1-3-Template.pdf`

Expanded browser title:

`Chapters-1-3-Template.pdf | SwiftPress`

Internal user-facing title:

`canonical`

removed.

Trusted finalized filename sources:

Registered Customer:

`get_registered_customer_order_detail(uuid)`

Branch Admin:

`get_branch_order_canonical_files(uuid)`

The exact returned file ID must match the requested file ID before filename
metadata is accepted.

No direct service-role `order_files` read was restored for viewer filename
resolution.

### Verification

Test 055:

`47 / 47 PASS`

Test 056:

`28 / 28 PASS`

Test 057:

`29 / 29 PASS`

Test 058:

`53 / 53 PASS`

Test 006:

`72 / 72 PASS`

Database lint:

PASS

Application tables:

exactly `40`

Viewer-focused final SOL test set:

`24 / 24 PASS`

TypeScript:

PASS

Focused ESLint:

PASS

Next.js PDF viewer integration/build:

PASS

`git diff --check`:

PASS

Read-only npm audit after PDF.js installation:

0 high-severity findings

### Human Browser QA

Registered-Customer B&W DOCX analysis:

PASS

Registered-Customer B&W canonical viewer:

PASS

Registered-Customer Book Binding DOCX analysis:

PASS

Registered-Customer Book Binding canonical viewer:

PASS

Customer own-file canonical PDF Download:

PASS

Shared B&W/Book Binding canonical-analysis path after privilege closure:

PASS

Direct-PDF canonical-analysis regression:

PASS

### Deferred Branch Admin Browser QA

Final Branch Admin viewer browser QA is deferred.

Reason:

the local Cloudflare tunnel / PayMongo webhook path is not currently running,
so there is no legitimate newly finalized local Registered-Customer order
available to the staff queue.

Classification:

`DEFERRED — LOCAL PAYMENT/WEBHOOK INFRASTRUCTURE`

This is not a known Secure File Viewer source defect.

Automated staff verification passes for:
- trusted finalized filename;
- embedded viewer;
- expanded viewer;
- branch isolation;
- Print present;
- Download absent; and
- Save / Save As absent.

Do not fabricate payment success, orders, queue entries, or staff authorization
merely to complete this deferred browser check.

Complete the remaining staff browser check later when a legitimate finalized
test order exists.

### Forward Architecture Rule

The canonical production-artifact path is now shared infrastructure.

Future Colored Print must reuse:
- canonical DOCX conversion;
- canonical artifact fingerprinting;
- protected canonical analysis input;
- controlled PDF viewing; and
- the established production-file invariant.

Do not create a second Colored Print DOCX conversion, AFA-input, viewer, or
production-file architecture.

Future Tarpaulin DOCX handling must reuse the canonical conversion/production
artifact architecture where applicable while remaining outside AFA.

## Prior Verified Project Checkpoint

As of August 11, 2026:

- Project phase:
  Phase 3 — Post-Table Database Implementation
- Delivery track:
  Vertical Slice B — Registered and Walk-in Order Intake
- Current functional module:
  Registered Customer
- Current development branch:
  `module-registered-customer`
- Module source branch:
  `database-architecture`
- Module source checkpoint:
  `605734195038af7ce569ef19d8626430d3cf6c75`
- Latest completed implementation package:
  RC-ORDER-ENTRY-1 — Registered-Customer Service Selection, Protected Submission Creation, and Pre-Upload Branch Synchronization
- Latest implementation commit:
  `74913e9da1103b486543e52d176a1b768644bb8a`
- Latest implementation commit message:
  `feat(order): add registered customer draft entry`
- Architecture review:
  APPROVED
- Registered-Customer Authentication:
  complete and integrated
- Registered-Customer service selection:
  implemented
- Protected Registered-Customer submission creation:
  implemented and integrated
- Registered-Customer order-setup handoff:
  implemented
- Protected pre-upload branch reassignment:
  implemented and integrated
- Session/persisted branch distinction:
  enforced in the application
- Customer-facing pre-payment terminology:
  `order setup`
- Application tables:
  40 of 40
- Local database migrations:
  42
- Permanent database pgTAP test files:
  39
- Passing database assertions:
  2,034
- Current RLS-enabled application-table count:
  1
- RLS-enabled application table:
  `public.order_submissions`
- Hosted Supabase staging migrations:
  40
- Hosted Migration 41 deployment:
  not performed
- Hosted Migration 42 deployment:
  not performed
- First-file upload:
  not implemented
- First-file branch locking:
  not implemented
- Supabase Storage authorization:
  incomplete
- `order_files` authorization:
  incomplete
- Guest/Walk-in intake:
  incomplete
- Branch Admin authorization:
  incomplete
- Super Admin authorization:
  incomplete
- `module-registered-customer -> database-architecture`:
  not performed
- `database-architecture -> dev`:
  not performed
- Production deployment:
  not performed

### Database Baseline

- Application tables:
  40 of 40 implemented
- Database migrations:
  42
- Permanent database pgTAP test files:
  39
- Passing database assertions:
  2,034
- Latest completed database migration:
  `20260811120000_create_registered_customer_pre_upload_branch_reassignment.sql`
- Latest permanent database test:
  `039_registered_customer_pre_upload_branch_reassignment.test.sql`
- Latest database/security implementation commit:
  `6a927c193b47852936bcb36818588a366233b2a8`
- Protected Registered-Customer submission creator:
  `public.create_registered_customer_submission(uuid, text)`
- Protected Registered-Customer pre-upload branch reassignment:
  `public.change_registered_customer_submission_branch(uuid, uuid)`
- Current RLS-enabled application table:
  `public.order_submissions`
- Current RLS-enabled application-table count:
  1
- Browser-facing direct application-table privileges:
  zero
- Local database reset:
  PASS through 42 migrations
- Local database lint:
  PASS
- Tests 034 through 039:
  PASS
- Complete permanent database suite:
  PASS; 39 files and 2,034 assertions
- Full-suite failures:
  0
- RC-ORDER-ENTRY-1 database migration changes:
  none
- RC-ORDER-ENTRY-1 permanent test changes:
  none
- Hosted staging database:
  synchronized through Migration 40
- Hosted Migration 41:
  not deployed
- Hosted Migration 42:
  not deployed

### Completed Authentication Work

#### AUTH PACKAGE 1 completed:

- Supabase SSR/browser/server foundation
- session-refresh Proxy
- server-side claims-verification foundation
- Registered-Customer email/password Sign Up
- required email verification
- Registered-Customer email/password Sign In

#### AUTH PACKAGE 2 completed:

- Forgot Password
- account-enumeration-safe recovery request
- local recovery email delivery
- PKCE recovery callback
- recovery authorization marker
- protected password reset
- password replacement
- recovery completion
- recovery marker removal
- local recovery-session sign-out
- recovery-link replay rejection

#### AUTH PACKAGE 3 completed:

- Google OAuth initiation
- fixed application-origin callback
- PKCE authorization-code exchange
- JWT-subject verification
- linked Google-identity verification
- independently verified Auth user
- confirmed-email enforcement
- customer-only OAuth admission
- fail-closed invalid-session rejection

#### AUTH SECURITY CORRECTION 1 completed:

- recovery marker route scope corrected from `/reset-password` to `/`
- HttpOnly preserved
- SameSite=Lax preserved
- production Secure behavior preserved
- 10-minute lifetime preserved
- recovery-only sessions now detectable by protected application routes

#### AUTH PACKAGE 4 completed:

- customer-only email/password application admission
- customer-only Google application entry to branch selection
- protected `/branch-selection`
- recovery-session rejection from normal branch-selection entry
- active branch loading through `public.public_active_branches`
- exact `id`, `name`, `address` branch projection
- HttpOnly selected-branch session state
- server-side selected-branch UUID validation
- server-side active-branch revalidation
- branch changing before first file upload
- no customer profile branch assignment

#### AUTH PACKAGE 5 completed:

- protected Registered-Customer Dashboard
- branch-aware protected application entry
- selected active-branch revalidation on protected Dashboard access
- authenticated customer navigation
- Change Branch navigation
- explicit local Registered-Customer sign-out
- selected-branch cleanup during sign-out
- recovery-marker cleanup during sign-out
- stale selected-branch cleanup after successful normal sign-in
- stale recovery-marker cleanup after successful normal sign-in
- stale transient-state cleanup after successful Google OAuth session establishment
- fail-closed handling for missing or inactive selected branch
- fail-closed handling for recovery sessions on `/dashboard`
- fail-closed handling for authenticated non-customer roles

### Current Authentication Routes

- `/register`
- `/login`
- `/forgot-password`
- `/auth/recovery`
- `/reset-password`
- `/auth/callback`
- `/auth/error`
- `/branch-selection`
- `/dashboard`

### AUTH PACKAGE 4 Verification

Application verification:
TypeScript: PASS
ESLint: PASS
Production build: PASS


Database dependency verification:
Test 035:
25 assertions
PASS

Test 036:
15 assertions
PASS

Complete database suite:
36 files
1,921 assertions
PASS

Runtime verification:
A — unauthenticated protection: PASS
B — Google Registered Customer: PASS
C — first branch selection: PASS
D — branch change before upload: PASS
E — selected-branch cookie: PASS
F — invalid OAuth callback regression: PASS
G — password-recovery session isolation: PASS
H — normal email/password customer admission: PASS
I — responsive and keyboard usability: PASS

AUTH SECURITY CORRECTION 1 specifically verified:
Recovery session:
/branch-selection
→ 307
→ /reset-password
PASS

After recovery completion:
normal /login
→ /branch-selection
PASS

### Current Security State

Browser-facing direct access to the application base tables remains locked down.

Approved browser-facing discovery surfaces are:

- `public.public_active_branches`
- `public.public_service_catalog`

Browser-facing code does not directly query:

- `public.branches`
- `public.services`

Password-recovery sessions are isolated from normal protected
Registered-Customer application entry.

Normal Registered-Customer application entry requires exact role:

`customer`

Selected branch state is temporary, HTTP-only, server-validated, and
non-authoritative.

Registered-Customer branch selection does not modify:

`public.profiles.branch_id`

Protected Dashboard access revalidates the selected branch against the active
branch safe view.

Normal sign-out removes transient selected-branch and password-recovery state
before local Supabase sign-out.

RLS-enabled application-table count remains:

`0`

Row Level Security and its required policies remain mandatory future
authorization/security work.

### Current Authentication Module Status

The Registered-Customer Authentication functional module is complete for the
currently approved Authentication scope.

Completed Authentication packages:

- AUTH PACKAGE 1 — Registered-Customer Email Authentication Foundation
- AUTH PACKAGE 2 — Registered-Customer Password Recovery
- AUTH PACKAGE 3 — Registered-Customer Google OAuth Admission
- AUTH PACKAGE 4 — Registered-Customer Protected Branch Selection
- AUTH PACKAGE 5 — Registered-Customer Protected Application Entry and Session Exit

The completed module provides:

- Supabase-managed Registered-Customer identity
- email/password registration and verified sign-in
- password recovery and protected password reset
- Google OAuth
- exact customer-role admission
- password-recovery session isolation
- protected active-branch selection
- temporary server-controlled selected-branch state
- protected `/dashboard`
- live selected active-branch revalidation
- authenticated customer navigation
- Change Branch navigation
- explicit local sign-out
- transient selected-branch and recovery-state cleanup
- fail-closed handling for unauthenticated, recovery, non-customer, missing-
  branch, and inactive-branch states

The final Authentication module completion and integration review passed.

Integration source:

`module-auth`

Integration target:

`database-architecture`

Integration method:

`fast-forward only`

Reviewed integration checkpoint:

`fb7b377ffd94c7ab5cd4b06209775bd6f023c913`

Post-integration application verification:

- TypeScript — PASS
- ESLint — PASS
- Next.js production build — PASS

Post-integration database verification:

- local Supabase reset — PASS
- 40 migrations
- database lint — PASS
- 37 permanent database test files
- 1,938 assertions — PASS

Authentication completion does not complete all SwiftPress authorization,
ordering, Storage, staff, Guest, deployment, or RLS work.

Still deferred to separately reviewed packages:

- Row Level Security
- RLS policies
- customer ownership enforcement
- Guest authorization
- Branch Admin authorization
- Super Admin authorization
- required Storage authorization and policies
- service selection
- submission creation
- file upload
- first-file-upload branch locking
- configuration and pricing workflows
- payment and final order creation
- tracking and notifications
- claiming, release, and completion workflows
- protected ordering workflows
- production Authentication configuration and hardening
- production SMTP/domain configuration
- production application deployment
- final UI/Design Fidelity Pass

No remote Supabase database deployment was performed as part of Authentication.

`database-architecture` has not yet been integrated into `dev`.

The next dependency-safe implementation package requires a fresh architecture
review.

## Hosted Staging Deployment and Authentication QA Closure — August 10, 2026

### Status

SwiftPress hosted staging deployment and hosted Registered-Customer
Authentication QA are complete.

Overall result:

`PASS`

The environment is approved for continued SwiftPress staging and real-device
QA using test accounts and test data.

It is not classified as final production.

### Deployment Source

Deployment source branch:

`database-architecture`

Deployment source checkpoint:

`a49125d6b0655905be8b63814f7f93984c16496a`

Deployment source message:

`docs: close authentication module integration`

The dedicated Vercel staging project tracks:

`database-architecture`

for its Vercel Production environment.

Using Vercel's Production environment inside the dedicated staging project
does not mean SwiftPress itself has reached production readiness.

### Hosted Supabase Staging Project

Project reference:

`ybsxpfqkniikufbxotup`

Region:

`ap-southeast-1`

The project is the hosted staging database and Authentication backend for
SwiftPress.

No database password, access token, OAuth secret, SMTP key, service-role key,
or private credential is recorded in this document.

### Hosted Database Reconstruction

The existing immutable local migration history was deployed to the new hosted
staging Supabase project.

Final migration synchronization:
Local migrations:  1 through 40
Remote migrations: 1 through 40
Synchronization:   PASS

Final linked database lint:

```text
No schema errors found
Result: PASS
```

Final linked permanent pgTAP suite:

```text
Permanent test files: 37
Passing assertions:   1,938
Result:               PASS
```

No committed migration was rewritten for hosted deployment.

No permanent pgTAP test was modified for hosted deployment.

### Migration 38 Hosted Execution Compatibility

The first hosted migration attempt successfully applied Migrations 1 through
37 and then stopped at Migration 38 because the hosted execution context could
not complete the final role-membership revocation through the initial
temporary CLI database-login context.

The failure occurred before Migration 38 was committed remotely because the
migration is transactional.

Investigation confirmed that the protected function-owner role itself retained
the required restricted attributes.

The committed Migration 38 was not modified.

A bounded hosted compatibility solution was then used:

- the project remained linked through the Supabase CLI;
- the database password was supplied through the
  `SUPABASE_DB_PASSWORD` environment variable;
- no password value was committed or documented;
- the CLI therefore used the intended password-authenticated linked database
  context;
- Migrations 38, 39, and 40 then applied successfully.

After migration application, the CLI emitted a non-blocking pg-delta
catalog/cache warning related to its optional certificate/cache operation.

The migration command nevertheless completed.

Subsequent verification established:

- local/remote migration synchronization — PASS
- linked database lint — PASS
- complete linked permanent pgTAP suite — PASS

The warning is therefore documented as a CLI post-apply cache/catalog warning,
not as a failed SwiftPress migration.

### Final Hosted Protected-Function-Owner Security Gate

A final hosted catalog query verified the role relationship after all 40
migrations were applied.

Observed result:

```text
function_owner_has_public_create = false
member_role                      = postgres
grantor_role                     = supabase_admin
admin_option                     = true
inherit_option                   = false
set_option                       = false
membership rows                  = 1
```

Result:

`PASS`

This confirms:

- `swiftpress_function_owner` does not retain `CREATE` on schema `public`;
- the intended `postgres` membership is present;
- the membership grantor is `supabase_admin`;
- the membership is administrative but not inherited;
- the membership is not settable;
- no additional temporary membership row remains.

### Vercel Hosted Staging Application

Vercel project:

`swiftpress-staging`

Stable staging URL:

`https://swiftpress-staging.vercel.app`

Tracked deployment branch:

`database-architecture`

The deployed source checkpoint was:

`a49125d6b0655905be8b63814f7f93984c16496a`

The deployment reached:

`Ready`

Opening the stable staging URL loaded the actual SwiftPress application rather
than the original Next.js starter deployment.

Result:

`PASS`

### Staging Environment Separation

Local SwiftPress development remains configured against local Supabase.

The hosted Vercel staging application is configured against the hosted staging
Supabase project.

This separation is intentional.

```text
Local development
→ local environment variables
→ local Supabase

Vercel staging
→ Vercel environment variables
→ hosted staging Supabase
```

The existence of the hosted staging environment does not require developers to
replace their local Supabase configuration.

### Hosted Authentication URL Configuration

The hosted Supabase staging Auth configuration uses:

Site URL:

`https://swiftpress-staging.vercel.app`

Approved application OAuth callback:

`https://swiftpress-staging.vercel.app/auth/callback`

Approved password-recovery callback:

`https://swiftpress-staging.vercel.app/auth/recovery`

The hosted Google OAuth provider uses the hosted Supabase callback:

`https://ybsxpfqkniikufbxotup.supabase.co/auth/v1/callback`

No Google OAuth Client Secret is recorded in repository documentation.

### Google OAuth Staging Configuration

The existing SwiftPress Google OAuth client was extended for hosted staging.

The existing local OAuth configuration was preserved.

Hosted staging OAuth was configured without introducing a second
Authentication architecture or a new application identity table.

Hosted Google OAuth runtime verification:

`PASS`

### Custom SMTP Configuration

The default hosted Supabase demonstration mailer was insufficient for
arbitrary external QA email addresses.

Custom SMTP was therefore configured for staging using:

`Brevo`

The SMTP credential is stored only in the hosted Supabase Authentication SMTP
configuration.

The SMTP password/key is not stored in:

- Git
- Vercel
- application source
- local `.env`
- repository documentation

External Gmail delivery was tested successfully.

Results:

```text
Custom SMTP connection:     PASS
External Gmail delivery:    PASS
Registration confirmation: PASS
Password-recovery delivery: PASS
```

The current Gmail-based sender configuration is acceptable for staging QA.

Production email configuration and domain authentication remain a separate
future deployment concern.

### Staging Branch Fixtures

The newly reconstructed hosted database did not contain operational branch
rows because migrations reconstruct schema and approved seeded structure, not
the previous environment's runtime business data.

Temporary staging-only active branch fixtures were therefore created to permit
Authentication and Change Branch QA.

They are staging test data only.

They must not be interpreted as:

- production branch records;
- approved real SwiftPress operational branches;
- Super Admin branch-provisioning results;
- permanent business data.

Future normal branch creation and activation must use the separately approved
administrative workflow when that workflow is implemented.

### Hosted Email/Password Authentication QA

Hosted email/password registration was tested using an external Gmail address.

Verified flow:

```text
/register
→ customer registration
→ confirmation email delivered through Brevo
→ confirmation link
→ verified Supabase Auth account
→ login
→ protected branch selection
→ active branch selection
→ Dashboard
```

Result:

`PASS`

This verifies end-to-end interaction between:

- deployed SwiftPress;
- Vercel;
- hosted Supabase Auth;
- Registered-Customer profile provisioning;
- Brevo SMTP;
- email confirmation;
- customer-role admission;
- branch-selection protection;
- Dashboard protection.

### Hosted Password-Recovery QA

Verified flow:

```text
/forgot-password
→ recovery request
→ recovery email delivered
→ /auth/recovery
→ protected password-reset flow
→ password replacement
→ recovery completion
→ normal login with new password
→ branch selection / Dashboard
```

Result:

`PASS`

Recovery-session isolation and normal Authentication behavior remained
functional in the hosted environment.

### Hosted Google OAuth QA

Verified flow:

```text
SwiftPress login
→ Continue with Google
→ Google Authentication
→ hosted Supabase OAuth callback
→ SwiftPress /auth/callback
→ customer-only admission
→ branch selection
→ Dashboard
```

Result:

`PASS`

### Hosted Protected Navigation and Session QA

The hosted application successfully verified:

- authenticated Dashboard access;
- session persistence across Dashboard refresh;
- selected active-branch revalidation;
- Change Branch navigation;
- selection of an alternate active staging branch;
- return to Dashboard after branch change;
- explicit sign-out;
- transient Authentication-state cleanup;
- protected-route rejection after sign-out.

Result:

`PASS`

### External-Device QA

The staging application was tested outside the original local development
browser/device environment.

Verified on an external device:

- staging URL accessibility;
- login;
- branch selection;
- Dashboard access;
- sign-out.

Result:

`PASS`

This establishes that Authentication is not functioning only because of the
developer's local Supabase or localhost environment.

### Hosted Authentication QA Decision

Hosted Registered-Customer Authentication QA is:

- EMAIL REGISTRATION VERIFIED
- EMAIL CONFIRMATION VERIFIED
- CUSTOM SMTP VERIFIED
- PASSWORD RECOVERY VERIFIED
- GOOGLE OAUTH VERIFIED
- CUSTOMER-ROLE ADMISSION VERIFIED
- BRANCH SELECTION VERIFIED
- DASHBOARD ENTRY VERIFIED
- CHANGE BRANCH VERIFIED
- SESSION PERSISTENCE VERIFIED
- SIGN-OUT VERIFIED
- EXTERNAL-DEVICE VERIFIED

Overall:

`HOSTED AUTHENTICATION STAGING QA — PASS`

### Staging Deployment Technical Decision

The SwiftPress staging deployment checkpoint is:

`PASS`

Verified hosted baseline:

```text
Application tables:                  40 of 40
Migrations:                          40
Permanent pgTAP files:               37
Passing database assertions:         1,938
Hosted database lint:                PASS
Hosted migration synchronization:    PASS
Protected-owner security gate:       PASS
Vercel application deployment:       PASS
Hosted Authentication QA:            PASS
RLS-enabled application tables:      0
```

### Security and Production Boundary

This deployment is intentionally:

`STAGING / PRE-PRODUCTION`

It is not final production.

Use test accounts and test data only.

Staging success does not authorize unrestricted public production use because
mandatory authorization work remains incomplete.

Remaining separately reviewed work includes:

- Row Level Security;
- RLS policies;
- customer ownership enforcement;
- Guest authorization;
- Branch Admin authorization;
- Super Admin authorization;
- required Storage authorization and policies;
- Service Selection;
- submission and file-upload authorization;
- first-file-upload branch locking;
- configuration and pricing workflows;
- payment and final order creation;
- tracking and notifications;
- claiming, release, completion, and inventory deduction;
- remaining protected operations;
- production Authentication hardening;
- production SMTP/domain configuration;
- production application deployment;
- final UI/Design Fidelity Pass.

The current RLS-enabled application-table count remains:

`0`

### Git Integration Boundary

Authentication has already been integrated:

```text
module-auth
→ fast-forward
→ database-architecture
```

The successful staging deployment does not authorize:

```text
database-architecture
→ dev
```

That integration remains a separate architecture-reviewed action.

No merge, rebase, squash, or history rewrite is part of this staging
documentation closure.

### Next Development Boundary

The hosted staging environment now remains available for continued QA while
development proceeds.

No next functional module or implementation package is selected by this
documentation closure.

The next package must be selected through a fresh dependency-safe repository
and architecture review.

The staging deployment and hosted Authentication QA are therefore closed as a
completed project checkpoint.


## RC-ORDER-AUTHZ-1 — Protected Registered-Customer Draft Submission Security Foundation

### Status

RC-ORDER-AUTHZ-1 is:

- IMPLEMENTED
- LOCALLY VERIFIED
- ARCHITECTURE-APPROVED
- COMMITTED
- PUSHED
- SYNCHRONIZED

This package establishes the first dependency-safe Registered-Customer ordering
authorization boundary.

It does not complete the Registered-Customer ordering workflow.

### Implementation Date

August 11, 2026

### Branch

`database-architecture`

### Implementation Commit

`346e907c430b4aa3d239d6cdaecd2daf2d595136`

Commit message:

`feat(db): secure registered customer draft creation`

### Files

Migration 41:

`supabase/migrations/20260810120000_create_registered_customer_draft_submission_security.sql`

Permanent Test 038:

`supabase/tests/database/038_registered_customer_draft_submission_security.test.sql`

No existing migration was modified.

No existing permanent test was modified.

No application source file was modified.

### Protected Registered-Customer Draft Creator

Migration 41 creates:

`public.create_registered_customer_submission(uuid, text)`

The function provides the trusted initial write path for an authenticated
Registered Customer creating a new `public.order_submissions` draft.

Caller-controlled inputs are limited to:

- selected branch UUID
- exact service code

Customer identity is derived through the approved authorization-helper path.

The caller does not supply:

- customer ID
- Guest-session ID
- order type
- submission status
- amounts
- calculation snapshot
- branch-lock state
- configuration-lock state
- lifecycle timestamps
- payment state
- final-order state
- queue state

The function returns only the newly created submission UUID.

### Customer Authorization

Creation requires an active SwiftPress profile with exact role:

`customer`

The creator fails closed for:

- no usable authenticated identity
- no matching active application profile
- inactive profile
- Branch Admin
- Super Admin
- other non-customer application role

Customer ownership is derived from:

`public.current_profile_id()`

and role admission uses:

`public.current_user_role()`

### Branch Validation

The selected branch must:

- be non-null
- exist
- be active

Branch admission uses the already-approved protected branch locking capability
so an approved concurrent branch deactivation cannot pass between validation
and draft insertion.

The created draft begins with:

`branch_locked_at = NULL`

RC-ORDER-AUTHZ-1 does not implement branch changing or first-file branch
locking.

A Registered Customer retains the approved ability to change selected branch
until first file upload.

Before persisted ordering UI integration can make an active draft span branch
changes, a later Architecture review must approve either:

1. a protected pre-first-upload branch-change operation; or
2. a draft-creation timing/workflow that preserves the approved branch-change
   requirement without such an UPDATE path.

Once later first-file upload establishes `branch_locked_at`, another branch
requires another submission.

### Service Validation

Service-code admission requires:

- non-null input
- nonblank input
- no whitespace-containing variant
- exact canonical service code
- existing service
- active service
- `allows_registered_orders = true`

Whitespace values are rejected rather than trimmed or normalized.

Service authority is intentionally split.

Underlying existence/activity validation uses only:

- `public.services.code`
- `public.services.is_active`

Registered-Customer eligibility uses:

- `public.public_service_catalog.code`
- `public.public_service_catalog.allows_registered_orders`

This correction preserves immutable Test 032's cumulative base-table privilege
contract.

No service UPDATE authority was granted by Migration 41.

Future protected service lifecycle management must make service deactivation
and new-submission admission concurrency-compatible.

### Row Level Security

Migration 41 enables Row Level Security on:

`public.order_submissions`

`FORCE ROW LEVEL SECURITY` remains disabled.

The package introduces:

`order_submissions_registered_customer_select_own`

and:

`order_submissions_protected_owner_insert_registered`

The customer SELECT policy represents own-row Registered-Customer ownership.

The protected-owner INSERT policy enforces:

- active customer identity
- trusted customer ownership
- Registered ownership shape
- active branch
- active Registered-eligible service
- safe initial draft state

No UPDATE policy was introduced.

No DELETE policy was introduced.

No Guest policy was introduced.

No Branch Admin or Super Admin policy was introduced.

Observed application-table RLS count after Migration 41:

`1`

This count is not encoded as a permanent whole-project invariant.

### Migration 37 Lockdown Preservation

Migration 37 remains effective.

Direct application-base-table privilege rows for:

- `PUBLIC`
- `anon`
- `authenticated`

remain:

`0`

Residual browser application-column privileges also remain:

`0`

Authenticated customers create drafts only through the protected RPC.

Direct authenticated `order_submissions` INSERT remains denied.

Immutable Test 034 passes unchanged.

### Protected-Function Security

The creator is:

- `LANGUAGE plpgsql`
- `VOLATILE`
- `SECURITY DEFINER`
- owned by `swiftpress_function_owner`
- configured with exact `search_path=pg_catalog`

Execution is available to:

- `authenticated`
- function owner

No direct execution was granted to:

- `PUBLIC`
- `anon`
- `service_role`

The protected owner remains:

- NOLOGIN
- NOINHERIT
- NOSUPERUSER
- NOCREATEDB
- NOCREATEROLE
- NOREPLICATION
- NOBYPASSRLS

No persistent schema-`public` CREATE privilege remains.

No unsafe persistent role membership was introduced.

### Permanent Test 038

Permanent Test 038 contains:

`51 assertions`

It verifies:

- protected creator catalog contract
- protected creator execution ACL
- required RLS policies
- customer-only admission
- safe draft defaults
- customer ownership
- impersonation resistance
- branch SQLSTATE behavior
- service SQLSTATE behavior
- exact canonical service-code behavior
- tab/space/newline rejection
- own-row RLS isolation
- direct authenticated INSERT denial
- required least-privilege capabilities
- protected-owner role security
- Migration 37 compatibility
- absence of unintended payment/order/queue creation

Test 038 was deliberately corrected before commit so it does not freeze
temporary future architecture.

It does not permanently require:

- profiles/branches/services RLS to remain disabled
- project-wide RLS count to remain 1
- catalog-view SELECT capabilities to remain forever limited to two columns
- order-submission INSERT capabilities to remain forever limited to five
  columns
- all possible future service column UPDATE grants to remain absent
- the creator function name to never receive an Architecture-approved overload

Once committed, Test 038 is immutable.

Future packages affecting its dependencies must preserve its durable behavior
rather than weakening the test.

### Full Verification

Local reset:

`PASS`

All:

`41 migrations`

applied successfully.

Database lint:

`PASS`

Schema errors:

`0`

Permanent Test 038:

`PASS — 51 assertions`

Immutable Test 032:

`PASS unchanged — 52 assertions`

Immutable Test 034:

`PASS unchanged — 7 assertions`

Immutable Test 037:

`PASS unchanged — 17 assertions`

Other required immutable regressions:

`PASS`

Complete permanent database suite:

`PASS`

Final suite:

``text
Files:       38
Assertions:  1,989
Failures:    0

## RC-ORDER-AUTHZ-2 — Protected Registered-Customer Pre-Upload Branch Reassignment

### Status

RC-ORDER-AUTHZ-2 is:

- IMPLEMENTED
- LOCALLY VERIFIED
- ARCHITECTURE-APPROVED
- COMMITTED
- PUSHED
- SYNCHRONIZED

### Implementation Date

August 11, 2026

### Branch

`database-architecture`

### Implementation Commit

`6a927c193b47852936bcb36818588a366233b2a8`

Commit message:

`feat(db): protect pre-upload branch reassignment`

### Files

Migration 42:

`supabase/migrations/20260811120000_create_registered_customer_pre_upload_branch_reassignment.sql`

Permanent Test 039:

`supabase/tests/database/039_registered_customer_pre_upload_branch_reassignment.test.sql`

No existing migration was modified.

No existing permanent test was modified.

No application source was modified.

No configuration or environment file was modified.

### Implemented Protected Operation

Migration 42 creates:

`public.change_registered_customer_submission_branch(uuid, uuid)`

The protected operation allows an authenticated Registered Customer to change
the branch of their own persisted draft before first-file branch locking.

Caller-controlled inputs are limited to:

- submission UUID
- target branch UUID

The database derives and verifies customer ownership and role from the trusted
authorization context.

### Mutation Preconditions

Branch reassignment is permitted only when:

- the caller resolves to an active application customer
- the submission belongs to that customer
- the submission is Registered
- `status = 'draft'`
- `branch_locked_at IS NULL`
- `configuration_locked_at IS NULL`
- the target branch exists
- the target branch is active

A nonexistent submission and another customer's submission use the same
not-found behavior so cross-customer submission existence is not disclosed.

### Same-Branch Behavior

Selecting the same current active branch succeeds and returns the same
submission UUID without performing an unnecessary branch UPDATE.

### Database Mutation Boundary

The protected operation changes only:

`order_submissions.branch_id`

apart from normal database-maintained `updated_at` behavior.

It does not alter:

- customer ownership
- Guest-session identity
- selected service
- order type
- lifecycle status
- quantity
- page count
- monetary values
- calculation snapshot
- branch lock
- configuration lock
- expiry

### Concurrency Protection

Target-branch admission uses the existing protected branch locking authority.

The final UPDATE rechecks the current submission lifecycle and lock state.

If another protected workflow changes the submission into a locked or
non-mutable state before branch reassignment completes, the guarded UPDATE
fails closed rather than overwriting that newer state.

Future first-file upload must coordinate with this same submission-row
lifecycle.

### RLS and Least Privilege

Migration 42 preserves Migration 41's existing RLS policies and adds:

`order_submissions_protected_owner_select_registered_customer`

and:

`order_submissions_protected_owner_update_pre_upload_branch`

The UPDATE policy applies only to:

`swiftpress_function_owner`

No direct authenticated browser UPDATE policy was introduced.

Direct browser UPDATE of:

`public.order_submissions`

remains denied.

Migration 42 grants the protected owner only the required branch-reassignment
capabilities.

The migration adds column-level:

`UPDATE(branch_id)`

and no table-level `order_submissions` UPDATE privilege.

### Policy-Name Correction

The originally approved UPDATE-policy identifier:

`order_submissions_protected_owner_update_registered_pre_upload_branch`

exceeded PostgreSQL's identifier-length limit.

The first local reset produced an identifier-truncation notice.

Implementation stopped.

Architecture approved the exact PostgreSQL-compatible replacement:

`order_submissions_protected_owner_update_pre_upload_branch`

Verification after the correction confirmed that the former truncated
identifier is absent from the final catalog.

### Function Security

The protected function is:

- PL/pgSQL
- `VOLATILE`
- `SECURITY DEFINER`
- owned by `swiftpress_function_owner`
- configured with `search_path=pg_catalog`

Approved execution:

- `authenticated`
- function owner

Denied direct execution:

- `PUBLIC`
- `anon`
- `service_role`

The protected owner remains:

- NOLOGIN
- NOINHERIT
- NOSUPERUSER
- NOCREATEDB
- NOCREATEROLE
- NOREPLICATION
- NOBYPASSRLS

No protected-owner `CREATE` privilege on schema `public` was introduced.

### Permanent Test 039

Permanent Test 039 contains:

`45 assertions`

It verifies:

- protected function catalog contract
- execution ACL
- required RLS policies
- required five SELECT-column capabilities
- `UPDATE(branch_id)` capability
- no table-level submission SELECT
- no table-level submission UPDATE
- browser privilege lockdown
- successful branch reassignment
- same-branch no-op
- ownership isolation
- missing input/resource handling
- inactive branch rejection
- inactive/missing profile rejection
- staff rejection
- branch-lock rejection
- configuration-lock rejection
- non-draft rejection
- direct browser UPDATE denial
- field integrity
- final guarded-update semantics

### Test-Durability Correction

The first approved Test 039 revision contained one assertion that permanently
prohibited future narrow column-level UPDATE grants on `order_submissions`.

Architecture rejected that future freeze.

The assertion was removed before commit.

The final test protects the capabilities required by this branch-reassignment
operation without preventing later Architecture-approved protected workflows
from receiving narrow UPDATE authority for fields such as:

- `branch_locked_at`
- `configuration_locked_at`
- `status`

Migration 42 itself remains limited to:

`UPDATE(branch_id)`

The correction changed:

- Test 039 from 46 assertions to 45
- full suite from 2,035 assertions to 2,034

Migration 42 remained byte-for-byte unchanged during this correction.

### Verification

Local reset:

`PASS — 42 migrations`

Database lint:

`PASS`

Permanent Test 039:

`PASS — 45 assertions`

Permanent Test 038:

`PASS unchanged — 51 assertions`

Required immutable Tests 004, 024, 028, 029, and 031 through 038:

`PASS`

Complete permanent database suite:

``text
Files:       39
Assertions:  2,034
Failures:    0

## Vertical Implementation Delivery Strategy

SwiftPress is using a vertical implementation approach for the remaining
delivery stages.

This is a task-prioritization and delivery strategy only.

It does not modify:

- The approved system specification
- The approved physical database schema
- The five-service catalog
- Registered Customer requirements
- Guest/Walk-in Customer requirements
- Branch Admin requirements
- Super Admin requirements
- Security requirements
- Database architecture
- Migration immutability
- Required verification

### Initial QA target modules

The first modules targeted for formal QA readiness are:

1. Registered Customer
2. Guest/Walk-in Customer
3. Branch Admin

The Super Admin module remains approved.

It is deferred from the first QA milestone because its branch management,
staff management, global configuration, inventory administration, and
consolidated reporting workflows have a broader dependency surface.

Deferral does not mean removal or cancellation.

### Target end-to-end workflow

The prioritized workflow is:

1. A Registered Customer or Guest creates an eligible order submission.
2. Payment is completed or confirmed through the approved path.
3. The order enters the correct branch queue.
4. The Branch Admin starts the next eligible order.
5. The Branch Admin marks completed production Ready for Claiming.
6. The customer presents approved claim credentials.
7. The Branch Admin verifies and releases the order.
8. The order becomes Completed.
9. Required inventory, history, notification, retention, and guest-cleanup
   operations complete atomically where required.

### Initial delivery slices

The planned initial slices are:

1. Shared application and authorization foundation
2. Registered and walk-in order intake
3. Payment and order finalization
4. Queue, production, tracking, and notifications
5. Claim, release, completion, inventory deduction, and cleanup
6. Three-module integration and QA handoff

The exact package boundaries remain subject to separate architecture review.

### QA-ready definition

A module is QA-ready only when:

- Its approved in-scope workflows are implemented.
- Required database behavior is implemented and verified.
- Authentication and authorization are enforced.
- Customer ownership is enforced.
- Branch restrictions are enforced.
- Guest-session restrictions are enforced.
- Critical operations use approved protected paths.
- Type checking passes where applicable.
- Application lint passes where applicable.
- Production build passes where applicable.
- Applicable automated tests pass.
- Applicable database verification passes.
- Loading, empty, success, and error states exist.
- Core accessibility requirements are verified.
- No critical placeholder remains.
- No manual database intervention is required for normal QA testing.
- Known exclusions and non-blocking limitations are documented.

### Strategy restrictions

The vertical approach must not:

- Redesign the approved system
- Modify committed migrations
- Modify committed permanent tests
- Skip Row Level Security
- Skip protected operations
- Duplicate authoritative business logic
- Hardcode authoritative prices or totals
- Let the frontend control protected statuses
- Let the frontend control queue positions
- Let the frontend control claim validity
- Let the frontend control inventory deductions
- Expose incomplete functionality as finished
- Remove approved Super Admin requirements
- Add unapproved features
- Skip task-relevant verification

### Current slice status

The vertical delivery strategy remains active.

Slice A.1 — Public Application Foundation, Homepage, and Shared Error Experience
is complete.

Slice A.2 — Authentication & Authorization Foundation remains in progress as
an overall authorization/security slice because Row Level Security, ownership
policies, Guest authorization, staff authorization, and related protected
application-data access remain future work.

The Registered-Customer Authentication functional module within Slice A.2 is
complete and integrated into `database-architecture`.

Completed Authentication and directly supporting security work includes:

- AUTH PACKAGE 1 — Registered-Customer Email Authentication Foundation
- AUTH PACKAGE 2 — Registered-Customer Password Recovery
- DB SECURITY CORRECTION PACKAGE 1 — Authorization Helper JWT Request Context
- AUTH PACKAGE 3 — Registered-Customer Google OAuth Admission
- DB SECURITY PACKAGE 2 — Public Active Branch Read Surface
- AUTH SECURITY CORRECTION 1 — Password-Recovery Marker Route Scope
- AUTH PACKAGE 4 — Registered-Customer Protected Branch Selection
- DB SECURITY PACKAGE 3 — Public Service Catalog Read Surface
- AUTH PACKAGE 5 — Registered-Customer Protected Application Entry and Session Exit

The current database baseline is:

- Application tables: 40 of 40
- Migrations: 40
- Permanent tests: 37
- Passing assertions: 1,938
- RLS-enabled application tables: 0

The completed Registered-Customer Authentication module now supports:

- email/password registration
- required email verification
- email/password sign-in
- password recovery
- protected password reset
- Google OAuth
- customer-only application admission
- password-recovery-session isolation
- protected active-branch selection
- temporary selected-branch session state
- server-side active-branch revalidation
- protected Registered-Customer Dashboard
- authenticated customer navigation
- Change Branch navigation
- explicit local sign-out
- transient Authentication-state cleanup

The Authentication integration path completed as:

`module-auth → fast-forward integration → database-architecture`

Reviewed Authentication integration checkpoint:

`fb7b377ffd94c7ab5cd4b06209775bd6f023c913`

Post-integration verification passed for:

- TypeScript
- ESLint
- Next.js production build
- local Supabase reset
- all 40 migrations
- database lint
- the complete 37-file / 1,938-assertion permanent database suite

The Registered-Customer authenticated ordering workflow after Dashboard entry
remains unimplemented.

Service Selection, submission creation, file upload, first-upload branch
locking, pricing/configuration, payment, tracking, claiming, and related
authorization remain later dependency-safe workflow work.

A fresh independent architecture review is required before the next
implementation package is selected.

## Migration 20 — Claim Tokens

### Files

- Migration:
  `supabase/migrations/20260803064151_create_claim_tokens.sql`
- Permanent test:
  `supabase/tests/database/017_claim_tokens.test.sql`

### Verification

- Local Supabase reset passed.
- All 20 migrations were applied successfully.
- Database lint passed with no schema errors.
- Targeted test passed with 63 assertions.
- Full suite passed with 1,064 assertions across 17 files.

### Git

- Commit: `8fc507c`
- Message: `feat(db): create claim tokens`
- Remote branch: `origin/database-architecture`
- Push completed successfully.

### Current Remaining Work

The next dependency-safe application table must be confirmed through the
SwiftPress architecture review before implementation.

## Migration 21 — Release Records

### Status
Completed, locally verified, architecture-reviewed, committed, pushed, and
synchronized.

### Developer and Review

- Developer: Nicole
- Implementation support: Codex
- Reviewer: Nicole
- Review type: Structured self-review and architecture evidence review

### Files

- Migration:
  `supabase/migrations/20260803155000_create_release_records.sql`
- Permanent pgTAP test:
  `supabase/tests/database/018_release_records.test.sql`

### Implemented Table

`public.release_records`

Application-table position: 35 of 40.

### Structural Contract

- Exactly 12 approved columns
- `bigint GENERATED ALWAYS AS IDENTITY` primary key
- Three `ON DELETE RESTRICT` foreign keys:
  - `order_id -> orders.id`
  - `branch_id -> branches.id`
  - `performed_by -> profiles.id`
- Zero separate UNIQUE constraints
- One action/verification CHECK:
  - `order_released` requires a verification method
  - `token_regenerated` requires a null verification method
- Required indexes:
  - `release_records_branch_occurred_idx`
  - `release_records_order_idx`
- No automatic purge
- No raw QR/PIN, token-hash, or encrypted-token storage
- Append-only enforcement deferred to the approved protection layer

### Latest Application Verification

AUTH PACKAGE 5 final verification:

- TypeScript:
  PASS
- ESLint:
  PASS
- production build:
  PASS
- `git diff --check`:
  PASS
- static authentication/security gate:
  PASS
- exact implementation boundary:
  PASS
- implementation files:
  9
- implementation change:
  362 insertions and 101 deletions
- architecture post-implementation review:
  APPROVED

Database regression:

- migrations:
  40
- permanent database tests:
  37
- Test 033:
  PASS; 37 assertions
- Test 034:
  PASS; 7 assertions
- Test 035:
  PASS; 25 assertions
- Test 036:
  PASS; 15 assertions
- Test 037:
  PASS; 17 assertions
- complete permanent database suite:
  PASS; 37 files and 1,938 assertions

Runtime verification:

- scenarios A through W:
  23 of 23 PASS
- mobile:
  PASS
- tablet:
  PASS
- desktop:
  PASS
- keyboard navigation:
  PASS
- visible focus states:
  PASS

### Git

- Commit message:
  `feat(db): create release records`
- Local and remote hashes:
  Matching
- Final implementation working tree:
  Clean before the separate documentation update
- Remote Supabase database deployment:
  Not performed

### Deferred Mandatory Work

- Protected release workflow
- Protected token-regeneration workflow
- Token verification and PIN rate limiting
- Atomic order completion
- Atomic claim-token invalidation
- Atomic status-history insertion
- Inventory deduction and inventory transactions
- Notification creation
- Guest-session termination or sanitization
- File-retention actions
- Direct-write prevention
- Append-only protection
- Row Level Security and policies
- Safe function ownership
- Restricted execution grants

### Next Dependency-Safe Candidate

`public.notifications`

A separate read-only repository and architecture review is required before its
implementation package is prepared.

## Migration 22 — Notifications

### Status

Completed, locally verified, architecture-reviewed, committed, pushed, and
synchronized.

### Developer and Review

- Developer: Nicole
- Implementation support: Codex
- Reviewer: Nicole
- Review method: Structured self-review and architecture evidence review

### Files

- Migration:
  `supabase/migrations/20260803183000_create_notifications.sql`
- Permanent pgTAP test:
  `supabase/tests/database/019_notifications.test.sql`

### Implemented Table

`public.notifications`

Application-table position: 36 of 40.

### Structural Contract

- Exactly nine approved columns
- UUID primary key with `gen_random_uuid()`
- Two `ON DELETE RESTRICT` foreign keys:
  - `customer_id -> profiles.id`
  - `order_id -> orders.id`
- Nullable `order_id`
- Existing `public.notification_type` enum:
  - `confirmed`
  - `ready_for_claiming`
  - `completed`
- Zero separate UNIQUE constraints
- Zero CHECK constraints
- Required index:
  - `notifications_customer_unread_idx`
  - `(customer_id, read_at, created_at DESC)`
  - nonunique and nonpartial
- No `updated_at`
- No guest notification storage
- No Web Push subscription or delivery storage
- Only-`read_at` mutation protection deferred to the approved lifecycle layer

### Verification

- Local reset:
  PASS; all 22 migrations applied
- Database lint:
  PASS
- Targeted permanent test:
  1 file, 47 assertions, PASS
- Complete permanent database suite:
  19 files, 1,175 assertions, PASS
- Implemented application tables:
  36 of 40
- Permanent database tests:
  19
- Initial notification rows:
  0

### Git


- Commit message:
  `feat(db): create notifications`
- Local and remote hashes:
  Matching
- Final implementation working tree:
  Clean before the separate documentation update
- Remote Supabase database deployment:
  Not performed

### Deferred Mandatory Work

- Atomic notification creation during registered payment success
- Ready-for-claiming notification creation
- Completion notification creation
- Notification title, body, and JSON payload construction
- Customer ownership enforcement
- Only-`read_at` mutation protection
- Customer mark-read mechanism
- Branch Admin access decision
- Super Admin access policy
- Row Level Security
- Policies, grants, and revokes
- Protected function ownership and safe `search_path`
- Web Push subscriptions and delivery
- Guest Realtime notification behavior

### Next Dependency-Safe Candidate

`public.push_subscriptions`

A separate read-only repository and architecture review is required before its
implementation package is prepared.

## Migration 23 — Push Subscriptions

### Status

Completed, locally verified, architecture-reviewed, committed, pushed, and
synchronized.

### Files

- Migration:
  `supabase/migrations/20260803193800_create_push_subscriptions.sql`
- Permanent pgTAP test:
  `supabase/tests/database/020_push_subscriptions.test.sql`

### Implemented Table

`public.push_subscriptions`

Application-table position: 37 of 40.

### Structural Contract

- Exactly ten approved columns
- UUID primary key with `gen_random_uuid()`
- One `ON DELETE RESTRICT` foreign key:
  - `customer_id -> profiles.id`
- Global `UNIQUE(endpoint)`
- Zero CHECK constraints
- Zero separately declared indexes
- Constraint-backed indexes:
  - `push_subscriptions_pkey`
  - `push_subscriptions_endpoint_key`
- Required basic timestamp trigger:
  - `set_push_subscriptions_updated_at`
  - executes `public.set_updated_at()`
- Nullable `user_agent`
- Nullable `last_used_at`
- `is_active NOT NULL DEFAULT true`
- `created_at NOT NULL DEFAULT now()`
- `updated_at NOT NULL DEFAULT now()`
- No notification-delivery, retry, error, or deletion fields
- No real subscription credentials in fixtures

### Verification

- Local reset:
  PASS; all 23 migrations applied
- Database lint:
  PASS
- Targeted permanent test:
  1 file, 43 assertions, PASS
- Complete permanent database suite:
  20 files, 1,218 assertions, PASS
- Implemented application tables:
  37 of 40
- Permanent database tests:
  20
- Initial push-subscription rows:
  0

### Git

- Implementation commit:
  `010d0a8`
- Commit message:
  `feat(db): create push subscriptions`
- Local and remote hashes:
  Matching
- Final implementation working tree:
  Clean before the separate documentation update
- Remote Supabase database deployment:
  Not performed

### Deferred Mandatory Work

- Customer subscription ownership policies
- Customer insert, refresh, deactivate, and deletion rules
- Endpoint reuse and reactivation
- Key rotation and replacement
- `last_used_at` workflow semantics
- Web Push delivery
- Delivery authorization
- Backend credential-access restrictions
- Branch Admin access decision
- Super Admin access decision
- Row Level Security
- Policies, grants, and revokes
- Frontend and service-worker integration

### Next Dependency-Safe Candidate

`public.branch_inventory`

A separate read-only repository and architecture review is required before its
implementation package is prepared.

## Migration 24 — Branch Inventory

### Status

Completed, locally verified, architecture-reviewed, committed, pushed, and
synchronized.

### Files

- Migration:
  `supabase/migrations/20260803215500_create_branch_inventory.sql`
- Permanent pgTAP test:
  `supabase/tests/database/021_branch_inventory.test.sql`

### Implemented Table

`public.branch_inventory`

Application-table position: 38 of 40.

### Structural Contract

- Exactly six approved columns
- Composite primary key:
  - `branch_id`
  - `inventory_item_id`
- Two `ON DELETE RESTRICT` foreign keys:
  - `branch_id -> branches.id`
  - `inventory_item_id -> inventory_items.id`
- Zero separate UNIQUE constraints
- Two nonnegative CHECK constraints:
  - `quantity_on_hand >= 0`
  - `minimum_threshold >= 0`
- `quantity_on_hand numeric(14,4) NOT NULL DEFAULT 0.0000`
- `minimum_threshold numeric(14,4) NOT NULL`
- Required index:
  - `branch_inventory_branch_idx`
- Required partial index:
  - `branch_inventory_low_stock_idx`
  - `WHERE quantity_on_hand <= minimum_threshold`
- Required basic timestamp trigger:
  - `set_branch_inventory_updated_at`
  - executes `public.set_updated_at()`
- No surrogate identifier
- No permanent low-stock-alert table
- No seed data

### Verification

- Local reset:
  PASS; all 24 migrations applied
- Database lint:
  PASS
- Targeted permanent test:
  1 file, 48 assertions, PASS
- Complete permanent database suite:
  21 files, 1,266 assertions, PASS
- Implemented application tables:
  38 of 40
- Permanent database tests:
  21
- Initial branch-inventory rows:
  0

### Git

- Implementation commit:
  `99a92c4`
- Commit message:
  `feat(db): create branch inventory`
- Local and remote hashes:
  Matching
- Final implementation working tree:
  Clean before the separate documentation update
- Remote Supabase database deployment:
  Not performed

### Deferred Mandatory Work

- New-branch inventory initialization
- New-inventory-item initialization
- Inventory-usage calculation
- Release-time deductions
- Restock workflow
- Manual adjustment workflow
- Inventory transaction ledger
- Row locking
- Idempotency enforcement
- Atomic balance and transaction writes
- Direct-write prevention
- Branch-scoped RLS
- Policies, grants, and revokes
- Inventory reporting views

### Next Dependency-Safe Candidate

`public.inventory_usage_rules`

A separate read-only repository and architecture review is required before its
implementation package is prepared.


## Architecture Document Update — Physical Schema Version 3.2

The canonical physical database schema is now:

`docs/architecture/physical-database-schema.md`

Version 3.2 supersedes Version 3.1 of the physical database schema.

Version 3.2:

- Corrects the `inventory_usage_rules_active_selector_uidx` definition.
- Replaces non-immutable enum-to-text index expressions with typed enum
  expressions and explicit enum-null flags.
- Preserves null-normalized uniqueness for active inventory usage rules.
- Keeps service-family compatibility and irrelevant-selector null enforcement
  as mandatory final requirements.
- Assigns cross-table selector validation to the later protected validation
  function and trigger phase.
- Does not invent an unsupported row-local selector truth table.
- Does not implement Migration 25.
- Does not modify any completed migration or permanent test.

Verified implementation totals remain unchanged:

- Completed migrations: 24
- Implemented application tables: 38 of 40
- Permanent database tests: 21
- Passing assertions: 1,266
- Latest completed table:
  `public.branch_inventory`
- Next dependency-safe candidate:
  `public.inventory_usage_rules`
- Remote Supabase deployment:
  Not performed

A fresh read-only repository and architecture review is required before the
Migration 25 implementation package is reissued.


## Migration 25 — Inventory Usage Rules

### Status

Completed, locally verified, architecture-reviewed, committed, pushed, and
synchronized.

### Files

- Migration:
  `supabase/migrations/20260804071500_create_inventory_usage_rules.sql`
- Permanent pgTAP test:
  `supabase/tests/database/022_inventory_usage_rules.test.sql`

### Implemented Table

`public.inventory_usage_rules`

Dependency-safe application-table position: 39 of 40.

### Structural Contract

- Exactly 17 approved columns
- UUID primary key on `id`
- Seven `ON DELETE RESTRICT` foreign keys
- Zero separate table UNIQUE constraints
- `quantity_per_unit > 0`
- Corrected immutable active-selector partial unique index
- Explicit enum-null flags for `paper_size` and `photo_material`
- Required service lookup index
- Required inventory-item lookup index
- Required basic `updated_at` trigger
- No selector-family truth table invented
- No inventory calculation or stock-changing behavior
- No RLS, policies, grants, revokes, views, reports, or seed data

### Verification

- Local Supabase reset:
  PASS; all 25 migrations applied
- Database lint:
  PASS
- Targeted permanent test:
  1 file, 87 assertions, PASS
- Complete permanent database suite:
  22 files, 1,353 assertions, PASS
- Failures:
  0
- Skipped tests:
  0
- Initial `inventory_usage_rules` rows after reset:
  0

### Git

- Implementation commit:
  `e133878`
- Commit message:
  `feat(db): create inventory usage rules`
- Local and remote hashes:
  Matching
- Ahead/behind:
  `0 / 0`
- Working tree:
  Clean
- Remote Supabase database deployment:
  Not performed

### Deferred Mandatory Work

- Service-family selector compatibility
- Rejection of irrelevant selectors
- Selector/service ownership validation
- Active-parent validation
- Provisional-rule lifecycle and approval
- `calculate_inventory_usage(order_id)`
- Release-time inventory deduction
- Branch-inventory row locking
- Inventory-operation idempotency
- Inventory transaction reconciliation
- Direct-write protection
- RLS
- Policies, grants, and revokes

### Next Dependency-Safe Candidate

`public.inventory_transactions`

A separate read-only repository and architecture review is required before Migration 26 is implemented.

## Migration 26 — Inventory Transactions

### Status

Completed, locally verified, architecture-reviewed, committed, pushed, and
synchronized.

### Files

- Migration:
  `supabase/migrations/20260804153220_create_inventory_transactions.sql`
- Permanent pgTAP test:
  `supabase/tests/database/023_inventory_transactions.test.sql`

### Implemented Table

`public.inventory_transactions`

Dependency-safe application-table position: 40 of 40.

This completes the approved 40-table SwiftPress application database
architecture.

### Structural Contract

- Exactly 14 approved columns
- `bigint GENERATED ALWAYS AS IDENTITY` primary key
- Five `ON DELETE RESTRICT` foreign keys
- Globally unique `idempotency_key`
- Five approved check constraints
- Nonzero quantity delta
- Nonnegative before and after quantities
- Exact quantity reconciliation
- Approved automatic-deduction requirements
- Approved manual-restock requirements
- Approved manual-adjustment requirements
- Three required lookup indexes
- No unapproved functions, triggers, policies, views, enum changes, privileges,
  or seed data

### Verification

- Local Supabase reset:
  PASS; all 26 migrations applied
- Database lint:
  PASS; no schema errors
- Targeted permanent test:
  1 file, 84 assertions, PASS
- Complete permanent database suite:
  23 files, 1,437 assertions, PASS
- Failures:
  0
- Skipped tests:
  0
- Catalog column count:
  14
- Catalog primary-key count:
  1
- Catalog foreign-key count:
  5
- Catalog unique-constraint count:
  1
- Catalog check-constraint count:
  5
- Catalog index count:
  5
- Row Level Security:
  Disabled as approved for this structural migration
- User-defined trigger count:
  0
- Initial `inventory_transactions` rows after reset:
  0

### Git

- Implementation commit:
  `3fc606e`
- Commit message:
  `feat(db): create inventory transactions`
- Local and remote hashes:
  Matching
- Ahead/behind:
  `0 / 0`
- Working tree:
  Clean
- Remote Supabase database deployment:
  Not performed

### Deferred Mandatory Work

- Protected inventory calculation
- Release-time inventory deduction
- Manual restocking
- Manual inventory adjustment
- Branch-inventory row locking
- Actor authorization
- Cross-table branch, order, and release-record validation
- Atomic balance and ledger reconciliation
- Append-only enforcement
- Direct-write protection
- Row Level Security
- Policies, grants, and revokes
- Inventory reporting views

### Next Dependency-Safe Workstream

Maintenance helpers and protected workflow functions.

All 40 approved application tables are now complete. A fresh read-only
repository and architecture review is required to identify the first exact
function or helper, confirm its dependencies, and prepare the next approved
implementation package. No exact function should be selected or implemented
without that review.


## Migration 27 — Protected-Function Security Foundation

### Status

* Status: Completed and architecture-approved
* Phase: Phase 3 — Post-Table Database Implementation
* Implementation commit: `a07f402`
* Commit message: `feat(db): create protected function security foundation`
* Branch: `database-architecture`
* Remote synchronization: Verified
* Ahead/behind after push: `0 / 0`
* Application tables remain complete at 40 / 40

### Developer and Review

Migration 27 was implemented as the approved protected-function security foundation and completed final architecture review.

The initial implementation encountered a local Supabase compatibility issue because the migration attempted an unconditional privileged `ALTER ROLE`. The local Supabase migration session rejected that operation through `supautils_hook` with SQLSTATE `42501`.

Architecture authorized a bounded correction. The final implementation removes the incompatible unconditional `ALTER ROLE`, retains secure conditional role creation, and fails closed if an existing role does not satisfy the approved security contract.

The corrected implementation completed all required runtime verification and was approved with only non-blocking presentation/environment warnings.

### Files

Created:

* `supabase/migrations/20260804231414_create_protected_function_security_foundation.sql`
* `supabase/tests/database/024_protected_function_security_foundation.test.sql`

No unrelated implementation file was modified.

Migration source verification:

* Migration 27: 60 lines, 1,721 bytes
* Migration 27 SHA-256: `FC05E6394ECF352C51F88662DB39FF5585D3F8BEF9D69EF7C5F6B010928496C8`
* Test 024: 98 lines, 1,970 bytes
* Test 024 SHA-256: `B4CE627B94CF2CD9F838BBEBC1E627A8F18E5D38B6BAD6A98DDEAA72E0B8613A`

The implementation commit contains exactly these two files with 158 inserted lines.

### Implemented Security Foundation

Migration 27 establishes the dedicated PostgreSQL role:

`swiftpress_function_owner`

This role is the restricted ownership foundation for later architecture-approved protected SwiftPress database functions.

The role is required to have all of the following security properties:

* `rolcanlogin = false`
* `rolinherit = false`
* `rolsuper = false`
* `rolcreatedb = false`
* `rolcreaterole = false`
* `rolreplication = false`
* `rolbypassrls = false`

No protected database function was created by this migration.

### Structural Contract

The final migration behaves as follows:

* If `swiftpress_function_owner` does not exist, it is created with all seven approved restrictions.
* If the role already exists with the approved restricted attributes, the migration continues without attempting privileged role alteration.
* If the role already exists with any unsafe approved attribute, the migration raises an exception and fails closed.

Migration 27 intentionally does not:

* Create a database function or trigger
* Grant role membership
* Grant table, schema, sequence, or function privileges
* Alter default privileges
* Enable Row Level Security
* Create RLS policies
* Create views
* Create tables
* Create seed data

The migration remains transactional.

### Verification

Local database reset:

* Result: PASS
* All 27 migrations applied successfully

Database lint:

* Result: PASS
* No schema errors found

Targeted Test 024:

* Files: 1
* Assertions: 8
* Failures: 0
* Observed skips: 0
* Result: PASS

Complete permanent database test suite:

* Files: 24
* Assertions: 1,445
* Failures: 0
* Observed skips: 0
* Result: PASS

Catalog verification:

* Exactly one `swiftpress_function_owner` role was found.
* Role existence and all seven restricted attributes were verified by permanent pgTAP assertions.
* Supabase CLI 2.109.1 returned the one-row `SELECT 1` command result without rendering individual catalog column values; this was accepted as a non-blocking presentation warning because Test 024 independently verified the catalog attributes.

### Git

Implementation commit:

`a07f402` — `feat(db): create protected function security foundation`

The implementation commit was pushed successfully to:

`origin/database-architecture`

Post-push synchronization was verified with:

`HEAD...origin/database-architecture = 0 / 0`

The working tree was clean before this separate documentation update.

No remote Supabase deployment was performed.

### Non-Blocking Warnings

The following warnings did not affect approval:

* Git reported that LF line endings will be replaced by CRLF when Git next touches the two implementation files.
* Existing `pgcrypto` and `pgtap` extension notices were normal.
* No file matched the configured `supabase/seed.sql` pattern.
* Supabase CLI reported that a newer CLI version was available.
* The catalog CLI did not render the selected column values, but permanent pgTAP coverage verified the complete security contract.

No implementation or runtime blocker remains.

### Deferred Work

Migration 27 establishes only the protected-function ownership security foundation.

Implementation of individual protected functions remains separate, dependency-ordered work and requires fresh repository review and architecture approval before implementation.

The next architecture candidate is:

`public.initialize_branch_inventory()`

This candidate is not yet authorized for implementation and must first undergo the established fresh Codex read-only review.


## Migration 28 — Initialize Branch Inventory

**Status:** Completed, verified, committed, and pushed
**Completion date:** August 5, 2026
**Branch:** `database-architecture`
**Commit:** `dccf2d0dcd7074da07551b5be88205fc50f5cb48`
**Commit message:** `feat(db): initialize branch inventory`

### Files added

- `supabase/migrations/20260805105331_create_initialize_branch_inventory.sql`
- `supabase/tests/database/025_initialize_branch_inventory.test.sql`

### Implementation summary

Migration 28 implemented the approved protected database function:

- `public.initialize_branch_inventory()`

The function was configured using the approved protected-function security foundation, including:

- `SECURITY DEFINER`
- Dedicated non-login owner role: `swiftpress_function_owner`
- Restricted schema and table privileges
- Explicit function execution restrictions
- Temporary ownership-transfer permissions revoked before transaction completion
- No permanent `SET ROLE` or inherited access to the protected function-owner role

PostgreSQL retains one administrative-only membership from `postgres` to
`swiftpress_function_owner`, created through the role-management process. The
membership was verified as:

- `admin_option = true`
- `inherit_option = false`
- `set_option = false`

This membership does not allow `postgres` to inherit the protected role's
privileges or use `SET ROLE` to become the protected function owner.

### Verification results

- Local Supabase database reset: **PASS**
- Database lint: **PASS**
- Targeted Test 025: **36 of 36 assertions passed**
- Complete database suite: **25 files / 1,481 assertions passed**
- Git diff whitespace check: **PASS**
- Migration and permanent test were the only files included in the implementation commit
- No remote Supabase database operation was performed

### Git verification

- Local HEAD: `dccf2d0dcd7074da07551b5be88205fc50f5cb48`
- Remote `origin/database-architecture`: `dccf2d0dcd7074da07551b5be88205fc50f5cb48`
- Local and remote hashes match
- Final working tree was clean


## Migration 29 — Initialize New Inventory Items Across Branches

**Status:** Completed, verified, committed, and pushed

**Completion date:** August 5, 2026

**Branch:** `database-architecture`

**Implementation commit:** `f38eaf44c1d9fb570a341b6e8ac3f8665b58d21d`

**Commit message:** `feat(db): initialize new inventory items across branches`

### Files added

- `supabase/migrations/20260805141604_create_initialize_new_inventory_item_for_branches.sql`
- `supabase/tests/database/026_initialize_new_inventory_item_for_branches.test.sql`

### Implementation size

- Migration: 124 lines
- Permanent Test 026: 634 lines
- Total implementation change: 758 insertions
- Deletions: 0
- Previously committed files modified: 0

### Objects implemented

Migration 29 implemented the protected trigger function:

- `public.initialize_new_inventory_item_for_branches()`

It also implemented the trigger:

- `initialize_item_for_branches_after_insert`

The trigger is attached to:

- `public.inventory_items`

Trigger configuration:

- Timing: `AFTER`
- Event: `INSERT`
- Scope: `FOR EACH ROW`
- Enabled state: normal
- PostgreSQL catalog `tgtype`: `5`

### Functional behavior

Whenever a new inventory item is inserted, the function creates one
`public.branch_inventory` row for every current SwiftPress branch.

Each initialized balance:

- Uses the existing branch ID.
- Uses the newly inserted inventory item ID.
- Starts with `quantity_on_hand = 0.0000`.
- Copies the new inventory item's `default_minimum_threshold`.
- Receives the table-defined creation and update timestamps.

The initialization includes:

- Active branches
- Inactive branches
- Active inventory items
- Inactive inventory items
- Provisional inventory items
- Non-provisional inventory items

The implementation does not alter existing branch-inventory balances.

The implementation creates no `public.inventory_transactions` row because
initialization is not a stock receipt, deduction, restock, or manual adjustment.

### Protected-function security

The function is configured with:

- Language: `plpgsql`
- Return type: `trigger`
- Owner: `swiftpress_function_owner`
- Security mode: `SECURITY DEFINER`
- Function search path: `pg_catalog`

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The protected-function owner retains only the privileges required to:

- Use the `public` schema
- Read `public.branches.id`
- Insert the required columns into `public.branch_inventory`

The owner does not retain `CREATE` on the `public` schema.

The verified persistent administrative membership is:

- Member role: `postgres`
- Grantor role: `supabase_admin`
- `admin_option = true`
- `inherit_option = false`
- `set_option = false`

This membership cannot inherit the protected owner's privileges and cannot use
`SET ROLE` to become `swiftpress_function_owner`.

### Static verification

The executable migration content contains:

- Functions created: 1
- Triggers created: 1
- Tables created: 0
- Policies created: 0
- RLS enablement operations: 0
- Permanent Test 026 assertions: 38
- Merge-conflict markers: 0
- Prohibited executable operations: 0

The only RLS-related text found during the initial scan was an explanatory SQL
comment. No executable Row Level Security statement was added.

### Runtime verification

Local Supabase database reset:

- Result: PASS
- Exit code: 0
- Applied migrations: 29

Database lint:

- Result: PASS
- Exit code: 0
- Schema errors: 0

Targeted permanent Test 026:

- Result: PASS
- Exit code: 0
- Test files: 1
- Assertions: 38

Complete permanent database suite:

- Result: PASS
- Exit code: 0
- Test files: 26
- Assertions: 1,519

Live catalog review:

- Function identity: PASS
- Function owner: PASS
- Function language: PASS
- `SECURITY DEFINER`: PASS
- Safe `search_path`: PASS
- Trigger identity: PASS
- Trigger table: PASS
- Trigger function: PASS
- Trigger timing, event, and level: PASS
- Trigger enabled state: PASS
- Protected-role membership safety: PASS

Git whitespace verification:

- Staged `git diff --cached --check`: PASS
- Exit code: 0

### Git verification

Implementation commit:

`f38eaf44c1d9fb570a341b6e8ac3f8665b58d21d`

Local HEAD after implementation push:

`f38eaf44c1d9fb570a341b6e8ac3f8665b58d21d`

Remote `origin/database-architecture` after implementation push:

`f38eaf44c1d9fb570a341b6e8ac3f8665b58d21d`

Synchronization result:

- Ahead: 0
- Behind: 0
- Local and remote hashes matched
- Working tree was clean

### Non-blocking warnings

- `supabase/seed.sql` was not present.
- Supabase CLI `v2.111.0` was available while `v2.109.1` was installed.
- pgTAP reported that the extension already existed and skipped recreating it.
- The first combined catalog output rendered incompletely in PowerShell and was
  rerun successfully.

None of these warnings affected migration application, lint, testing, catalog
verification, or Git synchronization.

### Intentionally excluded

Migration 29 did not implement:

- Existing-item backfill
- Existing-branch backfill
- Inventory movements
- Inventory usage calculation
- Automatic release deductions
- Manual restocking
- Manual adjustments
- Row locking
- Stock-operation idempotency
- Balance-ledger reconciliation
- Direct-write prevention
- Row Level Security
- Policies
- Application-facing execution grants
- Reporting views
- Application code
- Remote Supabase deployment

Migration 29 and Test 026 are now committed and immutable.

## Migration 30 — Append-Only Audit and Inventory-Ledger Integrity

**Status:** Completed, verified, committed, and pushed

**Completion date:** August 6, 2026

**Branch:** `database-architecture`

**Implementation commit:** `170dda8dd2997ec2ac2e5cd4dc7ee8d1667b9098`

**Commit message:** `feat(db): enforce append-only audit integrity`

### Files added

- `supabase/migrations/20260805181432_create_append_only_audit_integrity.sql`
- `supabase/tests/database/027_append_only_audit_integrity.test.sql`

### Implementation size

- Migration: 92 lines
- Permanent Test 027: 1,000 lines
- Total implementation change: 1,092 insertions
- Deletions: 0
- Previously committed files modified: 0

### Objects implemented

Migration 30 implemented the shared trigger function:

- `public.prevent_update_delete()`

The migration also implemented a trigger named:

- `prevent_append_only_mutation`

on exactly these tables:

- `public.order_status_history`
- `public.release_records`
- `public.inventory_transactions`

Each trigger is configured as:

- Timing: `BEFORE`
- Events: `UPDATE OR DELETE`
- Scope: `FOR EACH ROW`
- Enabled state: normal
- PostgreSQL catalog `tgtype`: `27`
- Internal trigger: false
- Trigger arguments: 0
- Row-filtering `WHEN` clause: none

### Functional behavior

The three protected tables remain appendable.

Valid `INSERT` operations continue to succeed.

Existing rows cannot be:

- Updated
- Deleted

When a prohibited mutation is attempted, the function raises:

- SQLSTATE: `55000`
- A table-specific message identifying the protected table
- An operation-specific message identifying `UPDATE` or `DELETE`
- A hint directing the caller to insert a later audit or ledger row

A failed multi-row mutation aborts the complete SQL statement.

No partially modified rows remain after the failure.

New audit and ledger rows may still be inserted after a rejected mutation.

### Protected tables

#### `public.order_status_history`

This table preserves permanent evidence of order-status transitions.

Existing status-history entries cannot be rewritten or deleted.

#### `public.release_records`

This table preserves permanent evidence of:

- Order release
- Claim-token regeneration
- Release verification
- Actor and branch context
- Release snapshots

Existing release records cannot be rewritten or deleted.

#### `public.inventory_transactions`

This table preserves the permanent inventory-movement ledger.

Existing transaction records cannot be rewritten or deleted.

### Function contract

The function is configured with:

- Identity: `public.prevent_update_delete()`
- Formal arguments: 0
- Return type: `trigger`
- Language: `plpgsql`
- Owner: `swiftpress_function_owner`
- Security mode: `SECURITY INVOKER`
- Function search path: `pg_catalog`

`SECURITY INVOKER` is intentional because the function does not read or write
application-table data. It only raises an exception.

### Function error contract

The function raises SQLSTATE:

`55000`

The error-message structure is:

`SwiftPress append-only table <schema>.<table> does not allow <operation> operations`

The function also provides the hint:

`Insert a new audit or ledger row instead of modifying or deleting an existing row.`

### Execution-access security

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The function owner retains its owner execution privilege.

The protected-function owner does not retain `CREATE` on the `public` schema.

### Protected-role membership

The verified persistent administrative membership is:

- Member role: `postgres`
- Grantor role: `supabase_admin`
- `admin_option = true`
- `inherit_option = false`
- `set_option = false`

This membership cannot inherit the protected owner’s privileges and cannot use
`SET ROLE` to become `swiftpress_function_owner`.

No unsafe persistent role member was found.

### Static verification

The executable migration content contains:

- Functions created: 1
- Triggers created: 3
- Tables created: 0
- Types created: 0
- Enum alterations: 0
- Policies created: 0
- RLS enablement operations: 0
- `current_setting(...)` bypasses: 0
- `set_config(...)` bypasses: 0
- `TRUNCATE` operations: 0
- Trigger-disable operations in the migration: 0
- Permanent Test 027 assertions: 41
- Merge-conflict markers: 0
- Prohibited executable operations: 0

Static review result:

- PASS

### Local database reset

Command:

`npx supabase db reset --local`

Result:

- PASS
- Exit code: 0
- All 30 migrations applied successfully
- Migration 30 applied successfully

### Database lint

Command:

`npx supabase db lint --local --fail-on error`

Result:

- PASS
- Exit code: 0
- Schema errors: 0
- Output: `No schema errors found`

### Targeted permanent Test 027

Command:

`npx supabase test db .\supabase\tests\database\027_append_only_audit_integrity.test.sql --local`

Result:

- PASS
- Exit code: 0
- Test files: 1
- Assertions: 41

Test 027 verifies:

- Function existence
- Function uniqueness
- Zero formal arguments
- Trigger return type
- `plpgsql`
- Dedicated function ownership
- `SECURITY INVOKER`
- Exact safe search path
- Execution revocations
- Owner execution
- Removal of schema `CREATE`
- Safe protected-role membership
- Exact trigger count
- Exact protected table set
- Exact trigger function
- Exact trigger timing and events
- Row-level execution
- Enabled state
- Non-internal state
- Non-constraint state
- Zero trigger arguments
- Absence of trigger `WHEN` clauses
- Continued valid inserts
- Multi-row update rejection
- Multi-row delete rejection
- SQLSTATE `55000`
- Exact table-specific errors
- Statement atomicity
- Original-row preservation
- Continued appends after rejected mutations
- Transactional rollback of test fixtures

### Complete permanent database suite

Command:

`npx supabase test db .\supabase\tests\database --local`

Result:

- PASS
- Exit code: 0
- Test files: 27
- Assertions: 1,560
- Failed files: 0
- Failed assertions: 0

All permanent tests from Test 001 through Test 027 passed.

### Live database catalog verification

The live PostgreSQL catalog reported:

#### Function

- Function identity: `prevent_update_delete()`
- Owner: `swiftpress_function_owner`
- Language: `plpgsql`
- Security definer: false
- Search path: `{search_path=pg_catalog}`
- Argument count: 0
- Return type: `trigger`

#### Triggers

Three rows were returned:

1. `prevent_append_only_mutation`
   - Table: `inventory_transactions`
   - Function: `prevent_update_delete()`
   - `tgtype = 27`
   - `tgenabled = O`
   - `tgisinternal = false`
   - `tgnargs = 0`
   - `tgqual = NULL`

2. `prevent_append_only_mutation`
   - Table: `order_status_history`
   - Function: `prevent_update_delete()`
   - `tgtype = 27`
   - `tgenabled = O`
   - `tgisinternal = false`
   - `tgnargs = 0`
   - `tgqual = NULL`

3. `prevent_append_only_mutation`
   - Table: `release_records`
   - Function: `prevent_update_delete()`
   - `tgtype = 27`
   - `tgenabled = O`
   - `tgisinternal = false`
   - `tgnargs = 0`
   - `tgqual = NULL`

#### Role membership

- Member role: `postgres`
- Grantor role: `supabase_admin`
- `admin_option = true`
- `inherit_option = false`
- `set_option = false`

Catalog verification result:

- PASS

### Git implementation verification

Before staging:

- Exactly two untracked implementation files existed
- No tracked file was modified
- No file was staged
- No unrelated change existed

Staged implementation:

- `supabase/migrations/20260805181432_create_append_only_audit_integrity.sql`
- `supabase/tests/database/027_append_only_audit_integrity.test.sql`

Staged diff:

- Files changed: 2
- Insertions: 1,092
- Deletions: 0

Staged whitespace check:

- PASS
- Exit code: 0

### Implementation commit

Commit:

`170dda8dd2997ec2ac2e5cd4dc7ee8d1667b9098`

Commit message:

`feat(db): enforce append-only audit integrity`

Files committed:

- Migration 30
- Permanent Test 027

No unrelated file was included.

### Git push and synchronization

The implementation commit was pushed to:

`origin/database-architecture`

Local HEAD after push:

`170dda8dd2997ec2ac2e5cd4dc7ee8d1667b9098`

Remote `origin/database-architecture` after push:

`170dda8dd2997ec2ac2e5cd4dc7ee8d1667b9098`

Synchronization result:

- Ahead: 0
- Behind: 0
- Local and remote hashes matched
- Final implementation working tree was clean

### Warnings and non-blocking notices

#### Missing seed file

The reset reported:

`WARN: no files matched pattern: supabase/seed.sql`

Impact:

- None
- Migration 30 does not require seed data

#### Supabase CLI update notice

Installed CLI:

`v2.109.1`

Available CLI:

`v2.111.0`

Impact:

- None demonstrated
- Reset, lint, targeted testing, full-suite testing, and catalog review passed

#### pgTAP notices

The permanent tests reported:

`extension "pgtap" already exists, skipping`

Impact:

- None
- Expected defensive extension setup

#### `git diff --no-index` exit code

The untracked-file comparison against `NUL` returned exit code `1`.

Impact:

- None
- Exit code `1` is expected when a new file differs from `NUL`
- No whitespace error was reported
- The definitive staged whitespace check later passed with exit code `0`

#### Repeated untracked-file output

The same two untracked files appeared twice because both of these commands were
run:

- `git status --short --branch`
- `git status --short --untracked-files=all`

This did not indicate duplicate files.

### Intentionally excluded

Migration 30 did not implement:

- Direct-insert denial
- RLS
- RLS policies
- Branch-scoped authorization
- Protected insertion functions
- Order-transition validation
- Release authorization
- Claim-token validation
- Inventory usage calculation
- Inventory deduction
- Restocking
- Manual inventory adjustment
- Row-locking stock workflows
- Stock-operation idempotency
- Balance-ledger reconciliation
- `TRUNCATE` privilege governance
- Reporting views
- Application code
- Seed data
- Remote Supabase deployment
- Merge
- Rebase
- Application deployment

Migration 30 and Test 027 are now committed and immutable.

## Migration 31 — Authenticated Profile and Branch Authorization Helper Foundation

**Status:** Completed, corrected, verified, committed, and pushed

**Completion date:** August 6, 2026

**Branch:** `database-architecture`

**Implementation commit:** `8218608cc53392b9c576a8e509a485c7962c16d9`

**Commit message:** `feat(db): add authorization helpers`

### Files added

- `supabase/migrations/20260805194452_create_authorization_helpers.sql`
- `supabase/tests/database/028_authorization_helpers.test.sql`

### Implementation size

- Migration: 262 lines
- Permanent Test 028: 1,077 lines
- Total implementation change: 1,339 insertions
- Deletions: 0
- Previously committed files modified: 0

### Authorization helpers implemented

Migration 31 implemented the complete six-function authorization-helper family:

1. `public.current_profile_id()`
2. `public.current_user_role()`
3. `public.current_branch_id()`
4. `public.is_super_admin()`
5. `public.is_branch_admin_for(uuid)`
6. `public.can_access_branch(uuid)`

### Active-profile reader contracts

The following three functions read the current active SwiftPress profile:

- `public.current_profile_id()`
- `public.current_user_role()`
- `public.current_branch_id()`

Their verified shared properties are:

- Language: `sql`
- Volatility: `STABLE`
- Security mode: `SECURITY DEFINER`
- Owner: `swiftpress_function_owner`
- Search path: `{search_path=pg_catalog}`
- Formal arguments: 0

Return types are:

- `current_profile_id()` returns `uuid`
- `current_user_role()` returns `public.user_role`
- `current_branch_id()` returns `uuid`

The readers return data only when the request subject matches an active
`public.profiles` row.

They return `NULL` when:

- No authenticated request subject exists
- The request subject is empty
- No matching SwiftPress profile exists
- The matching profile is inactive

### Authentication-subject resolution

The final approved implementation resolves the request subject through:

`pg_catalog.current_setting('request.jwt.claim.sub', true)`

The migration contains:

- Three approved `current_setting(...)` calls
- Zero `set_config(...)` calls
- Zero `auth.uid()` calls

The protected function owner does not require access to schema `auth`.

### Authorization decision contracts

The following three functions make authorization decisions:

- `public.is_super_admin()`
- `public.is_branch_admin_for(uuid)`
- `public.can_access_branch(uuid)`

Their verified shared properties are:

- Language: `sql`
- Volatility: `STABLE`
- Security mode: `SECURITY INVOKER`
- Owner: `swiftpress_function_owner`
- Search path: `{search_path=pg_catalog}`

`public.is_super_admin()` returns true only for the active Super Admin profile.

`public.is_branch_admin_for(uuid)` returns true only when the current active
profile is a Branch Admin whose assigned branch exactly matches the supplied
non-`NULL` branch identifier.

`public.can_access_branch(uuid)` returns true only when the current active
profile is:

- The Super Admin, or
- The Branch Admin assigned to the supplied branch

All boolean helpers fail closed and return false when authorization data is
missing or invalid.

### Verified role behavior

#### No authenticated subject

- No current profile
- No current role
- No current branch
- Not Super Admin
- Not Branch Admin
- No branch access

#### Active customer

- Resolves to the customer's active profile
- Resolves to role `customer`
- Has no administrative branch assignment
- Is not Super Admin
- Is not Branch Admin
- Receives no administrative branch access

#### Active Branch Admin

- Resolves to the Branch Admin profile
- Resolves to role `branch_admin`
- Resolves to the exact assigned branch
- Can access only the assigned branch
- Cannot access another branch
- Cannot access a `NULL` branch identifier
- May retain authorization identity for an assigned inactive branch

#### Inactive Branch Admin

- Resolves to no current profile
- Resolves to no role
- Resolves to no branch
- Receives no Branch Admin authority
- Receives no branch access

#### Active Super Admin

- Resolves to the Super Admin profile
- Resolves to role `super_admin`
- Has no permanent branch assignment
- Is recognized as Super Admin
- Is not misclassified as Branch Admin
- Can access active and inactive branch identifiers
- Cannot access a `NULL` branch identifier

#### Inactive Super Admin

- Resolves to no active profile
- Is not recognized as Super Admin
- Cannot access branches

#### Authenticated account without a profile

- Resolves to no profile
- Resolves to no role
- Resolves to no branch
- Cannot access branches

### Execution-access security

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `service_role`

Direct execution is granted to:

- `authenticated`

The function owner retains owner execution on all six helpers.

### Least-privilege profile access

The protected owner has `SELECT` on exactly:

- `public.profiles.id`
- `public.profiles.role`
- `public.profiles.branch_id`
- `public.profiles.is_active`

The protected owner does not have:

- `SELECT` on `public.profiles.full_name`
- `INSERT` on `public.profiles`
- `UPDATE` on `public.profiles`
- `DELETE` on `public.profiles`
- Persistent `CREATE` on schema `public`
- Required access to schema `auth`
- `BYPASSRLS`

### Protected-role membership

The verified persistent administrative membership is:

- Member role: `postgres`
- Grantor role: `supabase_admin`
- `admin_option = true`
- `inherit_option = false`
- `set_option = false`

The membership does not allow `postgres` to inherit the protected owner's
privileges or use `SET ROLE` to become `swiftpress_function_owner`.

### Static verification

Final executable-content counts were:

- Functions created: 6
- Triggers created: 0
- Tables created: 0
- Policies created: 0
- RLS enablement operations: 0
- `SECURITY DEFINER` functions: 3
- `SECURITY INVOKER` functions: 3
- Approved `current_setting(...)` calls: 3
- `set_config(...)` calls in the migration: 0
- `auth.uid()` calls in the migration: 0
- Permanent Test 028 assertions: 76
- Merge-conflict markers: 0

Static verification result:

- PASS

### Initial targeted-test failure

The first targeted Test 028 execution failed.

Result:

- Exit code: 1
- TAP assertions reached before abort: 34
- Failed assertion: function owner has `USAGE` on schema `auth`
- PostgreSQL error: `permission denied for schema auth`
- Failing dependency: `auth.uid()`
- Test output also reported no final plan because PostgreSQL aborted before
  `finish()`

The original uncommitted implementation attempted to:

- Grant `USAGE` on schema `auth`
- Grant `EXECUTE` on `auth.uid()`
- Call `auth.uid()` from the three `SECURITY DEFINER` readers

The local Supabase environment did not grant those privileges to the protected
function owner.

### Corrective implementation

Because Migration 31 and Test 028 were still uncommitted, the existing task
files were corrected before staging.

The correction:

- Removed the schema `auth` usage grant
- Removed the `auth.uid()` execution grant
- Removed all three `auth.uid()` calls
- Replaced them with exact reads of `request.jwt.claim.sub`
- Added fail-safe handling for missing or empty request-subject values
- Replaced the two obsolete auth-schema privilege assertions
- Preserved the six-function scope
- Preserved the 76-assertion test total
- Required no correction migration because the files were not yet committed

After correction:

- `auth.uid()` occurrences: 0
- `request.jwt.claim.sub` occurrences: 3

### Corrected local database reset

Command:

`npx supabase db reset --local`

Final result:

- PASS
- Exit code: 0
- All 31 migrations applied successfully
- Migration 31 applied successfully
- The earlier auth-schema and `auth.uid()` privilege warnings did not recur

### Database lint

Command:

`npx supabase db lint --local --fail-on error`

Result:

- PASS
- Exit code: 0
- Schema errors: 0
- Output: `No schema errors found`

### Corrected targeted Test 028

Command:

`npx supabase test db .\supabase\tests\database\028_authorization_helpers.test.sql --local`

Result:

- PASS
- Exit code: 0
- Test files: 1
- Assertions: 76
- Failed assertions: 0

### Complete permanent database suite

Command:

`npx supabase test db .\supabase\tests\database --local`

Result:

- PASS
- Exit code: 0
- Test files: 28
- Assertions: 1,636
- Failed files: 0
- Failed assertions: 0

All permanent tests from Test 001 through Test 028 passed.

### Live function catalog verification

The catalog returned exactly six functions.

#### `public.current_profile_id()`

- Return type: `uuid`
- Language: `sql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: true
- Volatility: `STABLE`
- Arguments: 0
- Search path: `{search_path=pg_catalog}`

#### `public.current_user_role()`

- Return type: `public.user_role`
- Language: `sql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: true
- Volatility: `STABLE`
- Arguments: 0
- Search path: `{search_path=pg_catalog}`

#### `public.current_branch_id()`

- Return type: `uuid`
- Language: `sql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: true
- Volatility: `STABLE`
- Arguments: 0
- Search path: `{search_path=pg_catalog}`

#### `public.is_super_admin()`

- Return type: `boolean`
- Language: `sql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: false
- Volatility: `STABLE`
- Arguments: 0
- Search path: `{search_path=pg_catalog}`

#### `public.is_branch_admin_for(uuid)`

- Return type: `boolean`
- Language: `sql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: false
- Volatility: `STABLE`
- Arguments: 1
- Search path: `{search_path=pg_catalog}`

#### `public.can_access_branch(uuid)`

- Return type: `boolean`
- Language: `sql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: false
- Volatility: `STABLE`
- Arguments: 1
- Search path: `{search_path=pg_catalog}`

Catalog verification result:

- PASS

### Git implementation verification

Before staging:

- Exactly two untracked implementation files existed
- No tracked file was modified
- No file was staged
- No unrelated change existed

Staged files:

- `supabase/migrations/20260805194452_create_authorization_helpers.sql`
- `supabase/tests/database/028_authorization_helpers.test.sql`

Staged diff:

- Files changed: 2
- Insertions: 1,339
- Deletions: 0

Staged whitespace check:

- PASS
- Exit code: 0

### Implementation commit

Commit:

`8218608cc53392b9c576a8e509a485c7962c16d9`

Commit message:

`feat(db): add authorization helpers`

Files committed:

- Migration 31
- Permanent Test 028

No unrelated file was included.

### Git push and synchronization

The implementation commit was pushed to:

`origin/database-architecture`

Local HEAD after push:

`8218608cc53392b9c576a8e509a485c7962c16d9`

Remote `origin/database-architecture` after push:

`8218608cc53392b9c576a8e509a485c7962c16d9`

Synchronization result:

- Ahead: 0
- Behind: 0
- Local and remote hashes matched
- Final implementation working tree was clean

### Warnings and notices

#### Initial auth-schema privilege warnings

The first local reset reported:

- `no privileges were granted for "auth"`
- `no privileges were granted for "uid"`

These warnings corresponded to the original uncommitted `auth.uid()` approach.

They were resolved by the approved correction and did not recur after the
corrected reset.

#### Missing seed file

The reset reported:

`WARN: no files matched pattern: supabase/seed.sql`

Impact:

- None
- Migration 31 does not require seed data

#### Supabase CLI update notice

Installed CLI:

`v2.109.1`

Available CLI:

`v2.111.0`

Impact:

- None demonstrated
- Reset, lint, targeted testing, full-suite testing, and catalog verification
  passed

#### pgTAP notices

The tests reported:

`extension "pgtap" already exists, skipping`

Impact:

- None
- This is expected defensive pgTAP setup

#### Repeated untracked-file output

The same two implementation paths appeared twice because both Git status
commands were run consecutively.

This did not indicate duplicate files.

#### Large diff rendering

The complete staged diff command was executed, but the pasted terminal output
displayed only the beginning of the large new-file diff.

The final commit stat and exact staged path list independently confirmed the
complete bounded implementation scope.

### Intentionally excluded

Migration 31 did not implement:

- Row Level Security
- RLS policies
- Customer record-ownership policies
- Branch-management workflows
- Branch activation or deactivation
- Staff creation or replacement
- Role reassignment
- Branch reassignment
- Submission workflows
- Payment workflows
- Queue workflows
- Claim-token workflows
- Release workflows
- Inventory workflows
- Reporting views
- Application code
- API code
- UI code
- Seed data
- Remote Supabase deployment

Migration 31 and Test 028 are now committed and immutable.


## Migration 32 — Protected Branch Lifecycle Functions

**Status:** Completed, verified, architecture-approved, committed, pushed, and
synchronized

**Completion date:** August 6, 2026

**Branch:** `database-architecture`

**Implementation commit:** `3f027cf9b0156ceb7b23be61eb91c8ac618dec4d`

**Commit message:** `feat(db): add protected branch lifecycle functions`

### Files added

- `supabase/migrations/20260805214754_create_branch_lifecycle_functions.sql`
- `supabase/tests/database/029_branch_lifecycle_functions.test.sql`

### Implementation size

- Migration: 200 lines
- Permanent Test 029: 1,162 lines
- Total implementation change: 1,362 insertions
- Deletions: 0
- Previously committed files modified: 0

### Protected functions implemented

Migration 32 implemented:

1. `public.activate_branch(uuid)`
2. `public.deactivate_branch(uuid)`

These functions provide the protected database write path for changing branch
activation state.

### Verified function contracts

Both functions have:

- Return type: `void`
- Language: `plpgsql`
- Owner: `swiftpress_function_owner`
- Security mode: `SECURITY DEFINER`
- Volatility: `VOLATILE`
- Formal arguments: 1
- Argument type: `uuid`
- Search path: `{search_path=pg_catalog}`
- Target-row lock: `FOR UPDATE`

### Authorization contract

Only the active Super Admin may successfully invoke either lifecycle operation.

The functions reject:

- No authenticated request subject
- Active customers
- Active Branch Admins
- Inactive Super Admin profiles
- Authenticated users without a SwiftPress profile

Authorization failures use SQLSTATE:

`42501`

The functions rely on the approved Migration 31 helper:

`public.is_super_admin()`

### Branch activation behavior

`public.activate_branch(uuid)`:

- Rejects a `NULL` branch identifier
- Rejects a nonexistent branch
- Locks the target branch row using `FOR UPDATE`
- Counts active Branch Admin profiles assigned to the branch
- Requires the count to equal exactly one
- Rejects a branch with zero active Branch Admins
- Does not count an inactive Branch Admin
- Activates a valid inactive branch
- Safely accepts repeated activation of a valid active branch
- Preserves the assigned Branch Admin profile
- Revalidates staffing even when the branch is already active
- Leaves branch state unchanged after rejected activation

A `NULL` branch identifier uses SQLSTATE:

`22004`

A nonexistent branch uses SQLSTATE:

`P0002`

An invalid Branch Admin staffing count uses SQLSTATE:

`55000`

### Branch deactivation behavior

`public.deactivate_branch(uuid)`:

- Rejects a `NULL` branch identifier
- Rejects a nonexistent branch
- Locks the target branch row using `FOR UPDATE`
- Changes `branches.is_active` to false
- Safely accepts repeated deactivation
- Does not require an active Branch Admin
- Preserves the branch row
- Preserves the assigned Branch Admin profile
- Preserves historical application records

Deactivation does not automatically deactivate, replace, or remove the
assigned Branch Admin.

### Active-branch staffing invariant

The existing partial unique profile index enforces at most one active Branch
Admin for a branch.

Migration 32 adds the complementary activation rule that a branch must have at
least one active Branch Admin before activation.

Together, these controls require exactly one active Branch Admin for branch
activation.

### Function execution access

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `service_role`

Direct execution is granted to:

- `authenticated`

The protected owner retains function-owner execution.

The `authenticated` execution grant does not grant business authorization.
Both functions separately require an active Super Admin profile.

### Least-privilege branch access

The protected owner has exactly these branch-column privileges:

- `SELECT` on `public.branches.id`
- `SELECT` on `public.branches.is_active`
- `UPDATE` on `public.branches.is_active`

The protected owner cannot update:

- `public.branches.name`
- `public.branches.address`
- `public.branches.queue_paused`
- `public.branches.queue_paused_at`
- `public.branches.queue_paused_by`
- `public.branches.queue_resumed_at`
- `public.branches.queue_resumed_by`

### Existing profile-reader privileges preserved

The protected owner retains only:

- `SELECT` on `public.profiles.id`
- `SELECT` on `public.profiles.role`
- `SELECT` on `public.profiles.branch_id`
- `SELECT` on `public.profiles.is_active`

Migration 32 added no profile mutation privilege.

### Protected-role membership

The verified persistent administrative membership is:

- Member role: `postgres`
- Grantor role: `supabase_admin`
- `admin_option = true`
- `inherit_option = false`
- `set_option = false`

This membership cannot inherit the protected owner's privileges and cannot use
`SET ROLE` to become `swiftpress_function_owner`.

### Static verification

Final executable-content counts were:

- Functions created: 2
- Triggers created: 0
- Tables created: 0
- Policies created: 0
- Executable RLS enablement operations: 0
- `SECURITY DEFINER` functions: 2
- `SECURITY INVOKER` functions: 0
- Permanent Test 029 assertions: 72

The first raw static count reported one RLS occurrence because an explanatory
SQL comment contained the words `enable Row Level Security`.

The comment-aware executable scan confirmed:

- Executable RLS enablement: 0

No migration change was required.

### Initial local reset failure

The first non-debug reset command was:

`npx supabase db reset --local`

Initial result:

- FAIL
- Exit code: 1
- Failure point: `Initialising schema...`
- CLI message: `error running container: exit 1`
- No migration was shown as being applied
- Migration 32 was not identified as the failure source

This was treated as a local-container initialization failure rather than a
migration-content failure.

### Final debug reset

Command:

`npx supabase db reset --local --debug`

Final result:

- PASS
- Exit code: 0
- All 32 migrations applied
- Migration 32 applied successfully
- Both functions were created
- Function ownership transfers completed
- Temporary schema `CREATE` was revoked
- Temporary role membership was revoked
- The migration transaction committed
- Supabase migration history insertion completed
- Containers restarted successfully

### Database lint

Command:

`npx supabase db lint --local --fail-on error`

Result:

- PASS
- Exit code: 0
- Schema errors: 0
- Output: `No schema errors found`

### Targeted Test 029

Command:

`npx supabase test db .\supabase\tests\database\029_branch_lifecycle_functions.test.sql --local`

Result:

- PASS
- Exit code: 0
- Test files: 1
- Assertions: 72
- Failed assertions: 0

### Complete permanent database suite

Command:

`npx supabase test db .\supabase\tests\database --local`

Result:

- PASS
- Exit code: 0
- Test files: 29
- Assertions: 1,708
- Failed files: 0
- Failed assertions: 0

All permanent tests from Test 001 through Test 029 passed.

### Live function catalog verification

The PostgreSQL catalog returned exactly two functions.

#### `public.activate_branch(uuid)`

- Return type: `void`
- Language: `plpgsql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: true
- Volatility: `VOLATILE`
- Arguments: 1
- Search path: `{search_path=pg_catalog}`

#### `public.deactivate_branch(uuid)`

- Return type: `void`
- Language: `plpgsql`
- Owner: `swiftpress_function_owner`
- `SECURITY DEFINER`: true
- Volatility: `VOLATILE`
- Arguments: 1
- Search path: `{search_path=pg_catalog}`

Catalog verification result:

- PASS

### Live privilege verification

The live catalog returned these branch privileges:

- `branches.id` — `SELECT`
- `branches.is_active` — `SELECT`
- `branches.is_active` — `UPDATE`

It also returned the four approved profile-reader privileges:

- `profiles.id` — `SELECT`
- `profiles.role` — `SELECT`
- `profiles.branch_id` — `SELECT`
- `profiles.is_active` — `SELECT`

No additional branch or profile privilege appeared.

Privilege verification result:

- PASS

### Git implementation verification

Before staging:

- Exactly two untracked implementation files existed
- No tracked file was modified
- No file was staged
- No unrelated file existed

Staged files:

- `supabase/migrations/20260805214754_create_branch_lifecycle_functions.sql`
- `supabase/tests/database/029_branch_lifecycle_functions.test.sql`

Staged diff:

- Files changed: 2
- Insertions: 1,362
- Deletions: 0

Staged whitespace check:

- PASS
- Exit code: 0

### Implementation commit

Commit:

`3f027cf9b0156ceb7b23be61eb91c8ac618dec4d`

Commit message:

`feat(db): add protected branch lifecycle functions`

Files committed:

- Migration 32
- Permanent Test 029

No unrelated file was included.

### Git push and synchronization

The implementation commit was pushed to:

`origin/database-architecture`

The first push advanced the remote branch.

A repeated push reported:

`Everything up-to-date`

Local HEAD after push:

`3f027cf9b0156ceb7b23be61eb91c8ac618dec4d`

Remote `origin/database-architecture` after push:

`3f027cf9b0156ceb7b23be61eb91c8ac618dec4d`

Synchronization result:

- Ahead: 0
- Behind: 0
- Local and remote hashes matched
- Final implementation working tree was clean

### Warnings and notices

#### Initial local reset failure

The first reset failed during container/schema initialization.

Impact:

- Temporarily blocked verification
- Did not identify Migration 32 as defective
- Resolved by the successful debug reset

#### Missing seed file

The reset reported:

`WARN: no files matched pattern: supabase/seed.sql`

Impact:

- None
- Migration 32 requires no seed data

#### Supabase CLI update notice

Installed CLI:

`v2.109.1`

Available CLI:

`v2.111.0`

Impact:

- None demonstrated
- Reset, lint, targeted testing, complete-suite testing, and catalog review
  passed

#### pgTAP notices

The tests reported:

`extension "pgtap" already exists, skipping`

Impact:

- None
- Expected defensive test setup

#### Raw RLS static count

The first static count reported one RLS occurrence because it scanned an
explanatory comment.

The executable comment-aware scan confirmed zero RLS operations.

#### Repeated untracked-file output

The two implementation paths appeared twice because two Git status commands
were executed consecutively.

This did not indicate duplicate files.

#### Large diff rendering

The complete staged diff command was executed, but the pasted terminal output
displayed only its beginning because the two new files were large.

The exact staged path list, diff stat, commit output, test results, and catalog
review independently confirmed the bounded implementation scope.

### Intentionally excluded

Migration 32 did not implement:

- Branch creation
- Supabase Auth account creation
- Branch Admin creation
- Branch Admin replacement
- Branch Admin activation or deactivation
- Role reassignment
- Branch reassignment
- Queue Pause
- Queue resume
- Estimate recalculation
- Submission admission enforcement
- Order-creation enforcement
- Row Level Security
- RLS policies
- Reporting views
- Application code
- API code
- UI code
- Seed data
- Remote Supabase deployment

Migration 32 and Test 029 are now committed and immutable.

## Migration 33 — Pricing Configuration Cross-Reference Validation

**Status:** Completed, corrected, verified, architecture-approved, committed,
pushed, and synchronized

**Completion date:** August 6, 2026

**Branch:** `database-architecture`

**Implementation commit:** `a85ef14a3f6989a690a86a745003e8522851ab39`

**Commit message:** `feat(db): add pricing configuration validation`

### Files added

- `supabase/migrations/20260806065542_create_pricing_configuration_cross_reference_validation.sql`
- `supabase/tests/database/030_pricing_configuration_cross_reference_validation.test.sql`

### Implementation size

- Migration: 326 lines
- Permanent Test 030: 914 lines
- Total implementation change: 1,240 insertions
- Deletions: 0
- Previously committed files modified: 0

### Objects implemented

Migration 33 implemented four protected trigger functions:

1. `public.validate_coverage_range()`
2. `public.validate_photo_rate()`
3. `public.validate_document_rate()`
4. `public.validate_tarpaulin_rate()`

It also implemented four triggers:

1. `validate_coverage_range`
   - Table: `public.coverage_tiers`
   - Function: `public.validate_coverage_range()`

2. `validate_photo_rate`
   - Table: `public.photo_print_rates`
   - Function: `public.validate_photo_rate()`

3. `validate_document_rate`
   - Table: `public.document_print_rates`
   - Function: `public.validate_document_rate()`

4. `validate_tarpaulin_rate`
   - Table: `public.tarpaulin_rates`
   - Function: `public.validate_tarpaulin_rate()`

### Shared function contract

All four functions have:

- Formal arguments: 0
- Return type: `trigger`
- Language: `plpgsql`
- Owner: `swiftpress_function_owner`
- Security mode: `SECURITY DEFINER`
- Volatility: `VOLATILE`
- Search path: `{search_path=pg_catalog}`

### Shared trigger contract

All four triggers are:

- Timing: `BEFORE`
- Events: `INSERT OR UPDATE`
- Scope: `FOR EACH ROW`
- Enabled state: normal
- Internal trigger: false
- PostgreSQL catalog `tgtype`: `23`

### Coverage-range behavior

`public.validate_coverage_range()` validates active percentage coverage ranges.

When the proposed row is active and has trigger type `percentage_range`, the
function:

- Acquires a transaction-level advisory lock scoped to `service_code`.
- Reads other active percentage ranges for the same service.
- Excludes the current row during updates.
- Treats minimum and maximum endpoints as inclusive.
- Rejects range overlap.

The function permits:

- Non-overlapping ranges for one service.
- Equivalent ranges for different services.
- Inactive overlapping ranges.

Changing an inactive overlapping range to active is rejected.

Coverage overlap raises SQLSTATE:

`23514`

### Coverage concurrency handling

Coverage validation uses:

`pg_catalog.pg_advisory_xact_lock(...)`

The lock key is derived from the SwiftPress coverage-range namespace and the
service code.

This serializes concurrent active percentage-range changes for the same
service without blocking unrelated services.

### Photo-rate behavior

`public.validate_photo_rate()` reads the referenced Photo Print option
category.

Approved relationships:

- `loose_print` requires a material.
- `package` rejects material.
- `studio_display_only` rejects material.

A missing Photo Print option raises SQLSTATE:

`23503`

An incompatible category/material combination raises SQLSTATE:

`23514`

The validator applies on insert and update.

### Document-rate behavior

`public.validate_document_rate()` requires the document rate and referenced
coverage tier to have the same service code.

A missing coverage tier raises SQLSTATE:

`23503`

A service/tier mismatch raises SQLSTATE:

`23514`

The validator applies on insert and update.

### Tarpaulin-rate behavior

`public.validate_tarpaulin_rate()` reads:

- `tarpaulin_sizes.is_active`
- `tarpaulin_materials.is_active`

An active rate requires an active size and active material.

An inactive rate may preserve inactive parents.

A missing parent raises SQLSTATE:

`23503`

An active rate using an inactive parent raises SQLSTATE:

`23514`

Activating an existing rate revalidates both parents.

### Execution-access security

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The protected owner retains owner execution.

The functions execute automatically through their approved triggers.

### Least-privilege parent-table reads

The protected owner has exactly twelve new column-level `SELECT` privileges.

#### `public.coverage_tiers`

- `id`
- `service_code`
- `trigger_type`
- `minimum_coverage_pct`
- `maximum_coverage_pct`
- `is_active`

#### `public.photo_print_options`

- `id`
- `category`

#### `public.tarpaulin_sizes`

- `id`
- `is_active`

#### `public.tarpaulin_materials`

- `id`
- `is_active`

The protected owner has no approved mutation privilege on these parent tables.

### Protected-role membership

The verified persistent administrative membership is:

- Member role: `postgres`
- Grantor role: `supabase_admin`
- `admin_option = true`
- `inherit_option = false`
- `set_option = false`

This membership cannot inherit the protected owner's privileges and cannot use
`SET ROLE` to become `swiftpress_function_owner`.

### Static verification

The final executable migration contains:

- Functions created: 4
- Triggers created: 4
- Tables created: 0
- Policies created: 0
- RLS enablement operations: 0
- `SECURITY DEFINER` functions: 4
- `SECURITY INVOKER` functions: 0
- Permanent Test 030 assertions: 36
- Prohibited executable operations: 0

Static verification result:

- PASS

### Initial local reset

The initial Migration 33 reset command was:

`npx supabase db reset --local`

Initial result:

- PASS
- Exit code: 0
- All 33 migrations applied
- Four warnings reported that function privileges could not be revoked
- Missing seed-file warning was non-blocking
- Supabase CLI update notice was non-blocking

### Initial targeted Test 030 failure

The first targeted Test 030 execution returned:

- Result: FAIL
- Exit code: 1
- Test files: 1
- Assertions: 36
- Passed assertions: 34
- Failed assertions: 2

Failed assertions:

1. `PUBLIC has no direct execution privilege`
2. `application roles have no direct execution privilege`

### Failure cause

The original uncommitted Migration 33 statement order transferred ownership
before revoking default function execution.

After ownership transfer, the migration session could not remove the relevant
default execution privileges.

The trigger behavior and business validation assertions were not the source of
the failure.

### Corrective implementation

Because Migration 33 and Test 030 were still uncommitted, the migration was
corrected directly before staging.

The correction:

- Moved all four function execution revocations before ownership transfer.
- Preserved the four-function scope.
- Preserved the four-trigger scope.
- Preserved all business behavior.
- Preserved all 36 Test 030 assertions.
- Required no correction migration.
- Required no Test 030 weakening.

### Corrected local reset

Command:

`npx supabase db reset --local`

Final result:

- PASS
- Exit code: 0
- All 33 migrations applied
- Migration 33 applied successfully
- The four ineffective ACL-revocation warnings did not recur
- Local containers restarted successfully

### Final database lint

Command:

`npx supabase db lint --local --fail-on error`

Result:

- PASS
- Exit code: 0
- Schema errors: 0
- Output: `No schema errors found`

### Corrected targeted Test 030

Command:

`npx supabase test db .\supabase\tests\database\030_pricing_configuration_cross_reference_validation.test.sql --local`

Result:

- PASS
- Exit code: 0
- Test files: 1
- Assertions: 36
- Failed assertions: 0

### Complete permanent database suite

Command:

`npx supabase test db .\supabase\tests\database --local`

Result:

- PASS
- Exit code: 0
- Test files: 30
- Assertions: 1,744
- Failed files: 0
- Failed assertions: 0

All permanent tests from Test 001 through Test 030 passed.

### Live function catalog verification

The live PostgreSQL catalog returned exactly four functions:

- `validate_coverage_range()`
- `validate_document_rate()`
- `validate_photo_rate()`
- `validate_tarpaulin_rate()`

Each function has:

- Owner: `swiftpress_function_owner`
- Language: `plpgsql`
- `SECURITY DEFINER`: true
- Volatility: `VOLATILE`
- Formal arguments: 0
- Return type: `trigger`
- Search path: `{search_path=pg_catalog}`

Function catalog result:

- PASS

### Live trigger catalog verification

The catalog returned exactly four triggers.

Each trigger has:

- Correct trigger name
- Correct target table
- Correct trigger function
- `tgtype = 23`
- `tgenabled = O`
- `tgisinternal = false`

Trigger catalog result:

- PASS

### Live privilege verification

The catalog returned exactly the twelve approved column-level parent-table
reads.

No unexpected column privilege appeared in the reviewed table set.

Permanent Test 030 also verified:

- No parent-table mutation privilege
- No retained schema `CREATE`
- No application-role function execution
- Owner execution remains available

Privilege verification result:

- PASS

### Git implementation verification

Before staging:

- Exactly two untracked implementation files existed
- No tracked file was modified
- No file was staged
- No unrelated file existed

Staged files:

- `supabase/migrations/20260806065542_create_pricing_configuration_cross_reference_validation.sql`
- `supabase/tests/database/030_pricing_configuration_cross_reference_validation.test.sql`

Staged diff:

- Files changed: 2
- Insertions: 1,240
- Deletions: 0

Staged whitespace check:

- PASS
- Exit code: 0

### Implementation commit

Commit:

`a85ef14a3f6989a690a86a745003e8522851ab39`

Commit message:

`feat(db): add pricing configuration validation`

Files committed:

- Migration 33
- Permanent Test 030

No unrelated file was included.

### Git push and synchronization

The implementation commit was pushed to:

`origin/database-architecture`

Local HEAD after push:

`a85ef14a3f6989a690a86a745003e8522851ab39`

Remote `origin/database-architecture` after push:

`a85ef14a3f6989a690a86a745003e8522851ab39`

Synchronization result:

- Ahead: 0
- Behind: 0
- Local and remote hashes matched
- Final implementation working tree was clean

### Warnings and notices

#### Initial ACL warnings

The first reset reported four ineffective function-execution revocation
warnings.

Impact:

- Caused two ACL test failures
- Blocking until corrected
- Fully resolved before staging and commitment

#### Missing seed file

The reset reported:

`WARN: no files matched pattern: supabase/seed.sql`

Impact:

- None
- Migration 33 requires no seed data

#### Supabase CLI update notice

Installed CLI:

`v2.109.1`

Available CLI:

`v2.111.0`

Impact:

- None demonstrated

#### pgTAP notices

Tests reported:

`extension "pgtap" already exists, skipping`

Impact:

- None
- Expected defensive setup

#### Initial Supabase catalog rendering

The first `supabase db query` catalog attempt rendered only:

`SELECT 1`

Impact:

- Did not provide readable catalog evidence
- Resolved by rerunning the review through Docker and `psql`

#### Repeated untracked-file output

The same two paths appeared twice because two Git status commands were run.

Impact:

- None
- Did not represent duplicate files

#### Large diff rendering

The complete new-file and staged diff commands were invoked, but the pasted
terminal output displayed only the beginning of the large files.

The exact path list, diff statistics, test output, catalog output, commit
output, and Git synchronization independently confirmed the bounded scope.

### Intentionally excluded

Migration 33 did not implement:

- `validate_service_contract`
- `validate_photo_option`
- `validate_tarpaulin_size`
- Inventory-usage selector compatibility
- Inventory-usage active-parent validation
- Automated Cost Computation
- Submission costing
- Order costing
- Payment workflows
- Row Level Security
- RLS policies
- Reporting views
- API code
- UI code
- Seed data
- Remote Supabase deployment

Migration 33 and Test 030 are now committed and immutable.

## Migration 34 — Service Contract and Tarpaulin Size Validation Foundation

**Status:** Completed, corrected, verified, committed, pushed, and synchronized

**Completion date:** August 6, 2026

**Branch:** `database-architecture`

**Implementation commit:** `15646b7a3590e0dddd9d886718f129e76c18e11a`

**Commit message:** `feat(db): add service and Tarpaulin size validation`

### Files added

- `supabase/migrations/20260806085544_create_service_contract_and_tarpaulin_size_validation.sql`
- `supabase/tests/database/031_service_contract_and_tarpaulin_size_validation.test.sql`

### Implementation size

- Migration: 267 lines
- Permanent Test 031: 1,081 lines
- Total implementation: 1,348 insertions
- Deletions: 0
- Previously tracked files modified: 0

### Objects implemented

Migration 34 implemented:

1. `public.validate_service_contract()`
2. `public.validate_tarpaulin_size()`

It also created:

1. `validate_service_contract`
   - Table: `public.services`
   - Timing: `BEFORE`
   - Events: `INSERT OR UPDATE`
   - Scope: `FOR EACH ROW`

2. `validate_tarpaulin_size`
   - Table: `public.tarpaulin_sizes`
   - Timing: `BEFORE`
   - Events: `INSERT OR UPDATE`
   - Scope: `FOR EACH ROW`

Migration 34 also established the required
`public.tarpaulin_settings` singleton row when absent.

### Service-contract validation

`public.validate_service_contract()` enforces the fixed operational contract
for the five approved SwiftPress services.

B&W Print, Colored Print, and Book Binding require:

- Registered orders
- Walk-in orders
- Automated File Analysis
- Standard queue lane
- Queue-based estimates

Photo Print requires:

- Registered orders
- Walk-in orders
- No Automated File Analysis
- Standard queue lane
- Queue-based estimates

Tarpaulin Printing requires:

- Registered orders
- No walk-in orders
- No Automated File Analysis
- Exactly one file
- Tarpaulin queue lane
- Production-window estimates

Standard-service maximum-file values and nonempty file-format arrays remain
configuration-driven.

### Tarpaulin settings singleton

The migration inserts `public.tarpaulin_settings.id = 1` only when missing.

It uses:

`ON CONFLICT (id) DO NOTHING`

An existing settings row is not overwritten.

Verified defaults:

- Unit: feet
- Minimum dimensions: `1 × 1`
- Maximum dimensions: `6 × 25`
- Increment: 1 foot
- Maximum quantity: 10
- Recommended resolution: 150 DPI
- Production basis: calendar days
- Provisional: true

### Tarpaulin-size validation

`public.validate_tarpaulin_size()` enforces:

- Required singleton settings presence
- Normalized short and long sides
- Configured minimum bounds
- Configured maximum bounds
- Configured increment alignment
- Active and inactive row validation
- Insert and update validation

Missing settings raise SQLSTATE `55000`.

Invalid dimensions raise SQLSTATE `23514`.

### Function catalog contracts

`public.validate_service_contract()`:

- Owner: `swiftpress_function_owner`
- Language: `plpgsql`
- Security mode: `SECURITY INVOKER`
- Volatility: `VOLATILE`
- Arguments: 0
- Return type: `trigger`
- Search path: `{search_path=pg_catalog}`

`public.validate_tarpaulin_size()`:

- Owner: `swiftpress_function_owner`
- Language: `plpgsql`
- Security mode: `SECURITY DEFINER`
- Volatility: `VOLATILE`
- Arguments: 0
- Return type: `trigger`
- Search path: `{search_path=pg_catalog}`

### Trigger catalog contracts

Both triggers are:

- Enabled normally
- Noninternal
- `tgtype = 23`

### Execution security

Direct effective execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The protected owner retains owner execution.

### Least-privilege settings access

The protected owner has exactly six column-level `SELECT` privileges:

- `id`
- `minimum_short_side_ft`
- `minimum_long_side_ft`
- `maximum_short_side_ft`
- `maximum_long_side_ft`
- `dimension_increment_ft`

No approved settings mutation privilege exists.

### Initial targeted Test 031 failure

The first targeted Test 031 run returned:

- Files: 1
- Assertions: 41
- Passed: 28
- Failed: 13
- Exit code: 1
- Result: FAIL

Tests 29–39 received PostgreSQL error `42501` instead of their expected
validation results.

Tests 40–41 found no exception because their fixture rows had not been created
after the earlier permission failures.

### Failure cause

The original uncommitted function query used:

`FOR SHARE`

The protected owner had only the approved column-level `SELECT` privileges.

The locking clause required a privilege incompatible with the approved
read-only function-owner boundary.

### Corrective implementation

Before staging or commitment:

- Executable `FOR SHARE` was removed.
- No `GRANT UPDATE` was introduced.
- Test 031 remained unchanged.
- The two-function and two-trigger scope remained unchanged.
- No correction migration was required.

### Corrected local reset

Command:

`npx supabase db reset --local`

Result:

- PASS
- Exit code: 0
- All 34 migrations applied
- Migration 34 applied successfully

### Final database lint

Command:

`npx supabase db lint --local --fail-on error`

Result:

- PASS
- Exit code: 0
- Schema errors: 0

### Corrected targeted Test 031

Command:

`npx supabase test db .\supabase\tests\database\031_service_contract_and_tarpaulin_size_validation.test.sql --local`

Result:

- PASS
- Exit code: 0
- Files: 1
- Assertions: 41
- Failed assertions: 0

### Complete database suite

Command:

`npx supabase test db .\supabase\tests\database --local`

Result:

- PASS
- Exit code: 0
- Files: 31
- Assertions: 1,785
- Failed files: 0
- Failed assertions: 0

All Tests 001–031 passed.

### Initial catalog-query failure

The first catalog query failed with:

`column "function_identity" does not exist`

The query attempted:

`ORDER BY function_identity::text`

The alias could be used directly in `ORDER BY`, but not inside that cast
expression.

This was a read-only verification-query error and did not indicate a database
implementation failure.

### Corrected live catalog review

The corrected query returned:

- Functions: 2
- Triggers: 2
- Settings column privileges: 6
- Tarpaulin settings rows: 1
- Protected-owner membership rows: 1
- Exit code: 0

The catalog confirmed:

- Exact function identities
- Exact function owners
- Correct invoker and definer security modes
- Correct trigger mappings
- `tgtype = 23`
- Enabled and noninternal triggers
- Exactly six settings-column reads
- Approved singleton settings defaults
- `inherit_option = false`
- `set_option = false`

### Static verification

Final static counts:

- Functions: 2
- Triggers: 2
- Tables: 0
- Policies: 0
- RLS operations: 0
- Conflict-safe inserts: 1
- `SECURITY DEFINER`: 1
- `SECURITY INVOKER`: 1
- Test assertions: 41
- Executable `FOR SHARE`: 0
- `GRANT UPDATE`: 0

No prohibited executable content, merge-conflict marker, or trailing
whitespace was reported.

### Git implementation verification

Before staging:

- Exactly two untracked implementation files
- No tracked modifications
- Nothing staged
- No unrelated files

Staged diff:

- Files: 2
- Insertions: 1,348
- Deletions: 0

Staged diff check:

- PASS
- Exit code: 0

### Implementation commit and push

Commit:

`15646b7a3590e0dddd9d886718f129e76c18e11a`

Commit message:

`feat(db): add service and Tarpaulin size validation`

Push:

- Successful
- Remote advanced from `6df2103` to `15646b7`

Post-push local HEAD:

`15646b7a3590e0dddd9d886718f129e76c18e11a`

Post-push remote HEAD:

`15646b7a3590e0dddd9d886718f129e76c18e11a`

Synchronization:

- Ahead: 0
- Behind: 0
- Working tree: clean

### Warnings and notices

#### Missing seed file

`WARN: no files matched pattern: supabase/seed.sql`

Impact:

- None
- Migration 34 requires no external seed file

#### Supabase CLI update notice

Installed:

`v2.109.1`

Available:

`v2.111.0`

Impact:

- None demonstrated

#### Extension notices

`pgcrypto` and `pgtap` already existed and were skipped.

Impact:

- None

#### Generic Docker/Gordon suggestion

Displayed after the initial targeted failure.

Impact:

- None
- The failure was diagnosed directly from PostgreSQL error output

#### Large diff display

The full diff commands were invoked, but the pasted terminal output displayed
only the beginning of the two large files.

Exact file paths, line counts, statistics, tests, catalog output, commit scope,
and Git synchronization confirmed the bounded implementation.

### Deferred work

Migration 34 intentionally does not implement:

- `public.validate_photo_option()`
- Photo package JSON validation
- Parent-side Tarpaulin settings mutation validation
- Automated File Analysis processing
- Automated Cost Computation
- Row Level Security
- Policies
- Views
- Application code
- Remote Supabase deployment

`public.validate_photo_option()` remains deferred pending a separate
architecture decision.

Parent-side Tarpaulin settings mutation validation remains deferred because
Migration 34 validates size writes but does not prevent a later settings
change from making an existing size incompatible.

Migration 34 and Test 031 are now immutable.

## Migration 35 — Inventory Usage Rule Selector Validation Foundation

**Status:** Completed, corrected, verified, committed, pushed, and synchronized

**Completion date:** August 6, 2026

**Branch:** `database-architecture`

**Implementation commit:** `1f23fb714119158a32d1f7ebcc6278c249f7035d`

**Commit message:** `feat(db): validate inventory usage selectors`

### Files added

- `supabase/migrations/20260806095658_create_inventory_usage_rule_selector_validation.sql`
- `supabase/tests/database/032_inventory_usage_rule_selector_validation.test.sql`

### Implementation size

- Migration: 404 lines
- Permanent Test 032: 1,545 lines
- Total implementation: 1,949 insertions
- Deletions: 0
- Previously tracked files modified: 0

### Database objects implemented

Migration 35 implemented:

1. `public.validate_inventory_usage_rule()`

It also created:

1. `validate_inventory_usage_rule`
   - Table: `public.inventory_usage_rules`
   - Timing: `BEFORE`
   - Events: `INSERT OR UPDATE`
   - Scope: `FOR EACH ROW`
   - Catalog type: `tgtype = 23`
   - Enabled: normally
   - Internal: false

### Function catalog contract

`public.validate_inventory_usage_rule()`:

- Owner: `swiftpress_function_owner`
- Language: `plpgsql`
- Security mode: `SECURITY DEFINER`
- Volatility: `VOLATILE`
- Arguments: 0
- Return type: `trigger`
- Search path: `{search_path=pg_catalog}`

### Selector-family validation

#### B&W Print and Colored Print

May use:

- `paper_size`
- `coverage_tier_id`
- `finishing_code`

May not use:

- `photo_option_id`
- `photo_material`
- `tarpaulin_material_id`
- `tarpaulin_addon_code`

#### Book Binding

May use:

- `paper_size`
- `finishing_code`

May not use:

- `coverage_tier_id`
- `photo_option_id`
- `photo_material`
- `tarpaulin_material_id`
- `tarpaulin_addon_code`

Book Binding does not use page-coverage pricing.

#### Photo Print

May use:

- `photo_option_id`
- `photo_material`
- `finishing_code`

May not use:

- `paper_size`
- `coverage_tier_id`
- `tarpaulin_material_id`
- `tarpaulin_addon_code`

#### Tarpaulin Printing

May use:

- `tarpaulin_material_id`
- `tarpaulin_addon_code`

May not use:

- `paper_size`
- `coverage_tier_id`
- `photo_option_id`
- `photo_material`
- `finishing_code`

### Required-selector boundary

Migration 35 validates compatibility only.

It does not invent:

- Required selectors
- Required selector combinations
- Mutually exclusive compatible selectors
- A complete service-by-consumption-basis truth table

Selectorless compatible rules remain valid.

### Persisted-parent validation

The validator checks the persisted database for:

- Service
- Inventory item
- Coverage tier
- Photo Print option
- Finishing option
- Tarpaulin material
- Tarpaulin add-on

Missing persisted records raise SQLSTATE `23503`.

### Active-parent validation

An active rule requires:

- Active service
- Active inventory item
- Active selected coverage tier
- Active and orderable selected Photo Print option
- Active selected finishing option
- Active selected Tarpaulin material
- Active selected Tarpaulin add-on

Inactive rules may preserve inactive but otherwise compatible parents.

Inactive rules must still reference existing parents.

### Coverage-tier ownership

A selected coverage tier must belong to the rule's service.

A B&W Print tier cannot be used by Colored Print.

A Colored Print tier cannot be used by B&W Print.

### Photo option validation

A selected Photo Print option must exist.

`studio_display_only` is always rejected.

An active rule requires an active and orderable Photo Print option.

### Finishing validation

A selected finishing option must exist.

`folder` is always rejected because Folder is not inventory-tracked under the
approved SwiftPress scope.

An active rule requires an active finishing option.

### Tarpaulin material validation

A selected Tarpaulin material must exist.

An active rule requires an active material.

When the material has a non-null `inventory_item_id`, it must equal the rule's
selected inventory item.

### Tarpaulin add-on validation

A selected Tarpaulin add-on must exist.

An active rule requires an active add-on.

### Update-path validation

The trigger revalidates the complete proposed row on update.

Updates cannot introduce:

- Irrelevant selectors
- Inactive parents while keeping the rule active
- Coverage-tier ownership mismatches
- Photo Studio display-only options
- Folder
- Tarpaulin inventory-item mismatches

### Error contract

Missing persisted references:

- SQLSTATE `23503`

Semantic incompatibility:

- SQLSTATE `23514`

### Function execution security

Direct effective execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

`swiftpress_function_owner` retains owner execution privilege.

### Protected-owner read privileges

The verified cumulative selector-validation dependency set contains exactly
22 column-level `SELECT` privilege rows across:

- `public.services`
- `public.inventory_items`
- `public.coverage_tiers`
- `public.photo_print_options`
- `public.finishing_options`
- `public.tarpaulin_materials`
- `public.tarpaulin_addon_options`

### Mutation privilege boundary

Live catalog review returned:

- Table-level mutation rows: 0
- Column-level mutation rows: 0

No relevant:

- `INSERT`
- `UPDATE`
- `DELETE`
- `TRUNCATE`
- `TRIGGER`
- `REFERENCES`

privilege was added.

### Protected-role membership

Catalog verification returned:

- Member role: `postgres`
- Grantor role: `supabase_admin`
- Admin option: true
- Inherit option: false
- Set option: false

No persistent role can inherit or assume the protected owner.

### Row-locking boundary

Final static review confirmed:

- Executable `FOR SHARE`: 0
- Executable `FOR UPDATE`: 0
- `GRANT UPDATE`: 0

The validator uses protected reads only.

### Static implementation review

Final counts:

- `CREATE FUNCTION`: 1
- `CREATE TRIGGER`: 1
- `CREATE TABLE`: 0
- `CREATE POLICY`: 0
- RLS operations: 0
- `SECURITY DEFINER`: 1
- `FOR SHARE`: 0
- `FOR UPDATE`: 0
- `GRANT UPDATE`: 0
- Permanent Test 032 assertions: 52

The prohibited-content scan passed.

### Initial Test 032 fixture failure

The first Test 032 execution stopped during fixture setup.

Observed result:

- Assertions reached: 19
- Assertion failures before the fixture error: 0
- Underlying process status: 3
- Supabase CLI exit code: 1
- Result: FAIL
- TAP parsing reported no final plan because execution stopped before
  `finish()`

Cause:

The fixture inserted:

- Add-on: `four_corner_eyelets`
- Charging basis: `included_in_base`
- `is_default = false`

The committed Tarpaulin add-on contract requires:

- `four_corner_eyelets.is_default = true`

### First bounded correction

Only Test 032 was corrected.

The fixture was changed to:

- `four_corner_eyelets.is_default = true`

The conflict-safe fixture update was also made authoritative for the required
default and provisional values.

Migration 35 was unchanged.

The committed database constraint was not disabled, removed, or weakened.

### Second Test 032 failure

The next Test 032 execution reached all 52 assertions.

Result:

- Files: 1
- Assertions: 52
- Failed: 2
- Exit code: 1
- Result: FAIL

Failure 27:

- Book Binding valid-insert fixture contained an invalid UUID literal
- PostgreSQL error: `22P02`

Failure 52:

- Expected valid stored rules: 7
- Actual valid stored rules: 6

The final count failure was downstream from the invalid Book Binding insert.

### Second bounded correction

The malformed inventory-item UUID was corrected to:

`00000000-0000-0000-0000-000000320101`

Migration 35 remained unchanged.

No assertion was removed.

### Third Test 032 failure

The next execution produced:

- Files: 1
- Assertions: 52
- Failed: 1
- Exit code: 1
- Result: FAIL

Failure 52:

- Expected valid stored rules: 7
- Actual valid stored rules: 6

The Book Binding insert now succeeded but used the active inventory-item
fixture identifier as the rule's own identifier.

The final count queried the intended Book Binding rule identifier and therefore
did not find that row.

### Final bounded correction

The Book Binding fixture was corrected to:

- Rule ID:
  `00000000-0000-0000-0000-000000320503`
- Inventory item ID:
  `00000000-0000-0000-0000-000000320101`

The second UUID remained the active inventory-item fixture.

No migration change was required.

No assertion was removed or weakened.

The expected total remained seven valid stored rules.

### Final local reset

Command:

`npx supabase db reset --local`

Result:

- PASS
- Exit code: 0
- All 35 migrations applied
- Migration 35 applied successfully

### Database lint

Command:

`npx supabase db lint --local --fail-on error`

Result:

- PASS
- Exit code: 0
- Schema errors: 0

### Immutable structural Test 022

Command:

`npx supabase test db .\supabase\tests\database\022_inventory_usage_rules.test.sql --local`

Result:

- PASS
- Exit code: 0
- Files: 1
- Assertions: 87
- Failed assertions: 0

### Final targeted Test 032

Command:

`npx supabase test db .\supabase\tests\database\032_inventory_usage_rule_selector_validation.test.sql --local`

Result:

- PASS
- Exit code: 0
- Files: 1
- Assertions: 52
- Failed assertions: 0

### Complete database suite

Command:

`npx supabase test db .\supabase\tests\database --local`

Result:

- PASS
- Exit code: 0
- Files: 32
- Assertions: 1,837
- Failed files: 0
- Failed assertions: 0

All Tests 001–032 passed.

### Live catalog review

The live catalog confirmed:

- Approved functions: 1
- Approved triggers: 1
- Function owner: `swiftpress_function_owner`
- Function security mode: `SECURITY DEFINER`
- Function language: `plpgsql`
- Function volatility: `VOLATILE`
- Function arguments: 0
- Function return type: `trigger`
- Function search path: `{search_path=pg_catalog}`
- Trigger table: `inventory_usage_rules`
- Trigger `tgtype`: 23
- Trigger enabled: `O`
- Trigger internal: false
- Cumulative selector-table column privileges: 22
- Relevant table-level mutation privileges: 0
- Relevant column-level mutation privileges: 0
- Unsafe role memberships: 0
- Catalog exit code: 0

### Git implementation review

Before staging:

- Exactly two untracked implementation files
- No tracked modifications
- No unrelated files
- Nothing staged

Staged diff:

- Files: 2
- Insertions: 1,949
- Deletions: 0

Staged diff check:

- PASS
- Exit code: 0

### Implementation commit

Commit:

`1f23fb714119158a32d1f7ebcc6278c249f7035d`

Commit message:

`feat(db): validate inventory usage selectors`

Commit scope:

- Added Migration 35
- Added Test 032
- No other file

### Implementation push

Remote branch:

`origin/database-architecture`

Push result:

- Successful
- Remote advanced from `0ff062e` to `1f23fb7`

Post-push local HEAD:

`1f23fb714119158a32d1f7ebcc6278c249f7035d`

Post-push remote HEAD:

`1f23fb714119158a32d1f7ebcc6278c249f7035d`

Synchronization:

- Ahead: 0
- Behind: 0
- Working tree: clean

### Warnings and notices

#### Missing seed file

`WARN: no files matched pattern: supabase/seed.sql`

Impact:

- None
- Migration 35 requires no external seed file

#### Supabase CLI update notice

Installed:

`v2.109.1`

Available:

`v2.111.0`

Impact:

- None demonstrated

#### Existing extension notices

`pgcrypto` and `pgtap` already existed and were skipped.

Impact:

- None

#### Generic Docker/Gordon suggestion

Displayed after failed targeted test executions.

Impact:

- None
- Failures were test-fixture defects, not an unresolved Docker problem

#### Large diff output

The complete new-file diff commands were executed, but the pasted terminal
output displayed only the beginning of the two large files.

Exact paths, line counts, static counts, staged statistics, permanent tests,
catalog output, commit scope, and Git synchronization established the bounded
implementation.

### Deferred work

Migration 35 intentionally does not implement:

- Required-selector combinations
- `consumption_basis` service-family validation
- `formula_parameters` semantic validation
- Inventory consumption calculation
- Automatic inventory deduction
- Branch-inventory locking
- Inventory transaction creation
- Restocking
- Reconciliation
- Parent-side configuration mutation protection
- Parent deactivation coordination
- Provisional approval or promotion
- `public.validate_photo_option()`
- Photo package JSON validation
- Row Level Security
- RLS policies
- Views
- Reports
- Application code
- API code
- UI code
- Remote Supabase deployment

Migration 35 validates child inserts and updates but does not prevent a later
parent deactivation or configuration change from making an active rule
incompatible.

Migration 35 and Test 032 are now immutable.


## Migration 36 — Registered-Customer Profile Provisioning Foundation

### Status

Completed, locally verified, architecture-reviewed, committed, pushed, and
synchronized.

Migration 36 and Permanent Test 033 are now complete and immutable.

### Files Added

- Migration:
  `supabase/migrations/20260806180857_create_registered_customer_profile_provisioning.sql`
- Permanent pgTAP test:
  `supabase/tests/database/033_registered_customer_profile_provisioning.test.sql`

### Implementation Size

- Migration:
  168 lines
- Permanent test:
  739 lines
- Total implementation:
  907 insertions and 0 deletions

### Implementation Commit

- Commit:
  `c16bea5a2dc3740e602e1d9f1fb881806e1f355a`
- Commit message:
  `feat(db): provision registered customer profiles`

### Implemented Function
  public.provision_registered_customer_profile()


## Slice A.1 — Public Application Foundation, Homepage, and Shared Error Experience

### Status

Completed, functionally verified, architecture-reviewed, committed, pushed,
and synchronized.

### Completion Date

August 7, 2026

### Branch

`database-architecture`

### Implementation Commit

- Commit:
  `40695bd1e6d1527fe1d40855b9768d0fc8b2f6be`
- Message:
  `feat(app): build public application foundation`

### Baseline Before Implementation

The package began from the verified repository state:

- Branch:
  `database-architecture`
- Local HEAD:
  `d4e6063bf8ea1ac90d43fddb5cfbbaa578b57df2`
- Remote HEAD:
  `d4e6063bf8ea1ac90d43fddb5cfbbaa578b57df2`
- Ahead:
  0
- Behind:
  0
- Working tree:
  Clean
- Database migrations:
  36
- Permanent database pgTAP tests:
  33
- Passing database assertions:
  1,874
- Migration 36 implementation commit:
  Present in current Git history

### Files Modified

- `app/globals.css`
- `app/layout.tsx`
- `app/page.tsx`

### Files Created

- `app/error.tsx`
- `app/global-error.tsx`
- `app/not-found.tsx`
- `components/brand/swiftpress-wordmark.tsx`
- `components/feedback/error-state.tsx`
- `components/home/hero-section.tsx`
- `components/home/how-it-works-section.tsx`
- `components/home/services-section.tsx`
- `components/layout/public-footer.tsx`
- `components/layout/public-header.tsx`
- `components/ui/action-link.tsx`

### Files Removed

- `app/test/page.tsx`
- `lib/supabase.ts`

### Diff Summary

Final implementation commit:

- 16 changed paths
- 708 insertions
- 144 deletions

### Homepage Foundation

The starter Next.js page was replaced by the SwiftPress public homepage.

The homepage is composed from:

- `PublicHeader`
- `HeroSection`
- `ServicesSection`
- `HowItWorksSection`
- `PublicFooter`

Shared public components include:

- `SwiftPressWordmark`
- `ActionLink`
- `ErrorState`

### Public Header

The public header provides:

- SwiftPress home identity
- Services navigation
- How It Works navigation
- Sign In action
- Start Printing action

Current route destinations:

- Sign In:
  `/login`
- Start Printing:
  `/register`

Those authentication routes are intentionally not implemented by Slice A.1.

### Approved Service Content

The homepage presents exactly five approved orderable services:

1. Black-and-White Printing
2. Colored Printing
3. Book Binding
4. Photo Print
5. Tarpaulin Printing

Tarpaulin Printing is explicitly identified as:

`Registered Customers Only`

The homepage excludes:

- Scanned Document
- Photo Studio as an orderable service
- Fabricated services
- Authoritative prices

### Registered Customer Public Information

The homepage communicates the approved Registered Customer flow at a public
informational level:

- Permanent verified account
- Active-branch selection
- Eligible service selection
- File upload and configuration
- Cost review
- Approved online payment path
- Tracking
- Claiming

No authenticated behavior is implemented yet.

### Guest/Walk-in Public Information

The homepage communicates the approved Guest/Walk-in flow at a public
informational level:

- Physical branch QR entry
- QR-associated branch
- Eligible walk-in services
- File upload and configuration
- Cost review
- Cash or counter-GCash payment
- Temporary tracking and claiming flow

Walk-in customers are not presented Tarpaulin Printing as an available order
path.

### Removed Starter and Temporary Behavior

The implementation removed:

`app/test/page.tsx`

This route previously performed temporary browser-side database connection
testing and was not part of the approved production application.

The implementation also removed:

`lib/supabase.ts`

The removed file represented only a primitive browser Supabase client and did
not provide the required final Next.js browser/server session architecture.

No replacement Supabase client was added in Slice A.1.

### Next.js Version and Local Documentation Review

Installed Next.js version:

`16.2.10`

Before implementation, the installed local Next.js documentation under
`node_modules/next/dist/docs/` was reviewed.

Relevant documentation included:

- Page convention
- Layout convention
- Error convention
- Not Found convention
- Metadata documentation
- Link documentation

The local framework documentation established that:

- `error.tsx` must be a Client Component
- `unstable_retry()` is available in Next.js 16.2
- `unstable_retry()` is preferred for the applicable retry behavior
- `global-error.tsx` must define its own `<html>` and `<body>`
- Global Error is documented inside `error.md`

An earlier package assumption that a separate `global-error.md` should exist was
corrected before final implementation.

The `.md` files under `node_modules/next/dist/docs/` are installed framework
documentation and are not SwiftPress project documents.

They are not to be edited or committed.

### Error Foundation

Implemented:

- `app/not-found.tsx`
- `app/error.tsx`
- `app/global-error.tsx`
- shared `ErrorState`

The error interfaces:

- Use SwiftPress branding
- Provide safe user-facing explanations
- Provide Return Home behavior
- Use Retry where applicable
- Use `unstable_retry()` for the approved Next.js error retry mechanism
- Do not display raw `error.message`
- Do not display stack traces
- Do not expose database or environment details

### Smooth-Scroll Framework Correction

The global application CSS uses:

`scroll-behavior: smooth`

During development, Next.js reported that the root `<html>` element should
declare:

`data-scroll-behavior="smooth"`

The application layout and global-error document were corrected accordingly.

After the correction, the previous Next.js smooth-scroll warning no longer
appeared.

### Static Architecture Verification

Static verification confirmed:

- Temporary `test_connection` source code absent
- Create Next App starter content absent
- Scanned Document absent
- Photo Studio absent from orderable homepage content
- Testimonials absent
- Newsletter content absent
- Social-media promotion absent
- Unsupported same-day claim absent
- Supabase client creation absent
- Service-role usage absent
- Frontend protected-state authority absent
- All five approved service names present
- Tarpaulin Registered Customer-only label present
- `error.tsx` is a Client Component
- `error.tsx` uses `unstable_retry`
- `global-error.tsx` is a Client Component
- `global-error.tsx` uses `unstable_retry`
- `global-error.tsx` contains its own `<html>` and `<body>`
- Raw `error.message` is not rendered

### Verification Results

#### Source Whitespace

Result:

`PASS`

#### TypeScript

Command:
.\node_modules\.bin\tsc.cmd --noEmit

## Migration 37 — Authentication-Safe Application Base-Table Access Lockdown

### Status

Completed, architecture-reviewed, verified, committed, pushed, and synchronized.

### Completion Date

August 7, 2026

### Delivery Slice

Slice A.2a — Authentication-Safe Application Base-Table Access Lockdown

### Branch

`database-architecture`

### Implementation Commit

- Commit:
  `3021ad3a04fe37e24832d72267c29035250b379b`
- Message:
  `feat(db): lock down application base table access`

### Files Added

- `supabase/migrations/20260807102530_lock_down_application_base_table_access.sql`
- `supabase/tests/database/034_application_base_table_access_lockdown.test.sql`

### Implementation Size

- Migration:
  70 lines
- Permanent Test 034:
  237 lines
- Total implementation change:
  307 insertions
- Deletions:
  0
- Previously committed files modified:
  0

### Baseline Before Implementation

The implementation began from the verified post-Slice-A.1 documentation
checkpoint.

Pre-implementation repository conditions included:

- Branch:
  `database-architecture`
- Local and remote repository synchronized
- Working tree clean
- 40 of 40 application tables implemented
- 36 committed migrations
- 33 permanent pgTAP files
- 1,874 passing database assertions
- Migration 36 implementation commit present in current history
- Slice A.1 public application foundation present
- Primitive `lib/supabase.ts` removed
- Temporary `app/test/page.tsx` removed

### Purpose

Migration 37 establishes the database direct-access prerequisite required before
browser authentication is connected.

It explicitly removes direct table privileges from:

- `PUBLIC`
- `anon`
- `authenticated`

for exactly the 40 approved SwiftPress application base tables.

The objective is fail-closed browser-facing database access.

Authentication alone must not give a browser user direct table authority.

### Migration Contract

Migration 37 performs:

`REVOKE ALL PRIVILEGES`

on exactly the 40 application tables from:

- `PUBLIC`
- `anon`
- `authenticated`

The migration is wrapped in:

- `BEGIN`
- `COMMIT`

### Application Tables Protected

The migration covers exactly:

1. `branches`
2. `profiles`
3. `shop_settings`
4. `services`
5. `coverage_tiers`
6. `photo_print_options`
7. `finishing_options`
8. `inventory_items`
9. `document_print_rates`
10. `book_binding_rates`
11. `photo_print_rates`
12. `finishing_rates`
13. `tarpaulin_settings`
14. `tarpaulin_sizes`
15. `tarpaulin_materials`
16. `tarpaulin_rates`
17. `tarpaulin_addon_options`
18. `tarpaulin_addon_rates`
19. `etc_baselines`
20. `guest_sessions`
21. `order_submissions`
22. `orders`
23. `order_files`
24. `submission_finishing_items`
25. `submission_tarpaulin_details`
26. `submission_tarpaulin_addons`
27. `file_analyses`
28. `file_page_analyses`
29. `submission_cost_items`
30. `payments`
31. `queue_entries`
32. `order_estimates`
33. `order_status_history`
34. `claim_tokens`
35. `release_records`
36. `notifications`
37. `push_subscriptions`
38. `branch_inventory`
39. `inventory_usage_rules`
40. `inventory_transactions`

### Explicitly Unchanged

Migration 37 does not:

- Create a table
- Drop a table
- Alter a table
- Create a column
- Modify a column
- Modify a constraint
- Modify an index
- Create a function
- Alter a function
- Drop a function
- Create a trigger
- Alter a trigger
- Drop a trigger
- Enable Row Level Security
- Disable Row Level Security
- Create a policy
- Modify a policy
- Drop a policy
- Modify function EXECUTE privileges
- Modify `swiftpress_function_owner`
- Modify `service_role`
- Modify sequence privileges
- Alter default privileges
- Modify application data
- Modify existing migrations
- Modify existing permanent tests

### Permanent Test 034

Permanent Test 034 contains exactly 7 assertions.

#### Assertion 1

Verifies that the access-lockdown contract contains exactly 40 application
tables.

#### Assertion 2

Verifies that all 40 approved application tables exist.

#### Assertion 3

Verifies that:

- `PUBLIC`
- `anon`
- `authenticated`

have no direct table ACL across the protected application-table set.

#### Assertion 4

Verifies that no residual column privileges remain for:

- `PUBLIC`
- `anon`
- `authenticated`

on the protected application tables.

#### Assertion 5

Verifies that `anon` has no effective direct application-table privileges.

Checked privilege types:

- `SELECT`
- `INSERT`
- `UPDATE`
- `DELETE`
- `TRUNCATE`
- `REFERENCES`
- `TRIGGER`

#### Assertion 6

Verifies that `authenticated` has no effective direct application-table
privileges across the same privilege types.

#### Assertion 7

Verifies that `authenticated` still has `EXECUTE` on all six approved
authorization helpers.

### Preserved Authorization Helpers

The following remain directly executable by `authenticated`:

- `public.current_profile_id()`
- `public.current_user_role()`
- `public.current_branch_id()`
- `public.is_super_admin()`
- `public.is_branch_admin_for(uuid)`
- `public.can_access_branch(uuid)`

This is an intentional security distinction.

Direct table access is denied.

Approved protected helper execution remains available.

### Initial Local Supabase Container Interruption

Before the implementation files were created, the local PostgreSQL container
was found stopped.

Observed state:

- Container:
  `supabase_db_swiftpress`
- Status:
  exited
- Exit code:
  `137`
- `OOMKilled`:
  false
- Restart policy:
  `unless-stopped`
- Persistent database volume:
  still mounted

Multiple local Supabase service containers had also exited.

PostgreSQL logs showed that, before the later container exit, PostgreSQL had:

- Detected an earlier unclean shutdown
- Performed automatic recovery
- Completed recovery successfully
- Reached:
  `database system is ready to accept connections`
- Continued normal checkpoints afterward

No PostgreSQL corruption error, volume-loss error, or schema failure was
identified.

The local stack was restored using the normal Supabase local stop/start
workflow.

No container or database volume was manually deleted.

No destructive recovery command was used.

### Read-Only Pre-Implementation Privilege Inspection

After local Supabase was restored, a read-only PostgreSQL catalog query was used
to inspect existing privileges for:

- `PUBLIC`
- `anon`
- `authenticated`

across the `public` schema.

This was diagnostic evidence only.

It did not change the approved Migration 37 scope.

### Static Verification

Migration 37 was statically checked for:

- Exact 40-table enumeration
- Required `REVOKE ALL PRIVILEGES`
- Exact target roles:
  - `PUBLIC`
  - `anon`
  - `authenticated`
- Explicit transaction boundary
- Absence of prohibited executable operations

Test 034 was statically checked for:

- Exactly 7 assertions
- No trailing whitespace
- No merge-conflict markers

### Static-Scanner False Failure

The first static verification implementation searched the complete migration
text, including SQL comments.

The migration documentation comments correctly stated that Migration 37 did not:

- Enable Row Level Security
- Disable Row Level Security

The scanner therefore falsely matched:

`DISABLE ROW LEVEL SECURITY`

inside a comment.

This was not executable SQL.

The static scanner was corrected to remove SQL line comments before testing for
prohibited executable SQL.

The Migration 37 SQL itself did not require correction.

### Local Database Reset

Command:
npx supabase db reset --local

## AUTH PACKAGE 1 — Registered-Customer Email Authentication Foundation

### Status

Completed, architecture-reviewed, verified, committed, pushed, and
synchronized.

### Completion Date

August 8, 2026

### Functional Module

Authentication

### Branch

`module-auth`

### Implementation Commit

- Commit:
  `ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4`
- Message:
  `feat(auth): add registered customer email authentication`

### Package Slices

AUTH PACKAGE 1 was implemented as three tightly related slices:

1. AUTH-1A — Supabase SSR and Session Foundation
2. AUTH-1B — Registered-Customer Email/Password Sign Up
3. AUTH-1C — Registered-Customer Email/Password Sign In

### Files Created
app/login/actions.ts
app/login/page.tsx
app/register/actions.ts
app/register/page.tsx
lib/supabase/client.ts
lib/supabase/config.ts
lib/supabase/proxy.ts
lib/supabase/server.ts
proxy.ts

### Files Modified
package.json
package-lock.json
supabase/config.toml

### Implementation Size
12 files changed
616 insertions
26 deletions

No migration or permanent pgTAP test was created or modified.

### Authentication Dependencies

AUTH PACKAGE 1 introduced the approved Supabase SSR dependency and established
the following verified package baseline:
Next.js                 16.2.10
React                   19.2.4
@supabase/ssr           0.12.4
@supabase/supabase-js   2.111.0


During dependency installation, npm established that
`@supabase/ssr@0.12.4` requires a compatible `@supabase/supabase-js`
version beginning with `2.111.0`.

The project therefore deliberately moved from the prior `2.110.7` declaration
to exact `2.111.0`.

The final dependency tree passed npm validation.

No `--force` or `--legacy-peer-deps` workaround was used.

### Next.js Verification

Installed Next.js `16.2.10` documentation under
`node_modules/next/dist/docs/` was reviewed before implementation.

The reviewed framework areas included:

- root `proxy.ts`
- Server Actions
- Client Components invoking Server Actions
- `useActionState`
- cookie handling
- authentication/session architecture

### Supabase SSR Foundation

The package implemented:
lib/supabase/config.ts
lib/supabase/client.ts
lib/supabase/server.ts
lib/supabase/proxy.ts
proxy.ts


The foundation provides:

- public Supabase configuration validation
- browser Supabase client creation
- cookie-aware server Supabase client creation
- browser/server session-cookie synchronization
- session-refresh support
- server-side identity verification through `auth.getClaims()`

The obsolete primitive:
lib/supabase.ts


was not recreated.

### Registered-Customer Email Verification Configuration

The local Supabase development configuration originally had:

toml
[auth.email]
enable_confirmations = false


AUTH PACKAGE 1 changed the local development setting to:

toml
[auth.email]
enable_confirmations = true


The local Supabase stack was restarted successfully and the setting was
reverified.

This configuration change applies to local development only.

No hosted Supabase Auth configuration was changed.

### Registered-Customer Sign Up

The route:
/register


was implemented.

Signup uses:
supabase.auth.signUp()


The application supplies only:
full_name
swiftpress_account_type = customer


The application does not directly insert into `public.profiles`.

The application does not assign:

- customer role
- branch
- activation state
- Branch Admin authority
- Super Admin authority

Migration 36 remains responsible for protected Registered-Customer profile
provisioning.

### Email Verification

Local Registered-Customer email verification was successfully exercised through
Supabase Mailpit.

The unverified account did not successfully complete the normal sign-in flow.

After the local verification link was used, the account was confirmed.

### Registered-Customer Sign In

The route:
/login


was implemented.

Sign-in uses:
supabase.auth.signInWithPassword()


After email verification, the Registered Customer successfully authenticated
and was redirected to `/`.

The `/` destination is temporary because branch selection and the authenticated
Registered-Customer workflow are not yet implemented.

### Customer Profile Verification

The completed local signup and verification flow produced one matching
application profile with:
email_confirmed = true
role            = customer
branch_id       = NULL
is_active       = true


The customer's submitted full name was preserved.

This verifies successful interaction between the application signup path and
Migration 36 without granting direct profile authority to the frontend.

### Security Verification

AUTH PACKAGE 1 introduced no:

- service-role browser usage
- frontend role assignment
- frontend branch assignment
- direct application `public.profiles` insert
- deprecated Supabase Auth Helpers dependency
- server authorization based on blindly trusted `getSession()`

The Proxy session foundation uses:
supabase.auth.getClaims()


Migration 37 remains intact.

Authentication does not grant unrestricted application-table access.

Row Level Security remains mandatory future work.

### Verification Results

TypeScript:
PASS


ESLint:
PASS


Production build:
PASS


Authentication routes:
/register -> HTTP 200
/login    -> HTTP 200


Registered-Customer functional verification:
Signup: PASS
Unverified sign-in rejection: PASS
Mailpit email verification: PASS
Verified sign-in: PASS
Post-sign-in redirect: PASS
Customer profile provisioning: PASS
Responsive usability: PASS


Immutable Test 033:
Files=1
Tests=37
PASS


Immutable Test 034:
Files=1
Tests=7
PASS


Complete permanent database suite:
Files=34
Tests=1881
PASS


### Git Verification

Implementation commit:
ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4


Implementation commit message:
feat(auth): add registered customer email authentication


Post-push implementation synchronization:
Local module-auth implementation HEAD:
ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4

Remote origin/module-auth implementation HEAD:
ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4

Ahead/behind:
0 0


### Database Baseline

AUTH PACKAGE 1 did not add database migrations or permanent pgTAP tests.

The database baseline therefore remains:
Application tables: 40 of 40
Migrations: 37
Permanent tests: 34
Passing assertions: 1,881


### Intentionally Deferred

AUTH PACKAGE 1 intentionally does not complete:

- Forgot Password
- Reset Password
- dedicated verification-completion UX where required
- Google OAuth
- OAuth callback
- sign-out
- role-aware routing
- protected-route enforcement
- Registered-Customer branch selection
- Registered-Customer authenticated order workflow
- Row Level Security
- RLS policies
- remote Supabase deployment

The next Authentication package requires a fresh architecture review.

## AUTH PACKAGE 2 — Registered-Customer Password Recovery

### Status

Completed, architecture-reviewed, verified, committed, pushed, and synchronized.

### Completion Date

August 8, 2026

### Functional Module

Authentication

### Delivery Slice

Slice A.2 — Authentication & Authorization Foundation

### Package

AUTH PACKAGE 2 — Registered-Customer Password Recovery

### Package Slice

AUTH-2A — Registered-Customer Forgot Password, Recovery Callback, and Password Reset

### Branch

`module-auth`

### Implementation Commit

- Commit:
  `0a7a7e472394c65e6d2f06891187286362b96315`
- Message:
  `feat(auth): add registered customer password recovery`

### Previous Authentication Checkpoint

AUTH PACKAGE 1 implementation:

`ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4`

AUTH PACKAGE 1 documentation:

`d034f3a784f8af639ffbaef976c80a21348474e2`

### Implementation Files

Created:

- `app/auth/recovery/route.ts`
- `app/forgot-password/actions.ts`
- `app/forgot-password/page.tsx`
- `app/reset-password/actions.ts`
- `app/reset-password/page.tsx`
- `app/reset-password/reset-password-form.tsx`

Modified:

- `app/login/page.tsx`
- `lib/supabase/config.ts`
- `supabase/config.toml`

Local-only configuration updated but not committed:

- `.env.local`
  - `NEXT_PUBLIC_SITE_URL=http://localhost:3000`

### Implementation Size

- Changed files:
  9
- Insertions:
  580
- Deletions:
  6

### Dependency Baseline

- Next.js:
  `16.2.10`
- React:
  `19.2.4`
- `@supabase/ssr`:
  `0.12.4`
- `@supabase/supabase-js`:
  `2.111.0`

No dependency package was added or upgraded by AUTH PACKAGE 2.

### Framework Review

The installed Next.js documentation under:

`node_modules/next/dist/docs`

was reviewed before implementation.

Relevant framework areas included:

- Route Handlers
- Server Actions / Server Functions
- `useActionState`
- expected error handling

### Password-Recovery Request

The `/forgot-password` route implements the Registered-Customer password-recovery
request interface.

The associated Server Action:

- validates the submitted email format
- normalizes the email
- uses Supabase Auth `resetPasswordForEmail()`
- supplies the fixed SwiftPress recovery callback
- returns the same generic response for syntactically valid known and unknown
  email addresses

This prevents the password-recovery form from acting as an account-enumeration
endpoint.

### Canonical Local Authentication Origin

The implementation standardized local SwiftPress Auth flows on:

`http://localhost:3000`

Local Supabase Auth configuration uses:

site_url = http://localhost:3000
additional recovery redirect = http://localhost:3000/auth/recovery


## DB SECURITY CORRECTION PACKAGE 1 — Authorization Helper JWT Request Context

### Status

Completed, architecture-reviewed, locally verified, committed, pushed, and
synchronized.

### Completion Date

August 8, 2026

### Delivery Slice

Slice A.2 — Authentication & Authorization Foundation

### Package Slice

DBSEC-C1A — Correct PostgREST JWT Subject Resolution for Authorization Helpers

### Branch

`module-auth`

### Implementation Files

Created:

- `supabase/migrations/20260808074832_correct_authorization_helper_jwt_claims_context.sql`
- `supabase/tests/database/035_authorization_helper_jwt_claims_context.test.sql`

No earlier committed migration was modified.

No earlier committed permanent test was modified.

### Implementation Commit

- Commit:
  `1ada177663f0defd29844ab82095e82b5e73dd0d`
- Message:
  `fix(db): correct authorization helper JWT context`

### Correction Reason

AUTH PACKAGE 3 runtime verification established that Google OAuth could create a
valid Supabase Auth session while:

`public.current_user_role()`

still failed closed.

The cause was the Migration 31 request-subject implementation.

Migration 31 used:

`request.jwt.claim.sub`

while current PostgREST request context supplies JWT claims primarily through:

`request.jwt.claims`

as JSON.

### Corrected Functions

Migration 38 replaces only:

- `public.current_profile_id()`
- `public.current_user_role()`
- `public.current_branch_id()`

The existing boolean helpers remain unchanged:

- `public.is_super_admin()`
- `public.is_branch_admin_for(uuid)`
- `public.can_access_branch(uuid)`

### Effective Request-Subject Contract

The corrected readers inspect:

- `request.jwt.claims`
- legacy `request.jwt.claim.sub`

The precedence contract is:

1. nonempty `request.jwt.claims` is authoritative
2. its JSON `sub` is used as the current request subject
3. existing JSON claims without a usable `sub` fail closed
4. stale legacy `request.jwt.claim.sub` cannot override existing JSON claims
5. legacy fallback is allowed only when JSON claims are absent or empty
6. absence of both usable sources fails closed

### Preserved Security Contract

The three corrected readers remain:

- `LANGUAGE sql`
- `STABLE`
- `SECURITY DEFINER`
- owned by `swiftpress_function_owner`
- configured with `search_path=pg_catalog`

The correction preserves:

- existing function identities
- existing return types
- authenticated helper execution
- active-profile enforcement
- least-privilege profile reads

The correction does not use:

`auth.uid()`

### Verification

Local Supabase reset:

PASS
38 migrations applied

## DB SECURITY PACKAGE 2 — Public Active Branch Read Surface

### Status

Completed, architecture-reviewed, locally verified, committed, pushed, and
synchronized.

### Completion Date

August 8, 2026

### Delivery Slice

Slice A.2 — Authentication & Authorization Foundation

### Package Slice

DBSEC-2A — `public.public_active_branches` Public-Safe Read View

### Branch

`module-auth`

### Implementation Files

Created:

- `supabase/migrations/20260808151202_create_public_active_branches_view.sql`
- `supabase/tests/database/036_public_active_branches_view.test.sql`

No previously committed migration was modified.

No previously committed permanent database test was modified.

### Implementation Commit

Commit:

`ec9cf220f08a9cfaa526a161e54db09e7b54f03a`

Message:

`feat(db): add public active branches view`

### Package Purpose

The package creates the approved public-safe database read surface required for
future branch discovery and Registered-Customer branch selection.

Browser-facing application roles must not receive unrestricted direct access
to:

`public.branches`

The package therefore exposes a restricted projection through:

`public.public_active_branches`

### View Contract

Created view:

`public.public_active_branches`

Source:

`public.branches`

Exposed columns:
id       uuid
name     text
address  text


Database filter:

`is_active = true`

The database therefore excludes inactive branches from the public-safe result.

### Column-Minimization Boundary

The view intentionally does not expose additional branch state or operational
fields.

Browser clients receive only:

- branch identifier
- branch name
- branch address

The application does not require direct access to the complete `branches`
record in order to display branch-selection choices.

### View Privileges

`PUBLIC`:
No privilege


`anon`:
SELECT only
non-grantable


`authenticated`:
SELECT only
non-grantable


Neither browser-facing role receives:

- `INSERT`
- `UPDATE`
- `DELETE`
- `TRUNCATE`
- `REFERENCES`
- `TRIGGER`

on the view.

### Migration 37 Lockdown Preservation

Migration 39 does not restore direct access to:

`public.branches`

Verified direct table privileges remain absent for:

- `anon`
- `authenticated`

Verified direct column-level `SELECT` privileges also remain absent.

The approved browser branch-read path is:
Browser
  ↓
public.public_active_branches
  ↓
id
name
address
active rows only


The prohibited path remains:
Browser
  X
public.branches


### RLS Boundary

DBSEC-2A does not:

- enable Row Level Security
- disable Row Level Security
- create an RLS policy
- alter an RLS policy
- drop an RLS policy

Verified RLS-enabled application-table count:
0


Row Level Security remains mandatory future security work.

### Permanent Test 036

Permanent Test:

`036_public_active_branches_view.test.sql`

Assertion count:
15


It verifies:

1. `public.public_active_branches` exists exactly once as a normal view
2. exact columns are `id`, `name`, and `address`
3. exact PostgreSQL types are `uuid`, `text`, and `text`
4. `PUBLIC` has no privilege
5. `anon` has `SELECT`
6. `authenticated` has `SELECT`
7. `anon` has no mutation or administrative view privileges
8. `authenticated` has no mutation or administrative view privileges
9. both `SELECT` grants are non-grantable
10. direct `public.branches` privileges remain denied
11. direct branch-column `SELECT` remains denied
12. required schema usage remains available
13. the package does not enable RLS on `public.branches`
14. an active branch appears with exactly the approved values
15. an inactive branch is excluded

### Static Verification

Final static verification established:
Migrations: 39
Permanent tests: 36
Exact two-file boundary: PASS
Migration static security review: PASS
Permanent Test 036 static review: PASS
Whitespace review: PASS
No staged files before architecture approval: PASS


### Runtime Verification

Local Supabase reset:
PASS
39 migrations applied


Database lint:
PASS
No schema errors found


Permanent Test 036:
Files=1
Tests=15
Result: PASS


Foundational Test 001:
Files=1
Tests=55
Result: PASS


Migration 37 lockdown regression Test 034:
Files=1
Tests=7
Result: PASS


Migration 38 authorization-context regression Test 035:
Files=1
Tests=25
Result: PASS


Complete permanent database suite:
Files=36
Tests=1921
Result: PASS


### Final Architecture Review

Post-implementation architecture review:
APPROVED


The reviewed Migration 39 matched the approved public-safe view contract.

The reviewed Permanent Test 036 matched the approved security and behavior
contract.

No source correction was required before staging.

### Git Verification

Implementation commit:
ec9cf220f08a9cfaa526a161e54db09e7b54f03a


Implementation message:
feat(db): add public active branches view


Committed files:
supabase/migrations/20260808151202_create_public_active_branches_view.sql
supabase/tests/database/036_public_active_branches_view.test.sql


Post-push synchronization:
Local:
ec9cf220f08a9cfaa526a161e54db09e7b54f03a

Remote:
ec9cf220f08a9cfaa526a161e54db09e7b54f03a

Ahead/behind:
0 0

Working tree:
clean


### Database Baseline After DBSEC-2A
Application tables: 40 of 40
Migrations: 39
Permanent tests: 36
Passing assertions: 1,921
RLS-enabled application tables: 0


### Security Boundary

DBSEC-2A introduces no:

- direct browser access to `public.branches`
- browser mutation authority
- service-role browser usage
- new table
- new column
- new enum
- trigger
- function
- RLS enablement
- RLS policy
- Storage policy
- branch-selection application state
- profile branch assignment
- order creation
- remote Supabase deployment

### Registered-Customer Dependency

DBSEC-2A provides the database prerequisite for future Registered-Customer
active-branch selection.

The future application workflow must consume:

`public.public_active_branches`

rather than:

`public.branches`

Registered-Customer branch selection must not permanently assign the customer
through:

`public.profiles.branch_id`

The actual branch-selection state and its interaction with order submission
remain separate implementation work.

### Immutability

Migration 39 and Permanent Test 036 are committed and immutable.

Any correction or extension requires a new architecture-reviewed package and,
when database behavior changes, a new timestamped migration with permanent
test coverage.

### Completion Decision

DB SECURITY PACKAGE 2 — Public Active Branch Read Surface is complete.

DBSEC-2A is:

- architecture-reviewed
- locally verified
- security-reviewed
- committed
- pushed
- synchronized

Authentication and authorization as a complete functional module remain in
progress.

The next implementation package requires a fresh independent architecture
review.

## AUTH SECURITY CORRECTION 1 — Password-Recovery Marker Route Scope

### Status

Completed, architecture-reviewed, runtime-verified, committed, pushed, and
synchronized.

### Completion Date

August 9, 2026

### Branch

`module-auth`

### Corrected File

`app/auth/recovery/route.ts`

### Commit

`1ee32f376f8d1d55f3dd90e277c2b999caa42fa3`

### Commit Message

`fix(auth): scope recovery marker across app routes`

### Correction

The password-recovery authorization marker path changed from:
/reset-password


to:
/


All other recovery-marker controls remain unchanged:
HttpOnly: true
SameSite: Lax
Secure: production only
Max-Age: 600 seconds


### Reason

The previous `/reset-password`-only cookie path prevented protected application
routes from identifying a Supabase Auth session that had been created
specifically for password recovery.

This allowed an active recovery session with a valid customer role to enter
`/branch-selection`.

The broader root path allows server-side protected routes to detect the marker
and keep recovery-only sessions isolated.

### Runtime Verification

Before correction:
Recovery session
→ /branch-selection
→ HTTP 200
FAIL


After correction:
Recovery session
→ /branch-selection
→ HTTP 307
→ /reset-password
PASS


After normal recovery completion:
Recovery marker removed
Local recovery session signed out
Normal /login succeeds
/branch-selection reached
PASS


### Security Result

The correction preserves:

- HTTP-only recovery authorization state
- short-lived recovery authorization
- server-controlled recovery state
- explicit recovery completion
- local recovery-session sign-out

It introduces no database or authorization-grant change.

## AUTH PACKAGE 4 — Registered-Customer Protected Branch Selection

### Status

Completed, architecture-reviewed, locally verified, committed, pushed, and
synchronized.

### Completion Date

August 9, 2026

### Functional Module

Authentication

### Delivery Slice

Slice A.2 — Authentication & Authorization Foundation

### Package Slices

- AUTH-4A — Customer-Only Post-Authentication Entry
- AUTH-4B — Server-Validated Active Branch Session Selection

### Branch

`module-auth`

### Implementation Commit

`affc0d76196d29dc15e05462c42fc622a4186b60`

### Commit Message

`feat(auth): add registered customer branch selection`

### Created Files

- `app/branch-selection/actions.ts`
- `app/branch-selection/branch-selection-form.tsx`
- `app/branch-selection/page.tsx`
- `lib/auth/registered-customer.ts`
- `lib/auth/selected-branch.ts`

### Modified Files

- `app/auth/callback/route.ts`
- `app/login/actions.ts`

### AUTH-4A — Customer-Only Post-Authentication Entry

Email/password authentication now performs application-role admission after
successful Supabase authentication.

The required role is exactly:

`customer`

A role lookup failure or non-customer role causes the local authenticated
session to be rejected.

Successful email/password admission redirects to:

`/branch-selection`

Successful Google OAuth admission also redirects to:

`/branch-selection`

The Google callback continues to preserve its established PKCE, claims,
identity, user, confirmed-email, and customer-role validation.

### Registered-Customer Guard

The reusable server guard:

`requireRegisteredCustomer()`

verifies:

- authenticated claims
- usable Auth subject
- absence of an active recovery marker
- exact `customer` application role

Failure behavior:
No valid authentication
→ /login

Active password recovery
→ /reset-password

Invalid/non-customer application role
→ /auth/error


### AUTH-4B — Server-Validated Active Branch Session Selection

Route:

`/branch-selection`

Branch data is loaded only from:

`public.public_active_branches`

Selected fields:
id
name
address


No direct `public.branches` query was introduced.

### Branch Selection Action

The Server Action:

1. validates branch UUID format
2. re-verifies the Registered Customer
3. queries `public.public_active_branches`
4. requires a matching active branch
5. stores the validated UUID in temporary session state
6. redirects to `/branch-selection`

### Selected Branch Cookie

Cookie:

`swiftpress_selected_branch`

Verified properties:
HttpOnly: true
SameSite: Lax
Path: /
Expires: Session
Secure: false locally / true in production


The cookie is not authoritative business state.

### Registered-Customer Profile Boundary

AUTH PACKAGE 4 does not modify:

`public.profiles.branch_id`

Registered Customers remain permanently unassigned to a branch in their
profile.

The selected branch is temporary ordering-session state.

### Branch Change

The customer can change the current branch before the first file upload.

AUTH PACKAGE 4 does not yet implement the first-file-upload lock.

That future workflow must persist and enforce the authoritative submission
branch separately.

### Verification

Static/security gate:
Exact 7-file boundary: PASS
No staged files before architecture review: PASS
Customer-role checks: PASS
Safe branch-view usage: PASS
Forbidden direct-table patterns: PASS
Cookie contract: PASS
git diff --check: PASS


Application build gate:
TypeScript: PASS
ESLint: PASS
Production build: PASS


Database dependencies:
Migrations: 39
Permanent tests: 36

Test 035:
25 assertions
PASS

Test 036:
15 assertions
PASS

Full suite:
36 files
1,921 assertions
PASS


Runtime:
A — unauthenticated route protection: PASS
B — Google Registered Customer: PASS
C — first branch selection: PASS
D — branch change before upload: PASS
E — selected-branch cookie: PASS
F — invalid OAuth callback regression: PASS
G — password-recovery isolation: PASS
H — normal email/password admission: PASS
I — responsive and keyboard usability: PASS


### Git Verification

Implementation commit:
affc0d76196d29dc15e05462c42fc622a4186b60


Committed files:
M app/auth/callback/route.ts
A app/branch-selection/actions.ts
A app/branch-selection/branch-selection-form.tsx
A app/branch-selection/page.tsx
M app/login/actions.ts
A lib/auth/registered-customer.ts
A lib/auth/selected-branch.ts

Post-push synchronization:
Local: affc0d76196d29dc15e05462c42fc622a4186b60
Remote: affc0d76196d29dc15e05462c42fc622a4186b60
Ahead/behind: 0 0
Working tree: clean

### Database Baseline After AUTH PACKAGE 4

AUTH PACKAGE 4 introduces no migration or permanent database test.

The database baseline remains:
Application tables: 40 of 40
Migrations: 39
Permanent tests: 36
Passing assertions: 1,921
RLS-enabled application tables: 0

### Intentionally Deferred

AUTH PACKAGE 4 does not implement:

- general application sign-out/navigation
- general role-aware routing
- Registered-Customer dashboard
- service selection
- order-submission creation
- file upload
- first-file-upload branch locking
- order creation
- customer ownership RLS
- staff authorization
- Storage policies
- production deployment

### Completion Decision

AUTH PACKAGE 4 — Registered-Customer Protected Branch Selection is complete.

Authentication as a complete functional module remains in progress.

The next implementation package requires a fresh independent architecture
review.

## DB SECURITY PACKAGE 3 — Public Service Catalog Read Surface

### Status

Completed, architecture-reviewed, locally verified, committed, pushed, and
synchronized.

### Completion Date

August 9, 2026

### Delivery Track

Vertical Slice A — Shared Application and Authorization Foundation

### Related Functional Module

Authentication

DB SECURITY PACKAGE 3 is a database-security prerequisite used by the
Registered-Customer application flow. It is not an additional Authentication
package.

### Package

DB SECURITY PACKAGE 3 — Public Service Catalog Read Surface

### Package Slice

DBSEC-3A — `public.public_service_catalog` Public-Safe Active Service Catalog
View

### Branch

`module-auth`

### Implementation Commit

- Commit:
  `c32766174a7e019b8730ba1f942b197893b709a9`
- Message:
  `feat(db): add public service catalog view`

### Physical-Schema Correction Prerequisite

Before DBSEC-3A implementation, architecture preflight detected that the
canonical Version 3.2 physical-schema Markdown was missing part of the required
public-safe-view definitions at a source page boundary.

The canonical Markdown was corrected before Migration 40 was implemented.

Correction commit:

`e1d2fedab1528f3b57b68f33ac2cb1c56c138fd2`

Correction message:

`docs(architecture): restore public safe view definitions`

The correction restored the approved public-safe-view definitions and did not
redesign the physical database schema.

### Implementation Files

Created:

- `supabase/migrations/20260808202747_create_public_service_catalog_view.sql`
- `supabase/tests/database/037_public_service_catalog_view.test.sql`

No application source file was created or modified by DBSEC-3A.

No earlier migration or permanent database test was modified.

### Implemented Database Surface

Migration 40 created:

`public.public_service_catalog`

The object is a normal PostgreSQL view over:

`public.services`

The view exposes exactly nine approved public-safe fields:

1. `code`
2. `display_name`
3. `allows_registered_orders`
4. `allows_walk_in_orders`
5. `maximum_files`
6. `maximum_file_size_bytes`
7. `allowed_extensions`
8. `allowed_mime_types`
9. `sort_order`

The view exposes only active service rows through:

`is_active = true`

The implementation intentionally contains no `ORDER BY`.

Application code remains responsible for presentation ordering using the
exposed `sort_order` field where required.

### Public-Safe Data Boundary

The view does not expose internal service configuration fields including:

- `requires_afa`
- `queue_lane`
- `estimate_mode`
- `is_provisional`
- `provisional_note`
- `created_at`
- `updated_at`

The underlying `public.services` table remains protected from direct
browser-facing access.

### Privilege Contract

`PUBLIC` receives no privilege on:

`public.public_service_catalog`

`anon` receives:

`SELECT`

on the public-safe view.

`authenticated` receives:

`SELECT`

on the public-safe view.

The browser-facing `SELECT` grants are non-grantable.

Neither `anon` nor `authenticated` receives direct `SELECT` on:

`public.services`

Neither browser-facing role receives mutation or administrative privilege on
the public-safe view.

DBSEC-3A does not change trusted backend-role privileges.

Migration 37's application-base-table lockdown remains intact.

### Service Availability Contract

`public.public_service_catalog` exposes only active services.

The safe surface provides the service eligibility metadata required by later
application service discovery:

- Registered-Customer ordering eligibility
- walk-in ordering eligibility
- maximum file count
- maximum file size
- approved file extensions
- approved MIME types
- presentation sort order

The existing five-service SwiftPress contract remains unchanged.

Tarpaulin Printing remains Registered-Customer-only through the established
service configuration.

Photo Studio remains display-only and is not introduced as an orderable
service.

Scanned Document remains excluded.

### Security Boundary

DBSEC-3A introduces no:

- direct browser access to `public.services`
- application-table mutation grant
- Row Level Security enablement
- Row Level Security disablement
- RLS policy
- table
- protected function
- trigger
- service configuration seed
- service configuration mutation
- frontend service-selection implementation
- order-submission implementation
- pricing implementation
- remote Supabase deployment

The frontend therefore still does not receive authoritative control over
service activation or protected order workflow state.

### Row Level Security State
DBSEC-3A does not enable RLS.
Verified application-table RLS count remains: 0

## AUTH PACKAGE 5 — Registered-Customer Protected Application Entry and Session Exit

### Status

Completed, architecture-reviewed, verified, committed, pushed, and
synchronized.

### Completion Date

August 9, 2026

### Functional Module

Authentication

### Delivery Slice

Slice A.2 — Authentication & Authorization Foundation

### Package

AUTH PACKAGE 5 — Registered-Customer Protected Application Entry and Session
Exit

### Package Slice

AUTH-5A — Customer Dashboard, Active-Branch Revalidation, and Sign-Out Hygiene

### Branch

`module-auth`

### Implementation Commit

- Commit:
  `9e7b9cd5941add20a74445d5258f64479099426a`
- Message:
  `feat(auth): add protected customer application entry`

### Implementation Size
9 files changed
362 insertions
101 deletions

### Implementation Files

Modified:

- `app/auth/callback/route.ts`
- `app/branch-selection/actions.ts`
- `app/branch-selection/page.tsx`
- `app/login/actions.ts`

Created:

- `app/dashboard/page.tsx`
- `components/layout/customer-header.tsx`
- `lib/auth/customer-session-state.ts`
- `lib/auth/customer-sign-out.ts`
- `lib/auth/registered-customer-branch.ts`

### Functional Contract

AUTH PACKAGE 5 completes the approved Registered-Customer Authentication
application-entry and session-exit sequence.

Normal email/password and successful Google OAuth session establishment clear
stale selected-branch and password-recovery transient state before the new
normal customer application session continues.

Protected Dashboard access requires:

1. a verified authenticated Registered Customer
2. no active password-recovery session
3. exact application role `customer`
4. a selected branch UUID
5. successful live revalidation of that branch through
   `public.public_active_branches`

A missing selected branch or a branch that is no longer active redirects to:

`/branch-selection`

A database/query failure during branch revalidation fails closed rather than
being treated as an ordinary inactive-branch condition.

Successful branch selection redirects to:

`/dashboard`

The authenticated customer header provides:

- Change Branch
- Sign Out

Sign-out removes transient customer session state before performing local
Supabase sign-out and redirecting to:

`/login`

### Security and Data-Integrity Boundary

AUTH PACKAGE 5 does not:

- grant direct application-table access
- expose the service-role key
- use the selected-branch cookie as an authorization credential
- permanently assign the customer through `public.profiles.branch_id`
- implement Service Selection
- query `public.public_service_catalog` from the Dashboard
- create an order or order submission
- lock a branch on first file upload
- implement file upload
- implement Row Level Security
- create RLS policies
- perform a remote Supabase database deployment

Selected branch state remains non-authoritative until a later approved order
workflow revalidates and persists the branch according to the system contract.

### AUTH PACKAGE 5 Verification

Application verification:

- static Authentication/security gate — PASS
- exact nine-file implementation boundary — PASS
- TypeScript — PASS
- ESLint — PASS
- Next.js production build — PASS
- architecture post-implementation review — APPROVED

Database verification:

- local Supabase reset — PASS
- migrations — 40
- database lint — PASS
- Permanent Test 033 — 37 assertions, PASS
- Permanent Test 034 — 7 assertions, PASS
- Permanent Test 035 — 25 assertions, PASS
- Permanent Test 036 — 15 assertions, PASS
- Permanent Test 037 — 17 assertions, PASS
- complete permanent suite — 37 files / 1,938 assertions, PASS
- RLS-enabled application tables — 0

Runtime verification:

- scenarios A through W — 23 of 23 PASS
- mobile — PASS
- tablet — PASS
- desktop — PASS
- keyboard navigation — PASS
- visible focus states — PASS

No remote Supabase database deployment was performed.

### AUTH PACKAGE 5 Completion Decision

AUTH PACKAGE 5 — Registered-Customer Protected Application Entry and Session
Exit is complete.

Its implementation is architecture-reviewed, security-reviewed, verified,
committed, pushed, and synchronized.

The Authentication functional module completion review was then performed
against the complete AUTH PACKAGE 1 through AUTH PACKAGE 5 history and its
required database/security prerequisites.

## Authentication Module Completion and Integration Closure — August 9, 2026

### Status

The Registered-Customer Authentication functional module is complete,
architecture-reviewed, integrated, and post-integration verified.

### Completed Package Sequence

1. AUTH PACKAGE 1 — Registered-Customer Email Authentication Foundation
2. AUTH PACKAGE 2 — Registered-Customer Password Recovery
3. AUTH PACKAGE 3 — Registered-Customer Google OAuth Admission
4. AUTH PACKAGE 4 — Registered-Customer Protected Branch Selection
5. AUTH PACKAGE 5 — Registered-Customer Protected Application Entry and Session Exit

Supporting Authentication/security prerequisites completed during the module
include:

- browser-facing application base-table access lockdown
- authorization-helper JWT request-context correction
- public-safe active-branch read surface
- password-recovery marker route-scope correction
- public-safe active-service catalog read surface

### Final Authentication Implementation

AUTH PACKAGE 5 implementation commit:

`9e7b9cd5941add20a74445d5258f64479099426a`

Implementation message:

`feat(auth): add protected customer application entry`

Implementation size:

- 9 files changed
- 362 insertions
- 101 deletions

### Authentication Module Completion Review

The completed Authentication history and its required database/security
prerequisites passed the final module completion and integration review.

The reviewed source branch was:

`module-auth`

Reviewed source checkpoint:

`fb7b377ffd94c7ab5cd4b06209775bd6f023c913`

The pre-integration lineage review confirmed that the existing
`database-architecture` history was an ancestor of the reviewed
`module-auth` history.

The integration was therefore eligible for fast-forward integration.

### Integration Result

Integration target:

`database-architecture`

Integration method:

`fast-forward only`

No merge commit was introduced.

No squash was performed.

No rebase was performed.

No Git history rewrite was performed.

Reviewed integration checkpoint:

`fb7b377ffd94c7ab5cd4b06209775bd6f023c913`

At that reviewed checkpoint:

- local `database-architecture` matched the reviewed Authentication source
- `origin/database-architecture` matched the reviewed Authentication source
- `origin/module-auth` remained at the same reviewed checkpoint
- ahead/behind was `0 0`
- the working tree was clean

### Post-Integration Application Verification

The integrated `database-architecture` branch passed:

- TypeScript — PASS
- ESLint — PASS
- Next.js production build — PASS

### Post-Integration Database Verification

The integrated branch passed:

- local Supabase reset — PASS
- migrations applied — 40
- database lint — PASS
- schema errors — 0
- permanent database test files — 37
- passing assertions — 1,938

No remote Supabase database deployment was performed.

### Final Authentication Decision

The Registered-Customer Authentication functional module is:

- FUNCTIONALLY COMPLETE
- ARCHITECTURE-REVIEWED
- SECURITY-REVIEWED
- INTEGRATED INTO `database-architecture`
- POST-INTEGRATION VERIFIED

Authentication completion covers the approved Registered-Customer identity,
session, recovery, Google OAuth, customer-only admission, branch-selection,
protected Dashboard-entry, branch-revalidation, navigation, transient-state
cleanup, and local sign-out scope.

It does not declare the entire SwiftPress authorization/security architecture
complete.

### Remaining Mandatory Work

Separate future architecture-reviewed work still includes:

- Row Level Security on the required application tables
- RLS policies
- customer ownership enforcement
- Guest authorization
- Branch Admin authorization
- Super Admin authorization
- required Storage policies
- Service Selection
- submission creation
- file upload
- first-file-upload branch locking
- configuration and pricing workflow
- payment and final order creation
- tracking and notifications
- claiming and release workflows
- protected workflow functions still required by later slices
- hosted Supabase Authentication configuration
- production application configuration
- application deployment
- final UI/Design Fidelity Pass

### Next Development Boundary

No next functional module or implementation package is declared by this
documentation update.

The next dependency-safe candidate must be selected through a fresh repository
and architecture review.

`database-architecture` has not yet been integrated into `dev`.

That integration remains a separate reviewed step and must not occur solely because the Authentication module is complete.

## RC-FILE-AUTHZ-1 — Private Registered-Customer Storage Staging Admission Foundation

### Status

Completed, architecture-reviewed, locally verified, committed, pushed, and
synchronized.

### Completion Date

August 11, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Package Type

High-risk Storage/database authorization package.

The package was intentionally implemented as one security slice rather than
bundled with application Upload UI, active `order_files` registration, or the
first-active-file branch-lock transaction.

### Implementation Commit

Commit:

`61cafa1aee405d5f0ca155227d28abfff38a5e33`

Commit message:

`feat(storage): protect registered customer file staging`

Post-push synchronization:

- local HEAD: `61cafa1aee405d5f0ca155227d28abfff38a5e33`
- remote HEAD: `61cafa1aee405d5f0ca155227d28abfff38a5e33`
- ahead: `0`
- behind: `0`
- working tree: clean

### Implementation Files

Modified:

- `supabase/config.toml`

Created:

- `supabase/migrations/20260811130000_create_registered_customer_storage_staging_admission.sql`
- `supabase/tests/database/040_registered_customer_storage_staging_admission.test.sql`

No existing migration or permanent database test was modified.

### Migration Ordering Correction

The initial mandatory Supabase CLI command generated:

`20260811075146_create_registered_customer_storage_staging_admission.sql`

That timestamp sorted before existing Migration 42:

`20260811120000_create_registered_customer_pre_upload_branch_reassignment.sql`

Because RC-FILE-AUTHZ-1 depends on the Migration 42 ownership/RLS foundation,
Architecture explicitly approved renaming the new empty, untracked migration
before implementation to:

`20260811130000_create_registered_customer_storage_staging_admission.sql`

No committed or previously applied migration was renamed or modified.

### Storage Configuration

Local Storage now uses:

- global file-size limit: `100MiB`
- private bucket: `order-files`
- bucket file-size limit: `100MiB`

Bucket MIME allowlist:

- `application/pdf`
- `application/vnd.openxmlformats-officedocument.wordprocessingml.document`
- `image/jpeg`
- `image/png`

This resolves the previously identified local `50MiB` Storage configuration
mismatch against the SwiftPress 100 MiB / `104857600` byte file-size baseline.

### Migration 43

Migration 43 creates:

`public.can_stage_registered_customer_storage_object(text)`

The function:

- is `STABLE`
- is `SECURITY DEFINER`
- is owned by `swiftpress_function_owner`
- uses `search_path=pg_catalog`
- is executable by `authenticated`
- is not executable by `PUBLIC`, `anon`, or `service_role`

It authorizes only canonical Registered-Customer Storage paths:

`registered/<customer-uuid>/<submission-uuid>/<positive-sequence>`

Admission requires:

- exact active customer identity
- the customer's own Registered submission
- draft submission status
- unlocked configuration
- active persisted branch
- active Registered-eligible service
- canonical positive sequence
- sequence not exceeding the service `maximum_files`

A branch-locked but otherwise mutable multi-file submission remains eligible for
later file slots.

Migration 43 grants the protected function owner only:

- `SELECT(service_code)` on `public.order_submissions`
- `SELECT(maximum_files)` on `public.public_service_catalog`

### Storage Policy

Migration 43 creates:

`storage_objects_registered_customer_stage_order_file`

on:

`storage.objects`

The policy grants authenticated users only controlled `INSERT` admission into:

`order-files`

through the protected staging helper.

RC-FILE-AUTHZ-1 does not introduce authenticated customer Storage:

- `SELECT`
- `UPDATE`
- `DELETE`
- overwrite/upsert authority

### Staged-Object Semantics

A successful RC-FILE-AUTHZ-1 Storage operation creates only a private staged
object.

It does not:

- create an `order_files` row
- establish successful file validation
- lock the submission branch
- start AFA
- generate a preview
- lock configuration
- calculate authoritative cost
- establish payment
- create a finalized Registered order

Local runtime verification confirmed that staging created zero `order_files`
rows and did not mutate `branch_locked_at`.

### Permanent Test 040

Permanent Test:

`040_registered_customer_storage_staging_admission.test.sql`

Assertions:

`36`

Result:

`PASS`

Coverage includes:

- helper existence and signature
- owner
- `SECURITY DEFINER`
- `STABLE`
- `search_path`
- function ACL
- Storage policy
- Storage RLS preservation
- protected-owner least privilege
- owner role restrictions
- canonical path behavior
- customer ownership
- file-sequence bounds
- active branch
- active service
- Registered-service eligibility
- configuration lock
- later-file admission after branch lock
- Migration 37 browser application-table lockdown

### Verification

Local Supabase restart:

`PASS`

Database reset through Migration 43:

`PASS`

Private bucket synchronization:

`PASS`

Database lint:

`PASS — no schema errors`

Permanent Test 040:

`1 file / 36 assertions / PASS`

Required immutable security regressions:

`7 files / 229 assertions / PASS`

Complete permanent database suite:

`40 files / 2,070 assertions / 0 failures`

Local Storage behavioral QA:

- own eligible submission / slot 1 — PASS
- anonymous upload — DENIED
- another customer's path — DENIED
- another customer's submission — DENIED
- slot above `maximum_files` — DENIED
- inactive branch — DENIED
- configuration-locked submission — DENIED
- inactive service — DENIED
- Registered-ineligible service — DENIED
- `text/plain` — DENIED
- branch-locked mutable submission / later slot — PASS
- authenticated list/read/update/delete — DENIED

Temporary QA users, profiles, branches, submissions, and Storage objects were
removed after verification.

### Database Baseline After RC-FILE-AUTHZ-1

Application tables:

`40 of 40`

Migrations:

`43`

Permanent database tests:

`40`

Passing assertions:

`2,070`

RLS-enabled SwiftPress application tables:

`1`

### Security Boundary

RC-FILE-AUTHZ-1 does not implement:

- customer Upload UI
- application upload code
- `order_files` active-row registration
- `order_files` RLS
- first-active-file branch locking
- file readability validation
- corruption validation
- password-protection validation
- preview generation
- DOCX conversion
- Automated File Analysis
- configuration
- authoritative pricing
- payment
- signed-file retrieval
- Guest Storage authorization
- Branch Admin Storage authorization
- Super Admin Storage authorization
- remote Supabase deployment

### Hosted Staging State

RC-FILE-AUTHZ-1 was not deployed to hosted Supabase.

Hosted staging remains at the previously deployed Migration 40 database
baseline.

Repository Migrations 41, 42, and 43 remain undeployed to hosted staging.

A Git push is not a Supabase database deployment.

### Completion Decision

RC-FILE-AUTHZ-1 is complete.

SwiftPress now has the private Registered-Customer Storage staging-admission
foundation required before accepted file registration.

The next dependency-safe package requires a fresh independent architecture
review.

Expected next high-risk security/database package:

`RC-FILE-AUTHZ-2 — Protected Active File Registration and Atomic First-File Branch Lock`

Customer-facing Upload UI remains deferred until the required file-registration
and first-active-file branch-lock security boundary is implemented and
approved.

## RC-FILE-AUTHZ-2 — Protected Registered-Customer Active File Registration

### Status

Completed, architecture-reviewed, locally verified, committed, pushed, and
synchronized.

### Completion Date

August 11, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Package Classification

High-risk database / Storage authorization package.

The package was intentionally isolated from customer-facing Upload UI and from
future trusted file-validation/AFA work.

### Implementation Commit

Commit:

`38bbc6eedb77495fdef5dc24a7c1b4401811a7fd`

Commit message:

`feat(db): protect registered customer active file registration`

Post-push state:

- local HEAD: `38bbc6eedb77495fdef5dc24a7c1b4401811a7fd`
- remote HEAD: `38bbc6eedb77495fdef5dc24a7c1b4401811a7fd`
- ahead: `0`
- behind: `0`
- working tree: clean

### Implementation Files

Created:

- `supabase/migrations/20260811140000_create_registered_customer_active_file_registration.sql`
- `supabase/tests/database/041_registered_customer_active_file_registration.test.sql`

No existing committed migration or permanent test was modified.

### Migration 44

Migration 44 implements protected promotion of a caller-owned private staged
Storage object into a pending SwiftPress `order_files` record.

It creates:

- `public.register_registered_customer_staged_file(text, text)`
- `public.validate_service_file_limit()`
- `public.lock_branch_on_first_file()`

It creates the required `order_files` triggers:

- `validate_service_file_limit`
- `lock_submission_branch_after_first_file`

Both triggers are enabled:

`AFTER INSERT FOR EACH ROW`

Migration 44 also enables RLS on:

`public.order_files`

### Protected Registration Boundary

`public.register_registered_customer_staged_file(text, text)`:

- returns `uuid`
- is `VOLATILE`
- is `SECURITY DEFINER`
- is owned by `swiftpress_function_owner`
- uses `search_path=pg_catalog`
- is executable by `authenticated`
- is unavailable for direct execution by `PUBLIC`, `anon`, and `service_role`

The function revalidates:

- current Registered Customer identity
- submission ownership
- mutable draft lifecycle
- active branch
- current Registered-eligible service
- file slot
- extension
- Storage MIME metadata
- Storage size metadata
- service-specific file-size limit
- Storage object ownership

Successful registration creates:

`validation_status = pending`

It does not represent successful trusted file validation.

### Storage Authorization

Migration 44 creates:

`storage_objects_protected_owner_select_staged_order_file`

The protected owner can read only the required Storage metadata columns:

- `bucket_id`
- `name`
- `owner_id`
- `metadata`

RC-FILE-AUTHZ-2 does not grant SQL mutation authority over
`storage.objects`.

The originally proposed over-length Storage policy identifier was corrected
during implementation to remain within PostgreSQL's identifier-length limit.

### Service-Limit Enforcement

`public.validate_service_file_limit()` enforces:

- `file_sequence <= maximum_files`
- `size_bytes <= maximum_file_size_bytes`

The function reads service limits through:

`public.public_service_catalog`

It does not broaden direct protected-owner `public.services` service-limit
privileges.

The protected owner's direct `public.services` SELECT columns remain exactly:

- `code`
- `is_active`

This preserved immutable Test 038.

### First-File Branch Lock

`public.lock_branch_on_first_file()` establishes:

`order_submissions.branch_locked_at`

when the first active `order_files` row is successfully inserted.

Later active files preserve the original branch-lock timestamp.

The existing pre-upload branch reassignment boundary remains unchanged.

After the first active file, branch reassignment is rejected.

The registration RPC uses the existing protected-owner submission SELECT
boundary rather than a submission-level `SELECT ... FOR UPDATE`, allowing
later eligible files to register after `branch_locked_at` has already been
established.

The separate active-branch lookup retains its approved `FOR SHARE` behavior.

### Concurrency Verification

Runtime R13 tested first-file active registration against protected pre-upload
branch reassignment concurrently.

Observed valid serialized outcome:

- first-file registration succeeded exactly once
- branch lock was established
- concurrent branch reassignment was rejected
- the original branch remained authoritative
- no partial or inconsistent state remained

### Permanent Test 041

Permanent Test:

`041_registered_customer_active_file_registration.test.sql`

Assertions:

`40`

Result:

`PASS`

Coverage includes:

- required function existence
- function ownership/security/search path
- `order_files` RLS
- required trigger identities and timing
- required policy identities
- least-privilege grants
- Storage read restrictions
- browser write lockdown
- first-file branch locking
- later-file lock preservation
- file-slot enforcement
- file-size enforcement
- failed-insert rollback
- integration with protected pre-upload branch reassignment
- missing Storage-object rejection
- protected-owner security foundation preservation

### Regression Verification

Permanent regressions:

- Test 006 — 72 assertions — PASS
- Test 034 — 7 assertions — PASS
- Test 038 — 51 assertions — PASS
- Test 039 — 45 assertions — PASS
- Test 040 — 36 assertions — PASS

Complete database suite:

- files: `41`
- assertions: `2,110`
- failed files: `0`
- failed assertions: `0`

Database lint:

`PASS — no schema errors`

### Runtime Verification

Real local Storage/runtime verification:

- R1 first eligible file — PASS
- R2 protected branch-change rejection after first file — PASS
- R3 later eligible file after branch lock — PASS
- R4 slot above `maximum_files` — rejected
- R5 incompatible extension — rejected
- R6 service-specific size overflow — rejected
- R7 another customer's object — rejected
- R8 service-role-created object — rejected
- R9 direct browser `order_files` write — rejected
- R10 failed registration transactionality — PASS
- R11 no premature validation authority — PASS
- R12 complete temporary cleanup — PASS
- R13 registration/branch-change concurrency — PASS with valid serialized outcome

Supplemental MIME-only verification:

- `.pdf` filename
- `image/png` Storage MIME metadata
- registration rejected
- no active file row created
- no branch lock established

### QA Cleanup

Final temporary QA residue:

- branches: `0`
- services: `0`
- Auth users: `0`
- profiles: `0`
- Storage objects: `0`
- temporary harnesses: removed

### Database Baseline After RC-FILE-AUTHZ-2

Application tables:

`40 of 40`

Migrations:

`44`

Permanent database tests:

`41`

Passing assertions:

`2,110`

RLS-enabled SwiftPress application tables:

`2`

RLS-enabled application tables are currently:

- `public.order_submissions`
- `public.order_files`

`storage.objects` also remains protected by Supabase Storage RLS but is not one
of the 40 SwiftPress application tables.

### Security Boundary

RC-FILE-AUTHZ-2 does not implement:

- customer Upload UI
- trusted content/readability validation
- corruption detection
- password-protection validation
- SHA-256 computation
- preview generation
- DOCX conversion
- validation-status promotion to `valid`
- Automated File Analysis
- configuration
- authoritative pricing
- payment
- final order creation
- customer file download/listing
- signed URLs
- Guest file authorization
- Branch Admin file authorization
- Super Admin file authorization
- retention/deletion processing

A registered file remains pending until separately approved trusted validation
work succeeds.

### Hosted Staging State

RC-FILE-AUTHZ-2 was not applied to hosted Supabase.

Hosted staging remains at the previously deployed Migration 40 database
baseline.

Repository Migrations 41, 42, 43, and 44 remain undeployed to hosted staging.

A Git push is not a Supabase database deployment.

### Completion Decision

RC-FILE-AUTHZ-2 is complete.

SwiftPress now has:

- private Registered-Customer Storage staging
- protected staged-object registration
- pending `order_files` creation
- database-level service file-count enforcement
- database-level service file-size enforcement
- atomic first-active-file branch locking
- later-file registration with preserved branch-lock timestamp

The next implementation package must be selected through a fresh independent
Architecture review.

No next package is pre-authorized by this progress entry.

## RC-FILE-AUTHZ-3 — Protected Registered-Customer Upload Context Read Boundary

### Status

Completed, architecture-reviewed, locally verified, committed, pushed, and
synchronized.

### Completion Date

August 11, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Package Classification

High-risk database / authorization / Row Level Security package.

The package was intentionally isolated from the future Registered-Customer
Upload UI and from file-validation/AFA implementation.

### Implementation Commit

Commit:

`ae31e1b799a278bdd9958c3246ea0e8b5400fa58`

Commit message:

`feat(db): add registered customer upload context read`

Verified post-push state:

- local HEAD: `ae31e1b799a278bdd9958c3246ea0e8b5400fa58`
- remote HEAD: `ae31e1b799a278bdd9958c3246ea0e8b5400fa58`
- ahead: `0`
- behind: `0`
- working tree: clean

### Implementation Files

Created:

- `supabase/migrations/20260811150000_create_registered_customer_upload_context_read.sql`
- `supabase/tests/database/042_registered_customer_upload_context_read.test.sql`

No existing committed migration or permanent test was modified.

### Migration 45

Migration 45 creates:

`public.get_registered_customer_upload_context(uuid)`

Function contract:

- argument: `p_submission_id uuid`
- return type: `jsonb`
- volatility: `STABLE`
- security: `SECURITY DEFINER`
- owner: `swiftpress_function_owner`
- search path: `pg_catalog`
- authenticated execute: allowed
- anon execute: denied
- service-role execute: denied

The function creates no application-table browser access.

Migration 37's zero-direct-application-table-access browser boundary remains
preserved.

### Upload Context Data

The protected RPC returns:

- persisted submission ID
- persisted branch ID
- persisted service code
- current branch-lock state
- current service maximum file count
- current service maximum file size
- current allowed extensions
- current allowed MIME types
- active registered-file count
- whether another physical slot is available
- lowest unused physical file sequence
- canonical next Storage staging object name
- minimized active-file metadata

Active returned file metadata is limited to:

- file ID
- file sequence
- original filename
- MIME type
- extension
- byte size
- validation status

The RPC does not expose private existing Storage paths, pricing, totals,
payment state, order state, queue state, or customer-ownership internals.

### Persisted Authorization

The RPC derives customer identity internally.

The browser does not supply or authoritatively determine:

- customer UUID
- persisted branch
- persisted service
- branch-lock state
- service file count
- maximum file size
- allowed extensions
- allowed MIME types

The selected-branch cookie remains non-authoritative for an existing persisted
submission.

### Cross-Customer Non-Enumeration

Another customer's Registered submission and a nonexistent submission produce
the same protected missing-submission result.

This prevents the upload-context function from confirming another customer's
submission UUID.

### order_files Protected Read Policy

Migration 45 creates:

`order_files_protected_owner_select_registered_setup`

Command:

`SELECT`

Role:

`swiftpress_function_owner`

The protected owner receives only the required column-level `SELECT`
dependencies on `public.order_files`:

- `id`
- `submission_id`
- `file_sequence`
- `original_file_name`
- `mime_type`
- `extension`
- `size_bytes`
- `validation_status`
- `deleted_at`

Protected-owner table-level `order_files SELECT` remains denied.

Authenticated direct `order_files SELECT` remains denied.

RLS remains enabled on:

- `public.order_submissions`
- `public.order_files`

### Current Service Contract

The RPC reads current Registered-Customer upload limits and formats through:

`public.public_service_catalog`

It fails closed when:

- the persisted branch is inactive
- the service is inactive
- the service no longer allows Registered-Customer ordering
- the submission is no longer draft
- configuration is locked

### Physical File Slot Handling

The function selects the lowest currently unused physical file sequence within
the configured service maximum.

It intentionally does not use:

`MAX(file_sequence) + 1`

This preserves correctness when physical sequence gaps exist.

Existing database rows continue to occupy their unique physical sequence even
when they are not part of the customer-visible active-file list.

The returned next slot is advisory only.

Migration 43 Storage admission and Migration 44 active-file registration remain
the authoritative write-time boundaries.

### Canonical Next Storage Staging Name

When an available slot exists, the function derives:

`registered/<customer-uuid>/<submission-uuid>/<positive-file-sequence>`

The returned path is only the canonical next staging candidate.

It is not:

- a reservation
- a signed URL
- a file download path granting access
- an active `order_files` record

### Read-Only Contract

The RPC is read-only and does not:

- lock the submission
- lock the branch
- lock configuration
- mutate files
- mutate Storage
- change validation status
- create AFA state
- create pricing state
- create payment state
- create an order

No executable submission-level `FOR UPDATE` or `FOR SHARE` exists in the RPC.

The implementation static scanner initially detected `FOR UPDATE` only inside
the required explanatory SQL comment; comment-stripped executable SQL passed
the security scan.

### Permanent Test 042

Permanent Test:

`042_registered_customer_upload_context_read.test.sql`

Assertions:

`50`

Result:

`PASS`

Coverage includes:

- protected RPC catalog contract
- exact function argument
- authenticated execution boundary
- anon/service-role denial
- `order_files` RLS
- protected-owner SELECT policy
- least-privilege column reads
- zero browser direct `order_files SELECT`
- restricted protected-owner role
- own empty upload context
- persisted branch/service
- current service limits/formats
- first available physical slot
- canonical Storage staging name
- branch-lock state
- sequence-gap handling
- full-slot behavior
- active-file ordering
- sensitive-field minimization
- cross-customer non-enumeration
- missing UUID rejection
- NULL submission rejection
- locked configuration
- non-draft lifecycle
- inactive branch
- inactive service
- Branch Admin rejection
- inactive-customer rejection

### Regression Verification

Immutable regressions:

- Test 034 — PASS
- Test 037 — PASS
- Test 038 — PASS
- Test 039 — PASS
- Test 040 — PASS
- Test 041 — PASS

Combined regression assertions:

`196`

Complete database suite:

- permanent test files: `42`
- assertions: `2,160`
- failed files: `0`
- failed assertions: `0`

Database lint:

`PASS — no schema errors`

### Database Baseline After RC-FILE-AUTHZ-3

Application tables:

`40 of 40`

Migrations:

`45`

Permanent database tests:

`42`

Passing assertions:

`2,160`

RLS-enabled SwiftPress application tables:

`2`

Current application-table RLS coverage:

- `public.order_submissions`
- `public.order_files`

### Registered-Customer File Intake Progress

Completed foundation:

- protected Registered submission creation
- protected pre-upload branch reassignment
- service-selection/order-setup application entry
- private Registered-Customer Storage staging admission
- protected staged-object active-file registration
- database file-count enforcement
- database file-size enforcement
- first-active-file branch locking
- later-file registration after branch locking
- protected upload-context read

Still not implemented by RC-FILE-AUTHZ-3:

- actual browser Storage upload application wiring
- Upload page implementation
- upload progress/retry presentation
- trusted file readability validation
- corruption detection
- password-protection validation
- preview generation
- DOCX conversion
- SHA-256 computation
- validation-status promotion
- AFA
- page analyses
- order configuration
- authoritative pricing
- payment
- final order creation
- customer file deletion/replacement
- Guest file authorization
- Branch Admin file authorization
- Super Admin file authorization

### UI Boundary

RC-FILE-AUTHZ-3 has no UI implementation.

No UI/design files were required.

A future Upload UI implementation must start in a fresh Codex chat and the
Architecture package must explicitly identify the applicable SwiftPress Upload
reference images that must be re-uploaded into that chat.

### Hosted Staging State

Migration 45 was not deployed to hosted Supabase.

Git commit/push of the migration is repository synchronization only and must
not be treated as a database deployment.

Hosted staging remains at its separately documented deployed database baseline.

### Completion Decision

RC-FILE-AUTHZ-3 is complete.

The Registered-Customer workflow now has a protected database read boundary
capable of supplying persisted Upload-page context without weakening
Migration 37 browser table lockdown.

The next package must be chosen through a fresh Independent Architecture
Review.
No next package is pre-authorized by this progress entry.

## RC-FILE-AUTHZ-4 — Registered-Customer Staging Occupancy Guard and Unregistered-Object Recovery

### Status

Completed, architecture-reviewed, locally verified, concurrency-verified,
committed, pushed, and synchronized.

### Completion Date

August 12, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Package Classification

High-risk database / Supabase Storage / authorization / RLS security package.

The package was intentionally isolated from the customer Upload UI and from
trusted validation/AFA work.

### Implementation Commit

Commit:

`c3794dc8284106326d8f950dc418ab1e062e6ea1`

Commit message:

`feat(storage): protect registered customer staging recovery`

Verified post-push state:

- local HEAD: `c3794dc8284106326d8f950dc418ab1e062e6ea1`
- remote HEAD: `c3794dc8284106326d8f950dc418ab1e062e6ea1`
- ahead: `0`
- behind: `0`
- working tree: clean

### Implementation Files

Created:

- `supabase/migrations/20260812100000_create_registered_customer_staging_recovery_security.sql`
- `supabase/tests/database/043_registered_customer_staging_recovery_security.test.sql`

No existing committed migration or permanent test was modified.

### Migration 46

Migration 46 extends the Registered-Customer private Storage staging boundary.

It replaces the effective implementations of:

- `public.can_stage_registered_customer_storage_object(text)`
- `public.register_registered_customer_staged_file(text,text)`

through a new migration while leaving Migrations 43 and 44 immutable.

It also creates:

- `public.can_manage_registered_customer_unregistered_storage_object(text)`
- `public.can_delete_registered_customer_unregistered_storage_object(text)`

and the authenticated Storage policies:

- `storage_objects_registered_customer_select_unregistered_stage`
- `storage_objects_registered_customer_delete_unregistered_stage`

### Physical Slot Occupancy

New private Storage staging is denied whenever a matching:

`order_files(submission_id, file_sequence)`

row already exists.

This applies to:

- active file metadata
- deleted file metadata

Physical sequences are not reused simply because a metadata row is marked
deleted.

This preserves the underlying unique physical-slot contract.

### Unregistered Staging Recovery

An object may be recovered through the customer staging-recovery boundary only
when:

- the current caller is an active Registered Customer
- Storage path is canonical
- path customer UUID equals the current customer
- submission belongs to that customer
- submission remains `draft`
- configuration remains unlocked
- no matching `order_files` physical slot exists

Branch locking alone does not prevent cleanup of an unregistered later-slot
object.

Inactive branch or inactive service state also does not strand already-staged
unregistered bytes.

These conditions prevent new staging but do not prevent safe rollback of
temporary unregistered bytes.

### Storage SELECT Recovery

The authenticated Storage SELECT policy:

`storage_objects_registered_customer_select_unregistered_stage`

uses:

`public.can_manage_registered_customer_unregistered_storage_object(name)`

The helper is:

- `STABLE`
- `SECURITY DEFINER`
- owned by `swiftpress_function_owner`
- `search_path=pg_catalog`

The SELECT path is intentionally non-locking.

### Storage DELETE Recovery

The authenticated Storage DELETE policy:

`storage_objects_registered_customer_delete_unregistered_stage`

uses:

`public.can_delete_registered_customer_unregistered_storage_object(name)`

The helper is:

- `VOLATILE`
- `SECURITY DEFINER`
- owned by `swiftpress_function_owner`
- `search_path=pg_catalog`

It performs:

1. pre-lock `can_manage(...)`
2. transaction-level advisory lock
3. post-lock `can_manage(...)`

Only the post-lock revalidation is authoritative.

### Registration/Delete Serialization

Migration 46 adds the same transaction-level advisory lock to:

`public.register_registered_customer_staged_file(text,text)`

The shared lock namespace is based on:

`swiftpress:order-files:<canonical-object-name>`

Registration takes the lock before staging admission and Storage metadata
validation.

Recovery DELETE takes the same lock before its final authorization decision.

This serializes registration against removal of the same staged object.

### Valid Concurrency Outcomes

Valid registration-first outcome:

- registration succeeds
- exactly one `order_files` row exists
- validation status remains `pending`
- recovery DELETE is denied
- Storage object remains

Valid deletion-first outcome:

- Storage deletion succeeds
- registration subsequently fails revalidation
- zero matching `order_files` rows exist
- no partial branch lock remains
- Storage object is absent

Forbidden outcome:

`order_files row exists`
while
`Storage object is absent`

### No Storage Overwrite Authority

RC-FILE-AUTHZ-4 adds no authenticated Storage UPDATE policy.

Overwrite/upsert/replacement remains denied.

This package does not implement customer replacement or deletion of an already
registered SwiftPress file.

### Protected-Owner Boundary

The protected function owner remains:

- non-login
- non-inheriting
- non-superuser
- unable to create databases
- unable to create roles
- non-replication
- non-BYPASSRLS

Temporary Migration 46 ownership capability is removed before transaction
completion.

No permanent `CREATE` or usable escalation membership remains.

### Browser Database Boundary

Migration 37 browser application-table lockdown remains intact.

Browser application-table privilege count:

`0`

No direct authenticated application-table access was introduced.

### Permanent Test 043

Permanent Test:

`043_registered_customer_staging_recovery_security.test.sql`

Assertions:

`43`

Result:

`PASS`

Coverage includes:

- preserved staging-helper contract
- authenticated execution boundary
- physical active-slot occupancy
- physical deleted-slot occupancy
- recovery-helper contract
- delete-specific serialization helper
- SELECT and DELETE Storage policies
- SELECT → non-locking management helper
- DELETE → locking delete helper
- advisory-lock registration contract
- delete-helper pre/post-lock revalidation
- Storage RLS
- least-privilege dependencies
- application-table lockdown
- protected-owner role restrictions
- cross-customer denial
- malformed path denial
- configuration-lock denial
- non-draft denial
- branch-locked later-file cleanup
- inactive-branch cleanup
- inactive-service cleanup
- recovery independent of current maximum-file reduction

### Regression Verification

Immutable regressions:

- Test 034 — 7 assertions — PASS
- Test 037 — 17 assertions — PASS
- Test 038 — 51 assertions — PASS
- Test 039 — 45 assertions — PASS
- Test 040 — 36 assertions — PASS
- Test 041 — 40 assertions — PASS
- Test 042 — 50 assertions — PASS

Combined immutable regression assertions:

`246`

Complete database suite:

- permanent test files: `43`
- assertions: `2,203`
- failed files: `0`
- failed assertions: `0`

Database lint:

`PASS — no schema errors`

### Storage API Runtime Verification

S1–S12 all passed:

- S1 — eligible own staging
- S2 — own unregistered-object read
- S3 — own unregistered-object recovery deletion
- S4 — cross-customer isolation
- S5 — ownerless-object isolation
- S6 — occupied physical-slot denial
- S7 — later staging/recovery after branch lock
- S8 — registration removes staging-recovery authority
- S9 — registered bytes/path/identity preservation
- S10 — upsert/overwrite denial
- S11 — active-registration/branch-lock regression
- S12 — complete fixture cleanup

### S13 Concurrency Verification

Registration and Storage DELETE were executed concurrently through independent
authenticated requests against the same canonical object.

Six synchronized iterations:

- registration wins: `3`
- deletion wins: `3`
- metadata-without-bytes final states: `0`
- duplicate physical slots: `0`
- partial failed-registration branch locks: `0`

Both valid serialization orders were exercised.

The forbidden state did not occur.

### QA Cleanup

Final temporary QA residue:

- Storage objects: `0`
- Auth users: `0`
- profiles: `0`
- services: `0`
- branches: `0`
- order submissions: `0`
- order files: `0`

Temporary concurrency harness:

removed

Storage cleanup:

performed through Storage API.

### Database Baseline After RC-FILE-AUTHZ-4

Application tables:

`40 of 40`

Migrations:

`46`

Permanent database tests:

`43`

Passing assertions:

`2,203`

RLS-enabled SwiftPress application tables:

`2`

Current SwiftPress application-table RLS coverage:

- `public.order_submissions`
- `public.order_files`

Supabase Storage RLS remains separate from the 40 SwiftPress application-table
count.

### Registered-Customer File Intake Progress

Completed foundation now includes:

- protected Registered submission creation
- protected pre-upload branch reassignment
- service-selection/order-setup entry
- private Registered-Customer Storage staging
- active-file registration
- file-count enforcement
- file-size enforcement
- first-active-file branch locking
- later-file branch-lock preservation
- protected upload-context read
- physical staging-slot occupancy guard
- unregistered staging recovery
- registration/delete concurrency serialization

### Still Not Implemented by RC-FILE-AUTHZ-4

This package does not implement:

- customer Upload page/application wiring
- upload progress UI
- application retry/recovery UX
- registered-file deletion/replacement
- trusted readability validation
- corruption detection
- password-protection detection
- preview generation
- DOCX conversion
- SHA-256 computation
- validation-state promotion
- AFA
- page analyses
- service-specific configuration
- authoritative costing
- payment
- final order creation
- Guest file authorization
- Branch Admin file authorization
- Super Admin file authorization

### UI Boundary

RC-FILE-AUTHZ-4 has no UI implementation.

No UI/design files were required.

Any future package creating or materially modifying the Registered-Customer
Upload interface must start in a fresh Codex chat and explicitly identify every
applicable SwiftPress Upload design reference that must be re-uploaded into
that chat.

### Hosted Deployment Boundary

Migration 46 was not deployed to remote Supabase.

Git commit/push is repository synchronization only and must not be interpreted
as database deployment.

Hosted staging remains at its separately tracked deployed database baseline.

### Completion Decision

RC-FILE-AUTHZ-4 is complete.

SwiftPress now protects the gap between successful private Storage staging and
successful active-file registration, including the concurrent registration
versus recovery-deletion race.

The next implementation package must be chosen through a fresh Independent
Architecture Review.
No next package is pre-authorized by this progress entry.

## RC-FILE-UPLOAD-1 — Registered-Customer Private File Upload, Protected Registration, and Recovery UX

### Status

Completed, architecture-reviewed, application-verified, database-regression
verified, authenticated-browser verified, committed, pushed, and synchronized.

### Completion Date

August 12, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Package Classification

Bounded three-slice application integration package.

Slices:

- RC-FILE-UPLOAD-1A — protected upload-context hydration and service-aware
  Upload page
- RC-FILE-UPLOAD-1B — private Storage upload and protected active-file
  registration
- RC-FILE-UPLOAD-1C — failure reconciliation, unregistered-stage recovery,
  accessibility, and responsive runtime states

### Implementation Commit

Commit:

`1b81c75744b089d150a69ff850082a120c60d09c`

Commit message:

`feat(order): add registered customer file upload`

Verified post-push state:

- local HEAD: `1b81c75744b089d150a69ff850082a120c60d09c`
- remote HEAD: `1b81c75744b089d150a69ff850082a120c60d09c`
- ahead: `0`
- behind: `0`
- working tree: clean

### Implementation Files

Modified:

- `app/order/draft/[submissionId]/page.tsx`

Created:

- `app/order/draft/[submissionId]/registered-customer-file-upload.tsx`
- `app/order/draft/[submissionId]/loading.tsx`
- `lib/order/registered-customer-upload-context.ts`

No database migration or permanent pgTAP test was added.

### Protected Upload Page

`/order/draft/[submissionId]` now implements the Registered-Customer File
Upload stage.

Persisted order/file context is loaded exclusively through:

`public.get_registered_customer_upload_context(uuid)`

The page resolves branch/service presentation only through:

- `public.public_active_branches`
- `public.public_service_catalog`

It does not directly read protected base tables.

Customer-facing terminology remains:

`order setup`

rather than exposing the internal pre-payment `draft` status as a customer
Draft Order concept.

### Upload Context Validation

A dedicated application parser validates Migration 45's JSON response.

It recognizes exactly:

- `bw_print`
- `colored_print`
- `book_binding`
- `photo_print`
- `tarpaulin_printing`

The parser verifies:

- persisted submission
- persisted branch
- service code
- branch-lock state
- current file limits
- current allowed formats
- active file count
- active file metadata
- validation states
- next physical slot
- canonical next private Storage object name

The parser does not incorrectly reject historical persisted file sequences
solely because a service's current maximum may later become smaller.

### Private Browser Storage Upload

The Client Component stages bytes through authenticated Supabase Storage:

`order-files`

using the exact protected:

`next_storage_object_name`

and:

`upsert: false`

The application does not create public or permanent signed file URLs.

### Protected File Registration

Successful Storage staging is followed by:

`public.register_registered_customer_staged_file(text,text)`

The browser supplies only:

- canonical object name
- original filename

The protected database layer remains authoritative for:

- customer identity
- submission ownership
- persisted branch
- service
- physical sequence
- Storage owner
- MIME
- size
- pending validation state
- first-file branch lock

### Pending Validation Boundary

A successfully registered file is shown as:

`Pending validation`

RC-FILE-UPLOAD-1 intentionally ends before trusted content validation.

No file is declared:

- readable
- valid
- analyzed
- preview-ready
- print-ready

merely because upload and registration succeeded.

### Multiple Files

One browser operation is active at a time.

Multi-file services use:

upload
→ registration
→ authoritative route refresh
→ newly returned next slot
→ next upload

This prevents multiple client operations from sharing one stale physical slot.

### Tarpaulin Runtime

Tarpaulin successfully registered its first permitted file.

After authoritative refresh, no second slot remained.

The Upload UI therefore presented the file-limit state without implementing
premature Tarpaulin configuration.

### Branch Lock Runtime

Before the first active registered file:

- branch-change lifecycle remained available

After first successful file registration:

- branch became locked
- existing saved pre-upload branch-change route could not change the persisted
  submission branch
- original persisted branch remained authoritative

### Failure Reconciliation

The client does not treat a failed registration response as definitive proof
that registration failed.

It rechecks protected context first.

If the expected physical sequence already exists:

- result is registered
- recovery DELETE is not requested

If the sequence remains unregistered:

- exact staged-object recovery is requested
- context is reread afterward
- a concurrent registration result is recognized if present

If the final state cannot be safely reconciled:

- automatic retry stops
- customer is instructed to refresh

### R13-A Runtime Verification

Human browser QA deliberately blocked the registration request after successful
private Storage staging.

Observed:

- registration blocked by DevTools
- protected context reread
- no registered sequence
- exact staged-object recovery deletion
- second protected context reread
- customer returned to retryable state

Direct local verification:

- status: `draft`
- `branch_locked_at`: `NULL`
- `configuration_locked_at`: `NULL`
- registered file count: `0`
- remaining staged Storage objects: `0`

Result:

`PASS`

### R13-B Runtime Verification

A QA-only actual browser/client harness deterministically exercised successful
backend registration followed by synthetic loss of the successful browser
response.

Three fresh iterations produced:

- backend registration commit: `3/3`
- synthetic post-success response loss: `3/3`
- authoritative context reread: `3/3`
- expected sequence found: `3/3`
- reconciliation result registered: `3/3`
- recovery DELETE attempts: `0`
- one `order_files` row per iteration
- one private Storage object per iteration
- `validation_status = pending`
- `branch_locked_at IS NOT NULL`
- `configuration_locked_at IS NULL`
- duplicate slots: `0`
- metadata-without-bytes outcomes: `0`
- refresh persistence: PASS

Result:

`PASS`

### Complete Runtime QA

- R2 — B&W first-file upload: PASS
- R3 — second supported document: PASS
- R4 — unsupported extension: PASS
- R5 — zero-byte file: PASS
- R6 — maximum-size UX: PASS
- R7 — Photo Print: PASS
- R8 — Tarpaulin one-file behavior: PASS
- R9 — protected branch-lock integration: PASS
- R10 — cross-customer route isolation: PASS
- R11 — registered-file recovery protection: PASS
- R12 — refresh persistence: PASS
- R13-A — registration-failure reconciliation: PASS
- R13-B — registration-success response-loss reconciliation: PASS
- R14 — functional accessibility: PASS
- R15 — responsive usability: PASS
- R16 — private-file browser/network boundary: PASS

### R16 Private-File Verification

The final isolated actual-browser rerun observed:

- private Storage staging HTTP 200
- registration RPC HTTP 200
- Next.js route refresh
- filename visible in Current files after approximately 1.6 seconds
- protected context `file_count = 1`
- exactly one `order_files` row
- exactly one private Storage object
- validation state `pending`
- `deleted_at IS NULL`
- branch locked
- configuration unlocked
- duplicate slots: zero
- metadata-without-bytes: zero
- recovery DELETE attempts: zero

The earlier 30-second R16 harness timeout was a QA observation false negative.

No application defect was found.

### R16 Security Boundary

Verified:

- authenticated private Storage API used
- protected registration RPC used
- protected context reloaded through the server route
- no public Storage URL
- no permanent signed URL
- no service-role credential in browser requests
- no customer-visible private Storage path
- no privileged secret exposure
- no raw protected error
- no direct browser request to:
  - `order_files`
  - `order_submissions`
  - `branches`
  - `services`

### Functional Accessibility

Verified:

- keyboard file selection
- visible focus
- error focus
- status text
- disabled/busy controls
- duplicate-operation prevention
- no drag/drop-only workflow
- no color-only validation meaning

### Responsive Verification

Upload workflow remained usable at:

- desktop
- tablet
- mobile

This is functional responsive completion only.

Exact final visual fidelity remains deferred to the dedicated UI/Design
Fidelity Pass.

The current page remains intentionally modifiable during that later pass.

### UI References

The package used the supplied Upload references:

- `Order Upload (B&W and Colored).png`
- `Order Upload (Bookbinding ).png`
- `Order Upload (Loose Photo Print).png`
- `Order Upload (Loose Photo Print) - SCROLLED.png`
- `Order Upload (Package Photo Print).png`
- `Order Upload (Package Photo Print)-SCROLLED.png`

No exact Tarpaulin Upload reference was supplied.

Tarpaulin therefore reused the established SwiftPress Upload visual language
without inventing unsupported configuration.

Future Codex UI packages must receive applicable references again because each
implementation package begins in a fresh Codex chat.

If an exact page/component/state reference is not supplied, Codex may take
visual inspiration from other existing SwiftPress pages and supplied design
references, but that does not authorize changes to functionality, security,
accessibility, architecture, business rules, or approved scope.

### Application Verification

- TypeScript: PASS
- ESLint: PASS
- production build: PASS
- `git diff --check`: PASS
- database lint: PASS

Targeted permanent database regressions:

- Test 038 — 51 PASS
- Test 039 — 45 PASS
- Test 040 — 36 PASS
- Test 041 — 40 PASS
- Test 042 — 50 PASS
- Test 043 — 43 PASS

Combined targeted assertions:

`265`

Complete permanent suite:

- files: `43`
- assertions: `2,203`
- failed files: `0`
- failed assertions: `0`

### Database Baseline

Application tables:

`40 of 40`

Migrations:

`46`

Permanent database tests:

`43`

Passing assertions:

`2,203`

RLS-enabled SwiftPress application tables:

`2`

Current application-table RLS coverage remains:

- `public.order_submissions`
- `public.order_files`

### Registered-Customer File Intake Completion

Completed file-intake foundation now includes:

- protected submission creation
- protected pre-upload branch reassignment
- service-selection/order-setup entry
- private Storage staging
- protected active-file registration
- file-count enforcement
- file-size enforcement
- first-file branch lock
- later-file branch-lock preservation
- protected upload-context read
- physical-slot staging guard
- unregistered-stage recovery
- registration/delete concurrency serialization
- actual customer Upload page
- authenticated private browser Storage upload
- protected registration wiring
- dynamic current service constraints
- active-file presentation
- Pending validation presentation
- ambiguous-failure reconciliation
- accessible upload states
- responsive upload workflow

### Still Pending After RC-FILE-UPLOAD-1

Not yet implemented:

- trusted file-content validation
- corruption detection
- password-protection detection
- trusted PDF/DOCX/image inspection
- SHA-256 computation
- preview generation
- DOCX conversion
- validation-state promotion
- Automated File Analysis
- `file_analyses`
- `file_page_analyses`
- service configuration workflow
- finishing workflow
- Photo Print configuration
- Tarpaulin configuration
- authoritative cost calculation
- payment
- final order creation
- registered-file deletion/replacement
- Guest file authorization
- staff file authorization

### Local QA Fixture Boundary

Local browser QA required temporary active branch/service/customer/file data.

Codex-created R13/R16 Auth, profile, submission, file, Storage, browser-profile,
dependency, script, and harness artifacts were removed after testing.

Manually-created local branch/service QA fixtures may remain temporarily for
subsequent local module testing.

They are not committed repository state and were not deployed remotely.

### Hosted Deployment Boundary

RC-FILE-UPLOAD-1 was verified against local Supabase only.

No remote Supabase database or Storage mutation occurred.

Git synchronization does not deploy local Migrations 41–46.

Hosted staging remains at its separately tracked deployed database baseline.

### Completion Decision

RC-FILE-UPLOAD-1 is complete.

Registered Customers can now securely stage supported files to private
Storage, register them through protected backend authority, see authoritative
pending file state, preserve first-file branch locking, and recover safely
from ambiguous upload failures.

The next implementation package must be selected by a fresh Independent
Architecture Review.

Trusted file validation and AFA are the next expected workflow dependency, but
they are not pre-authorized by this documentation entry.

## RC-FILE-VALIDATION-AUTHZ-1 — Trusted Registered-Customer File Validation Boundary

### Status

Completed, architecture-reviewed, security-corrected, locally verified,
committed, pushed, and synchronized.

### Completion Date

August 12, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Package Type

High-risk database/security package — single isolated slice.

### Implementation Commit

Commit:

`363270844c5b8651b5c5d9193a4b75b3fa70525a`

Commit message:

`feat(db): add registered customer file validation boundary`

Verified post-push state:

- local HEAD: `363270844c5b8651b5c5d9193a4b75b3fa70525a`
- remote HEAD: `363270844c5b8651b5c5d9193a4b75b3fa70525a`
- ahead: `0`
- behind: `0`
- working tree: clean

### Migration 47

Created:

`supabase/migrations/20260812100001_create_registered_customer_file_validation_boundary.sql`

The migration timestamp was corrected while still uncommitted so Migration 47
appends after:

`20260812100000_create_registered_customer_staging_recovery_security.sql`

It does not insert the new validation boundary before an already committed
later migration.

### Permanent Test 044

Created:

`supabase/tests/database/044_registered_customer_file_validation_boundary.test.sql`

Assertions:

`52`

Result:

PASS.

### Purpose

Migration 47 establishes the trusted database security boundary required for
server-side Registered-Customer file validation.

The current upload workflow ends successful file registration with:

`validation_status = pending`

Migration 47 provides the trusted server-only path that can later record:

`pending → valid`

or:

`pending → invalid`

after real private file contents have been inspected.

The migration does not itself perform file parsing or validation.

### Product Workflow

The intended Registered-Customer experience remains:

`Choose File`
→ `Uploading`
→ `Validating`
→ `Valid`

or:

`Choose File`
→ `Uploading`
→ `Validating`
→ `Invalid + safe reason`

Upload and validation are therefore one continuous customer workflow even
though private staging, registration, trusted inspection, and terminal
validation are separate technical/security stages.

No customer-facing manual validation action is intended.

### Dedicated Validation Owner

Migration 47 introduces:

`swiftpress_file_validation_owner`

Properties:

- NOLOGIN
- NOINHERIT
- NOSUPERUSER
- NOCREATEDB
- NOCREATEROLE
- NOREPLICATION
- NOBYPASSRLS

It is intentionally separate from the existing:

`swiftpress_function_owner`

The shared protected owner remains unchanged and is not broadened for trusted
file-validation work.

### Architecture Correction

The first uncommitted implementation granted `service_role` direct
application-column privileges so `SECURITY INVOKER` validation functions could
operate.

Architecture rejected that design before commit because direct
`service_role` validation writes could bypass the protected completion RPC.

The final approved design instead uses:

- dedicated `swiftpress_file_validation_owner`
- narrow direct privileges only for that owner
- dedicated RLS policies
- `SECURITY DEFINER` trusted validation RPCs
- `service_role` RPC EXECUTE only
- no new direct service-role SwiftPress application-table validation authority

The correction was completed inside the still-uncommitted Migration 47 and
Test 044.

No additional correction migration or Test 045 was created.

### Trusted Validation Context Function

Created:

`public.get_registered_customer_file_validation_context(uuid)`

Returns:

`jsonb`

Security:

`SECURITY DEFINER`

Owner:

`swiftpress_file_validation_owner`

Search path:

`pg_catalog`

EXECUTE:

- service_role: yes
- authenticated: no
- anon: no
- PUBLIC: no

This function returns the minimum authoritative persisted file/service context
needed by the future trusted validation processor.

### Trusted Validation Completion Function

Created:

`public.complete_registered_customer_file_validation(...)`

Returns:

`uuid`

Security:

`SECURITY DEFINER`

Owner:

`swiftpress_file_validation_owner`

Search path:

`pg_catalog`

EXECUTE:

- service_role: yes
- authenticated: no
- anon: no
- PUBLIC: no

This is the authoritative database mutation boundary for terminal trusted file
validation.

### Allowed Validation Transitions

Allowed:

- pending → valid
- pending → invalid

Rejected:

- pending → pending
- valid → invalid
- invalid → valid
- conflicting terminal rewrites

Exact replays of an already committed identical terminal result are
idempotently accepted.

Conflicting replays fail closed.

### Direct service_role Mutation Denied

Migration 47 does not give `service_role` direct validation-write authority on
SwiftPress application tables.

Verified:

- no order_files table UPDATE
- no UPDATE on the seven validation-result columns
- no validation-workflow order_files SELECT
- no validation-workflow order_submissions SELECT
- no validation-workflow services SELECT

Permanent Test 044 verifies that a direct service-role validation update is
denied while the trusted completion RPC remains callable.

Existing unrelated Supabase backend/Storage capabilities were not removed.

### Validation Result Columns

Only the existing validation-result columns are mutable through the dedicated
trusted role:

- `sha256_hex`
- `page_count`
- `validation_status`
- `validation_message`
- `preview_bucket`
- `preview_object_path`
- `preview_generated_at`

The completion boundary does not change persisted registered-file identity.

### Original Object Protection

Completion remains bound to the exact persisted original object path.

The registered source private Storage object must still exist.

A metadata-without-bytes state cannot be promoted to a terminal trusted
validation result.

### Validation Message Rules

Valid results cannot carry an invalid-file message.

Invalid results require a nonblank safe validation message.

Future processing must sanitize customer-facing validation failures rather
than exposing parser/runtime/database internals.

### SHA-256 and Page Count

Trusted SHA-256 values follow the approved lowercase 64-character hexadecimal
format.

When page count is supplied it must be positive.

Actual SHA-256 calculation and trusted page counting remain future processor
work.

### Preview Integrity

Preview bucket/path/timestamp metadata follows the existing pair-integrity
contract.

When preview metadata is supplied:

- the bucket must exist
- the bucket must be private
- the preview object must exist

No public or permanent signed URL is stored as preview metadata.

A valid DOCX requires its generated preview metadata in accordance with the
governing functional requirement.

Actual DOCX-to-PDF conversion remains future implementation work.

### Storage Privilege Boundary

The dedicated validation owner receives only read-only Storage metadata access
needed to confirm original/preview object integrity.

It receives no Storage:

- INSERT
- UPDATE
- DELETE

Storage metadata existence checks use read-only queries.

### Dedicated Validation RLS

Created policies:

- `order_files_file_validation_owner_select`
- `order_files_file_validation_owner_update`
- `order_submissions_file_validation_owner_select`
- `storage_objects_file_validation_owner_select_private`
- `storage_buckets_file_validation_owner_select_private`

All target only:

`swiftpress_file_validation_owner`

Existing browser and `swiftpress_function_owner` policies remain unchanged.

### Existing Protected Owner

`swiftpress_function_owner` remains:

- NOLOGIN
- NOINHERIT
- NOSUPERUSER
- NOCREATEDB
- NOCREATEROLE
- NOREPLICATION
- NOBYPASSRLS

Migration 47 does not add validation-table authority to it.

### Lifecycle Enforcement

Terminal validation remains restricted to an active Registered-Customer
pre-order file in the appropriate mutable workflow state.

The validation boundary preserves:

- Registered storage scope
- active file state
- no finalized order association
- Registered submission
- technical draft setup state
- first-file branch lock
- configuration still unlocked
- original file identity
- original private object existence

Validation completion is blocked after configuration locking.

### Inactive Persisted Service

An already registered file remains available to the trusted validator even if
the associated service becomes inactive after registration.

This prevents a service deactivation from leaving already-persisted customer
files permanently stuck in Pending validation.

It does not authorize new Registered-Customer orders for inactive services.

### AFA Separation

Migration 47 performs no AFA mutation.

Verified:

- zero new `file_analyses` rows
- zero new `file_page_analyses` rows

File validation continues to belong to:

`order_files`

AFA continues to belong to:

`file_analyses`

and:

`file_page_analyses`

for services where AFA applies.

Photo Print and Tarpaulin do not receive fabricated AFA rows.

### Verification Results

Local database reset:

PASS through Migration 47.

The Supabase CLI reported a transient Docker HTTP 502 during its
post-migration restart phase.

The local database was confirmed healthy afterward with all 47 migrations
applied.

The configured local-only `order-files` bucket omitted during that restart was
restored before validation verification.

No repository or hosted Supabase state was changed by the recovery.

Database lint:

PASS.

Permanent Test 044:

- assertions: 52
- failures: 0

Focused regressions passed for:

- Test 006
- Test 010
- Test 011
- Test 024
- Test 034
- Tests 038–044

Full permanent database suite:

- files: 44
- assertions: 2,255
- failed files: 0
- failed assertions: 0

`git diff --check`:

PASS.

### Database Baseline After RC-FILE-VALIDATION-AUTHZ-1

Application tables:

`40 of 40`

Migrations:

`47`

Permanent database tests:

`44`

Passing assertions:

`2,255`

### Current File-Intake Architecture

Registered-Customer file intake now includes:

1. protected submission creation
2. protected pre-upload branch reassignment
3. service-selection/order-setup entry
4. private Storage staging authorization
5. active-file registration
6. file-count enforcement
7. file-size enforcement
8. first-active-file branch locking
9. protected upload-context read
10. staging-slot occupancy protection
11. unregistered-object recovery
12. registration/delete concurrency serialization
13. actual customer Upload page
14. authenticated browser private upload
15. protected registration RPC integration
16. ambiguous-result reconciliation
17. Pending validation presentation
18. dedicated trusted validation owner
19. trusted validation context RPC
20. trusted terminal validation RPC
21. terminal transition protection
22. validation result idempotency
23. original-object integrity verification
24. private preview integrity verification
25. browser/service-role direct validation-write prevention

### Still Pending

RC-FILE-VALIDATION-AUTHZ-1 does not implement the actual validation processor.

Still future work includes:

- automatic invocation after successful file registration
- trusted reading of private source bytes
- real MIME/content inspection
- PDF readability validation
- PDF corruption detection
- password-protection detection
- DOCX structural validation
- image readability/decoding validation
- service compatibility inspection
- SHA-256 computation from bytes
- trusted page count
- DOCX-to-PDF conversion
- preview upload
- automatic terminal validation completion
- customer Valid/Invalid UI transition
- safe invalid-file reason presentation
- registered invalid-file replacement/removal
- Automated File Analysis
- file analyses
- page analyses
- service configuration
- finishing selection
- Photo Print configuration
- Tarpaulin configuration
- authoritative pricing
- payment
- final order creation

### Deployment Boundary

Migration 47 has been verified locally only.

No remote Supabase mutation occurred.

No deployment occurred.

The Git push containing Migration 47 does not deploy it to hosted Supabase.

Hosted staging remains at its separately tracked database deployment baseline.

### Completion Decision

RC-FILE-VALIDATION-AUTHZ-1 is complete.

SwiftPress now has a dedicated trusted database boundary that a future
server-side validator can use to obtain authoritative validation context and
safely record Valid or Invalid results without giving the browser or
`service_role` direct validation-column mutation authority.

The next implementation package is not pre-authorized.

A fresh Independent Architecture Review must select the actual trusted
file-validation processing/orchestration package and determine which tightly
related non-security slices may safely be bundled.

## RC-FILE-VALIDATION-1 — Trusted Registered-Customer File Validation Processor

### Status

Completed, architecture-reviewed, security-reviewed, mechanically verified,
committed, pushed, and synchronized.

### Completion Date

August 13, 2026

### Functional Module

Registered Customer

### Package

RC-FILE-VALIDATION-1 — Trusted Registered-Customer File Validation Processor

### Package Slice

RC-FILE-VALIDATION-1A — Private-Byte Validation, DOCX Preview Generation, and
Protected Terminal Completion

### Branch

`module-registered-customer`

### Starting HEAD

`20feeca90d3fc46b725a4919259df5961cf025ae`

### Implementation Commit

`af173bcac500a96ddab676ce3ca56826d0bddf11`

Implementation message:

`feat(validation): add trusted registered customer file validator`

### Implementation Size

15 files changed

1,874 insertions

### Implementation Files

Created:

- `services/file-validator/.dockerignore`
- `services/file-validator/.env.example`
- `services/file-validator/.gitignore`
- `services/file-validator/Dockerfile`
- `services/file-validator/app/__init__.py`
- `services/file-validator/app/docx_preview.py`
- `services/file-validator/app/main.py`
- `services/file-validator/app/models.py`
- `services/file-validator/app/settings.py`
- `services/file-validator/app/supabase_gateway.py`
- `services/file-validator/app/validator.py`
- `services/file-validator/requirements.txt`
- `services/file-validator/tests/test_api.py`
- `services/file-validator/tests/test_gateway.py`
- `services/file-validator/tests/test_validator.py`

No existing tracked repository file was modified in the implementation commit.

### Functional Completion

RC-FILE-VALIDATION-1 adds the first trusted server-side processor that performs
actual Registered-Customer file inspection after private upload and protected
registration.

The workflow now supports:

1. protected pending file registration
2. trusted validation-context retrieval through Migration 47
3. private original-byte download
4. persisted/downloaded size reconciliation
5. SHA-256 calculation from the original bytes
6. actual format detection
7. service/extension/MIME compatibility checking
8. PDF validation
9. JPEG/PNG validation
10. DOCX structural validation
11. isolated LibreOffice DOCX-to-PDF preview generation
12. Tarpaulin exactly-one-page/design enforcement
13. private deterministic preview persistence
14. protected terminal Valid/Invalid completion
15. retry-safe handling of infrastructure uncertainty
16. validation/AFA isolation

### Internal Service

Runtime:

- Python 3.12
- FastAPI
- Uvicorn
- Supabase Python client
- pypdf
- Pillow
- python-docx
- LibreOffice headless

Internal routes:

- `GET /healthz`
- `POST /v1/validate`

Validation requests contain only:

`file_id`

The service rereads all authoritative validation facts through the protected
Migration 47 validation-context RPC.

### Security Boundary

Application database access occurs only through:

- `get_registered_customer_file_validation_context(uuid)`
- `complete_registered_customer_file_validation(...)`

The validator does not directly query or mutate SwiftPress application tables.

The service-role key is isolated inside the trusted backend gateway and is not
browser-accessible.

The validation endpoint requires a server-only shared secret.

Secret comparison is constant-time.

FastAPI interactive documentation and OpenAPI endpoints are disabled.

No public or permanent signed customer-file URL is created.

### Source Integrity

The downloaded object size must equal the registered persisted file size before
terminal content validation is trusted.

A size mismatch remains Pending/retryable.

An unexpected zero-byte Storage response for a positively registered file is
therefore treated as integrity uncertainty rather than terminal customer
failure.

Trusted context requires positive registered `size_bytes`.

SHA-256 is calculated from the original private bytes after byte-count
integrity is established.

Trusted SHA and reliably established page-count information may also be stored
with Invalid terminal results.

### File Validation

PDF:

- actual format detected
- parser readability required
- positive page count required
- corruption handled
- encrypted/password-protected files rejected
- no text-extraction requirement

JPEG/PNG:

- decoder format checked
- verification performed
- image loaded
- positive dimensions required
- page count = 1

DOCX:

- valid OOXML/ZIP package required
- required OOXML structures verified
- encrypted package indicators rejected
- CRC checked
- decompressed-size protection applied
- python-docx parse required
- original file retained

### DOCX Preview

Valid DOCX files are converted to PDF using headless LibreOffice.

Preview path:

`validation-previews/registered/<submission_id>/<file_id>.pdf`

Bucket:

`order-files`

The path is deterministic and server-only.

The generated PDF is validated before terminal completion.

The original DOCX remains the production file and is not overwritten.

Safe retries may reuse an already-existing readable deterministic preview.

### LibreOffice Isolation

LibreOffice executes with:

- `shell = false`
- generated local source filename
- isolated temporary filesystem
- isolated profile
- bounded timeout
- explicit restricted child environment

The child process does not inherit:

- `SUPABASE_SERVICE_ROLE_KEY`
- `SWIFTPRESS_VALIDATOR_SHARED_SECRET`
- `SUPABASE_URL`

The temporary conversion tree is automatically cleaned.

### Failure Semantics

Conclusive customer/content failures become Invalid.

Infrastructure or integrity uncertainty remains Pending/retryable.

Pending conditions include:

- dependency/RPC availability failure
- Storage download failure
- source-size mismatch
- LibreOffice unavailable
- LibreOffice start/process error
- LibreOffice timeout
- nonzero LibreOffice exit
- preview Storage uncertainty
- unresolved terminal-completion uncertainty

A zero-exit conversion that conclusively does not produce the required output
may become Invalid.

### Tarpaulin

Tarpaulin requires exactly one printable design/page.

One-page PDF:

Valid

Multi-page PDF:

Invalid

Multi-page DOCX converted to a multi-page PDF:

Invalid

Trusted original SHA and reliable page count are retained on the multi-page
Invalid result.

Tarpaulin remains validation-only and receives no AFA rows.

### AFA Isolation

RC-FILE-VALIDATION-1 creates no:

- `file_analyses`
- `file_page_analyses`

Photo Print and Tarpaulin remain validation-only.

B&W Print, Colored Print, and Book Binding may proceed to future AFA work only
after successful validation.

### Architecture Correction 1

Post-implementation source review found four issues before Git closure:

1. LibreOffice inherited the validator process environment.
2. zero-byte handling preceded registered/downloaded size reconciliation.
3. Invalid completions discarded known SHA/page information.
4. nonzero LibreOffice exit was classified too aggressively as customer
   content failure.

All four were corrected before commit.

Correction files:

- `services/file-validator/app/docx_preview.py`
- `services/file-validator/app/models.py`
- `services/file-validator/app/validator.py`
- `services/file-validator/tests/test_validator.py`
- `services/file-validator/tests/test_gateway.py`

No repository file outside the approved 15-file package was changed.

### Verification

Docker rebuild:

PASS

Image:

`swiftpress-file-validator:qa`

Runtime user:

`validator`

Complete Python suite:

- tests: 55
- passed: 55
- failed: 0

Real LibreOffice:

- single-page DOCX — PASS
- readable generated PDF — PASS
- multi-page DOCX — PASS
- restricted secret-free child environment — PASS

Local integration Gate F:

- I1 unauthorized endpoint — PASS
- I2 valid Registered-Customer PDF — PASS
- I3 valid DOCX/private deterministic preview — PASS
- I4 corrupt PDF — PASS
- I5 password-protected PDF — PASS
- I6 JPEG — PASS
- I7 PNG — PASS
- I8 one-page Tarpaulin PDF — PASS
- I9 multi-page Tarpaulin PDF — PASS
- I10 multi-page Tarpaulin DOCX — PASS
- I11 retry/idempotency — PASS
- I12 controlled infrastructure failure remains Pending — PASS
- I13 AFA isolation — PASS

Gate F scenario result:

PASS

Gate F cleanup:

PASS

Temporary integration harness:

deleted after successful verification

Static/security verification:

PASS

`git diff --check`:

PASS

### Regression Evidence

Database behavior was not modified by RC-FILE-VALIDATION-1.

Existing verified database baseline remains:

- application tables: 40
- migrations: 47
- permanent database test files: 44
- passing assertions: 2,255
- Test 044: 52/52 PASS
- complete suite: 44 files / 2,255 assertions / 0 failures

Application regression evidence remains:

- TypeScript — PASS
- ESLint — PASS
- Next.js production build — PASS

### Git Verification

Implementation commit:

`af173bcac500a96ddab676ce3ca56826d0bddf11`

Implementation message:

`feat(validation): add trusted registered customer file validator`

Committed files:

exactly the 15 approved `services/file-validator/` files

Post-push synchronization:

Local:

`af173bcac500a96ddab676ce3ca56826d0bddf11`

Remote:

`af173bcac500a96ddab676ce3ca56826d0bddf11`

Ahead:

`0`

Behind:

`0`

Working tree:

clean

### Deployment State

RC-FILE-VALIDATION-1 performed no:

- remote Supabase operation
- remote database migration
- production deployment

The hosted Supabase project remains separately tracked from local Migration
41–47 development work.

### Registered-Customer File Workflow After RC-FILE-VALIDATION-1

Current implemented technical flow:

Private upload
→ protected registration
→ Pending
→ trusted server-side validation
→ Valid or Invalid

For DOCX:

Original private DOCX
→ structural validation
→ isolated LibreOffice conversion
→ private generated PDF preview
→ protected terminal completion

The database validation boundary introduced by Migration 47 now has a real
trusted processor behind it.

### Remaining Work

The processor itself is complete.

Still not implemented:

- automatic invocation from the customer upload workflow
- customer-facing automatic `Validating` transition
- customer-facing final Valid/Invalid state
- invalid-file replacement/removal workflow
- Automated File Analysis processor
- Automated Cost Computation
- pricing
- payment
- registered-order finalization

The intended customer-facing sequence remains:

Choose File
→ Uploading
→ Validating
→ Valid or Invalid

No manual customer Validate button is intended.

### Completion Decision

RC-FILE-VALIDATION-1 — Trusted Registered-Customer File Validation Processor is
complete.

It is:

- architecture-reviewed
- security-reviewed
- mechanically verified
- integration-verified
- committed
- pushed
- synchronized

No next package is pre-authorized.

The next implementation package requires a fresh independent Architecture
Review.

## RC-FILE-VALIDATION-INTEGRATION-1 — Automatic Validation Invocation and Customer Validation-State Integration

### Status

Completed, architecture-reviewed, manually QA-verified, committed, pushed, and
synchronized.

### Completion Date

August 13, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Implementation Commit

Commit:

`b447a946d20c3c80fe8eb75e71322791e1f2799f`

Message:

`feat: integrate automatic customer file validation`

Implementation size:

- 3 files changed
- 332 insertions
- 31 deletions

### Files

Modified:

- `app/order/draft/[submissionId]/registered-customer-file-upload.tsx`

Created:

- `app/order/draft/[submissionId]/validation-actions.ts`
- `lib/order/registered-customer-validator-client.ts`

### Purpose

RC-FILE-VALIDATION-INTEGRATION-1 connects the already protected
Registered-Customer upload-registration workflow to the separately implemented
trusted SwiftPress file-validator processor.

The package provides:

1. a server-only Next.js validator bridge
2. automatic validation invocation after successful protected registration or
   recovery
3. automatic retry of existing Pending files when the draft page is mounted
   again
4. customer-facing Validating, Valid, and Invalid states backed by authoritative
   protected database context

The package does not give the browser direct access to the validator.

### Runtime Flow

Approved runtime path:

Registered-Customer browser
→ protected Next.js upload flow
→ protected file registration/recovery
→ validation Server Action
→ protected Registered-Customer upload-context verification
→ server-only validator client
→ trusted validator processor
→ protected validation database RPCs
→ protected upload-context reread
→ customer validation-state display

Customer validation-state mapping:

- `pending` → `Validating`
- `valid` → `Valid`
- `invalid` → `Invalid`

### Automatic Retry Contract

Each Pending file receives at most one automatic validation attempt per mounted
file-upload component.

There is:

- no polling loop
- no manual Validate button
- no manual Retry button

A new page mount may make a new automatic attempt for a file that remains
Pending.

Terminal Valid or Invalid files are not unnecessarily revalidated by this
integration.

### Authorization and Security Boundary

The validation Server Action re-verifies the Registered Customer and protected
submission/file membership before invoking the validator.

The action does not trust a browser-supplied file identifier as sufficient
authorization.

The Next.js application does not use the Supabase service-role key for the
validator invocation.

Validator configuration is confined to the explicit server-only client:

`lib/order/registered-customer-validator-client.ts`

The client uses:

- `SWIFTPRESS_FILE_VALIDATOR_URL`
- `SWIFTPRESS_VALIDATOR_SHARED_SECRET`

and explicitly imports:

`server-only`

No validator configuration is exposed through `NEXT_PUBLIC_*`.

Static verification found no forbidden direct application-table access to:

- `order_files`
- `file_analyses`
- `file_page_analyses`

and no signed-URL creation in the six reviewed validation/dashboard paths.

### Real-File QA

#### Valid PDF

QA file:

`valid-one-page.pdf`

Result:

- fresh B&W Print order setup — PASS
- upload/registration — PASS
- automatic validation — PASS
- final state — `Valid`
- file appears exactly once — PASS
- manual validation controls — absent
- raw errors — absent
- browser direct validator request — absent
- validator secret browser exposure — absent

#### Valid DOCX

QA file:

`valid-document.docx`

Result:

- fresh B&W Print order setup — PASS
- upload/registration — PASS
- automatic validation — PASS
- final state — `Valid`
- file appears exactly once — PASS
- raw Python/LibreOffice errors — absent
- browser direct validator request — absent
- validator secret browser exposure — absent

#### Corrupt PDF

QA file:

`corrupt.pdf`

Result:

- fresh B&W Print order setup — PASS
- upload/registration — PASS
- final state — `Invalid`
- file remained listed — PASS
- file appears exactly once — PASS
- automatic deletion — NO
- raw pypdf/Python error exposure — NO
- stack-trace exposure — NO
- manual validation controls — absent

### Validator-Unavailable QA

The validator container was intentionally stopped before uploading the
known-good PDF.

Result:

- protected upload/registration — PASS
- file persisted exactly once — PASS
- customer state remained `Validating` — PASS
- file was not marked Invalid — PASS
- file was not automatically deleted — PASS
- raw infrastructure error exposed — NO
- browser direct validator request — NO
- Next.js production server remained alive — PASS

After restoring the validator and refreshing the same draft page once:

- existing Pending file automatically retried — PASS
- second upload required — NO
- final state — `Valid`
- duplicate created — NO

### Wrong-Shared-Secret QA

A validator container was intentionally started with a different temporary
shared secret while keeping the validator itself healthy.

Result:

- validator `/healthz` — PASS
- validator-to-Supabase connectivity — PASS
- protected upload/registration — PASS
- customer state remained `Validating` — PASS
- file was not marked Invalid — PASS
- file was not automatically deleted — PASS
- HTTP 401/authentication details exposed to webpage — NO
- validator secret exposed to browser — NO
- browser direct validator request — NO
- Next.js production server remained alive — PASS

After restoring the correct validator environment and refreshing the same draft
page once:

- existing Pending file automatically retried — PASS
- second upload required — NO
- final state — `Valid`
- duplicate created — NO

### Production Application Verification

Installed Next.js version:

`16.2.10`

Production build command:

`next build --webpack`

Result:

- optimized production compilation — PASS
- TypeScript — PASS
- page-data collection — PASS
- static page generation — PASS
- build trace collection — PASS
- exit code — 0

Production runtime:

`next start --port 3000`

Result:

- server ready — PASS
- `/login` HTTP status — 200
- fresh login — PASS
- refresh-token error — none
- local QA branch selection — PASS
- protected Dashboard — PASS
- production server remained running throughout validation QA — PASS
- memory-allocation error during production runtime QA — none

Earlier `next dev` Turbopack/Webpack memory-allocation failures were not
reproduced in the completed production build/runtime path and were treated as
local machine resource-pressure observations.

### Dashboard Regression Verification

The separately implemented dashboard visual-alignment package was exercised
during the same production runtime session.

Verified:

- `/dashboard` loads — PASS
- current branch display — PASS
- Upload New Order navigation — PASS
- Home navigation — PASS
- Change Branch navigation — PASS
- Orders placeholder does not invent navigation — PASS
- Notifications placeholder does not invent navigation — PASS
- Search placeholder does not invent behavior — PASS
- Service Pricing Guide visible — PASS
- reference-pricing disclaimer visible — PASS
- page scrolling/layout usable — PASS
- horizontal page overflow — NO
- raw errors — NO

Dashboard visual implementation commit:

`a2c13960f51facc6e8eede5f46a7537ed600253c`

Message:

`style: align registered customer dashboard`

This companion commit is visual-only and does not redefine functional or
security architecture.

### Local QA Fixture Note

After local Supabase startup/reset, `public.services` and
`public.public_service_catalog` contained zero rows.

For manual QA only, the five approved SwiftPress services were inserted
directly into the local database:

- `bw_print`
- `colored_print`
- `book_binding`
- `photo_print`
- `tarpaulin_printing`

This was temporary local test/reference data.

It:

- created no migration
- changed no repository file
- changed no approved service contract
- performed no remote database deployment

The local QA branch was likewise local-only QA data.

### Static Security Verification

Final static scan:

- client validator URL exposure — none
- client validator secret exposure — none
- client service-role reference — none
- Server Action validator-secret reference — none
- Server Action service-role reference — none
- validator client explicit `server-only` boundary — PASS
- server-only shared-secret environment reference — PASS
- server-only validator-URL environment reference — PASS
- forbidden direct protected-table references — none
- signed-URL creation — none
- public validator environment exposure — none

Result:

`PASS`

### Historical Registration-Response-Loss Harness

The previously used deterministic registration-response-loss harness was not
available during this manual verification session.

Recorded result:

`NOT RUN — prior deterministic harness unavailable; no replacement harness improvised.`

The package does not modify the established protected registration or staging
recovery architecture.

### Database Impact

No database migration was added.

No permanent pgTAP test was added.

No RLS policy was changed.

No Storage policy was changed.

No completed migration or permanent database test was modified.

Database baseline remains:

- 40 application tables
- 47 migrations
- 44 permanent database pgTAP test files
- 2,255 passing assertions
- 0 failures

No remote Supabase database deployment was performed.

### Git Closure

Before implementation closure:

- branch — `module-registered-customer`
- base HEAD —
  `9957d63fcfd7dbb8078b09e7f2cd07dc7ea36ff4`

RC-FILE-VALIDATION-INTEGRATION-1:

- implementation commit —
  `b447a946d20c3c80fe8eb75e71322791e1f2799f`
- commit message —
  `feat: integrate automatic customer file validation`
- implementation paths — exactly 3
- push — PASS
- post-push local/remote synchronization — 0 ahead / 0 behind

RC-DASHBOARD-UI-1:

- visual implementation commit —
  `a2c13960f51facc6e8eede5f46a7537ed600253c`
- commit message —
  `style: align registered customer dashboard`
- implementation paths — exactly 3
- push — PASS
- final local/remote synchronization — 0 ahead / 0 behind
- working tree after implementation closure — clean

### Completion Decision

`RC-FILE-VALIDATION-INTEGRATION-1`

is complete for its approved automatic-validation integration scope.

The completed package establishes secure automatic invocation and customer
validation-state integration for the existing protected Registered-Customer
upload workflow.

It does not complete:

- file replacement/removal workflows
- AFA processing
- authoritative pricing/final totals
- payment processing
- order finalization
- queue placement
- claiming/release
- inventory deduction
- remaining Registered-Customer workflow packages
- hosted Supabase migration deployment
- final UI/Design Fidelity Pass

The next dependency-safe Registered-Customer implementation package requires a
fresh architecture review.

## RC-AFA-AUTHZ-1 — Trusted Registered-Customer Automated File Analysis Security & Capability Boundary

### Status

Completed, architecture-reviewed, security-reviewed, mechanically verified,
committed, pushed, and synchronized.

### Completion Date

August 14, 2026

### Functional Module

Registered Customer

### Package Classification

High-risk database/security/backend-capability package.

This package remained one isolated slice because it introduced protected
database authority, RLS, SECURITY DEFINER functions, trusted backend capability,
and AFA lifecycle integrity.

### Implementation Model

SOL

### Verification Model

LUNA

Luna remained verification-only.

No source file was modified during Luna verification.

### Implementation Commit

Commit:

`e3931264a8aefb5bc171861d774f3a2ecd4162ac`

Message:

`feat(db): secure registered customer file analysis`

### Implementation Files

Created:

- `supabase/migrations/20260814033000_create_registered_customer_file_analysis_boundary.sql`
- `supabase/tests/database/045_registered_customer_file_analysis_boundary.test.sql`

Modified:

none.

No earlier migration was modified.

No earlier permanent test was modified.

### Migration 48

Migration:

`20260814033000_create_registered_customer_file_analysis_boundary.sql`

Migration 48 establishes the trusted database security and capability boundary
required for Registered-Customer Automated File Analysis.

Dedicated owner:

`swiftpress_file_analysis_owner`

The role is:

- `NOLOGIN`
- `NOINHERIT`
- `NOSUPERUSER`
- `NOCREATEDB`
- `NOCREATEROLE`
- `NOREPLICATION`
- `NOBYPASSRLS`

It does not retain persistent `CREATE` on schema `public`.

It does not retain unsafe inherited or settable role membership.

### Protected AFA Functions

Migration 48 creates exactly four protected RPCs:

1. `public.queue_registered_customer_file_analysis(uuid)`
2. `public.claim_registered_customer_file_analysis(uuid, text)`
3. `public.complete_registered_customer_file_analysis(uuid, integer, jsonb, jsonb)`
4. `public.fail_registered_customer_file_analysis(uuid, text, text)`

All four functions are:

- `SECURITY DEFINER`
- owned by `swiftpress_file_analysis_owner`
- configured with `search_path=pg_catalog`

Execution authority:

- `PUBLIC`: denied
- `anon`: denied
- `authenticated`: denied
- `service_role`: approved protected RPC execution

The service role receives no approved direct AFA-table mutation authority.

### AFA Service Eligibility

AFA applies only to:

- B&W Print — `bw_print`
- Colored Print — `colored_print`
- Book Binding — `book_binding`

AFA does not apply to:

- Photo Print — `photo_print`
- Tarpaulin Printing — `tarpaulin_printing`

No `not_required` AFA state was introduced.

The existing lifecycle remains:

- `queued`
- `processing`
- `completed`
- `failed`

Photo Print remains one top-level service code:

`photo_print`

Its two customer-orderable types remain:

1. Package
2. Loose Print

Neither Photo Print type enters AFA.

Photo Studio remains display-only.

Tarpaulin remains validation-only.

### Queue Boundary

The queue RPC accepts the authoritative file ID only.

The database derives the persisted service and verifies eligibility.

Required protected state includes:

- active Registered-Customer file
- Registered storage scope
- no finalized order association
- successful trusted validation
- positive trusted page count
- valid Registered-Customer submission ownership shape
- technical draft state
- branch already locked
- configuration not locked
- persisted AFA-enabled service

Compatible repeated queue requests are idempotent.

Completed and failed analysis rows are not silently reset.

### Processing Claim Boundary

The claim RPC performs:

`queued → processing`

A nonblank engine version is required.

The database records processing start state.

Only minimized trusted analysis context is returned.

Unnecessary customer identity, Auth metadata, payment, total, claim, and signed
URL information is excluded.

B&W and Colored processing may receive trusted active coverage-tier
configuration.

### Successful Completion Boundary

The completion RPC performs:

`processing → completed`

The reported total page count must match the trusted validated
`order_files.page_count`.

For B&W and Colored Print:

- page numbers must be exactly `1..N`
- duplicate pages are rejected
- missing pages are rejected
- extra pages are rejected
- coverage tiers must belong to the persisted service
- coverage tiers must be active
- tier snapshots are database-derived

For Book Binding:

- trusted file-level page count is retained
- B&W/Colored page classifications are not fabricated
- page-result input remains empty

Successful page persistence and file-level completion are atomic.

### Failure Boundary

The failure RPC performs:

`processing → failed`

Safe nonblank failure information is required.

Failure does not create fabricated page classifications.

Future AFA processor implementation must distinguish genuine analysis failure
from temporary infrastructure unavailability.

### RLS Boundary

Migration 48 enables RLS on:

- `public.file_analyses`
- `public.file_page_analyses`

RLS is not forced.

Current RLS-enabled SwiftPress application tables are:

1. `public.order_submissions`
2. `public.order_files`
3. `public.file_analyses`
4. `public.file_page_analyses`

Migration 48 adds narrowly scoped AFA-owner policies while preserving existing
Registered-Customer and validation policies.

The current table count must not be treated as a permanent maximum.

### Pricing and Commercial Separation

RC-AFA-AUTHZ-1 performs no Automated Cost Computation.

It does not create or mutate authoritative:

- submission cost items
- final totals
- payments
- finalized orders
- production queue entries
- inventory deductions

AFA supplies trusted file-analysis characteristics only.

Automated Cost Computation remains separate future work.

### Permanent Test 045

Permanent test:

`045_registered_customer_file_analysis_boundary.test.sql`

Assertions:

`58`

Result:

`58 of 58 PASS`

Test 045 verifies:

- dedicated AFA owner
- restrictive owner attributes
- exact RPC identities
- SECURITY DEFINER configuration
- safe search path
- service-role execution
- browser-facing execution denial
- absence of direct service-role AFA mutation
- AFA-table RLS
- narrow owner policies
- preserved existing RLS
- B&W AFA admission
- Colored Print AFA admission
- Book Binding AFA admission
- idempotent queue behavior
- Photo Print AFA rejection
- Tarpaulin AFA rejection
- invalid workflow-state rejection
- queued-to-processing lifecycle
- engine-version handling
- B&W page completion
- Colored page completion
- Book Binding completion without page classifications
- trusted page-count reconciliation
- duplicate/missing/extra page rejection
- cross-service coverage-tier rejection
- inactive coverage-tier rejection
- database-derived tier snapshots
- failed-analysis behavior
- absence of pricing/order/payment/queue side effects

### Verification Evidence

Docker access:

PASS after the human approved only the narrowly scoped local Docker Desktop
Linux-engine permission required by Codex.

Unrestricted Codex Full Access was not used.

Local database reset:

PASS.

Applied migrations:

`48`

Database lint:

PASS.

Permanent Test 045:

`58 of 58 PASS`

Focused permanent regressions:

PASS.

Complete permanent database suite:

`45 files / 2,313 assertions / 0 failures`

Final `git diff --check`:

PASS.

Source modifications by Luna:

none.

Staged files during verification:

none.

Remote Supabase operations:

none.

### Codex Local Docker/Supabase Rule

When Codex cannot execute an approved local Docker/Supabase command because its
sandbox cannot access the Docker Desktop Linux-engine named pipe:

1. request only a one-time narrowly scoped permission for the exact blocked
   local command/resource
2. wait for human approval
3. rerun the exact command unchanged

Do not request unrestricted Full Access.

Set:

`SUPABASE_TELEMETRY_DISABLED=1`

for local Supabase commands.

Do not interpret a command-runner timeout alone as a failed database reset.

Do not launch a second reset while the first may still be running.

### Whole-System Durability Rule

Effective August 14, 2026, every SwiftPress package, migration, permanent test,
fixture, code change, correction, and proposed solution must be evaluated
against the complete SwiftPress system lifecycle.

A solution must not merely work at the stage in which it is first implemented.

It must remain compatible with known future states including:

- later modules
- later seed/configuration data
- future migrations
- clean-environment rebuilds
- new Supabase projects
- staging
- production
- backup/recovery
- later security boundaries
- later pricing/configuration work
- future workflow states
- permanent regression tests
- long-term maintenance

Temporary development assumptions must not silently become permanent system
contracts.

Permanent tests must remain durable across later approved system states unless
the tested state is explicitly permanent.

If later system work exposes a defect in an old test fixture, Architecture must
first distinguish a real production regression from a fixture-durability
problem.

Any approved permanent-test maintenance must be separately bounded and must
preserve the original behavioral/security contract.

### Persistent Service-Catalog Seed Investigation

The attempted package:

`RC-SERVICE-SEED-1 — Persistent Core Service Catalog Seed Foundation`

was never committed.

Its migration and test were removed after verification exposed a
duplicate-primary-key failure in Permanent Test 031.

The repository was restored successfully before RC-AFA-AUTHZ-1 began.

Architecture subsequently reviewed:

- the original `public.services` migration
- Migration 34 `validate_service_contract()`
- Test 002
- Test 031
- physical-schema seed requirements
- permanent-test durability rules

The investigation established:

1. persistent service initialization remains part of the intended architecture
2. Migration 34 remains valid
3. Test 031's business assertions remain valid
4. the incompatibility is confined to Test 031's successful five-service fixture
5. that fixture assumes the five service primary keys are absent
6. the fixture was written before persistent service initialization existed
7. the fixture deliberately uses legal configurable values such as:
   - Colored Print `maximum_files = 12`
   - Book Binding `maximum_files = 8`

Using:

`ON CONFLICT DO NOTHING`

is not approved because it could allow canonical seed values to remain and
would weaken Test 031's proof that those alternative values are legal.

### Approved Test 031 Maintenance Direction

The next approved maintenance package is:

`DBTEST-SERVICE-SEED-COMPAT-1 — Permanent Test 031 Seed-Compatibility Correction`

Implementation model:

TERRA.

Verification model:

LUNA.

The maintenance package is authorized to modify only:

`supabase/tests/database/031_service_contract_and_tarpaulin_size_validation.test.sql`

The successful five-service fixture will become:

`ON CONFLICT (code) DO UPDATE`

using only the fields the fixture already controls.

The correction must preserve:

- all 41 assertions
- all assertion descriptions
- all SQLSTATE expectations
- all invalid service-contract scenarios
- Colored Print `maximum_files = 12`
- Book Binding `maximum_files = 8`
- Migration 34 unchanged
- all production database behavior unchanged

Verification must prove both:

Current repository state:

Test 031
→ 41/41 PASS

Complete permanent suite
→ PASS

and:

Simulated future pre-seeded state:

five canonical services already present
→ Test 002 PASS
→ Test 031 41/41 PASS
→ complete permanent suite PASS

If another permanent test proves incompatible with persistent service rows,
the task must stop and return to Architecture.

It must not silently expand the authorized test-maintenance scope.

### Remaining Work

RC-AFA-AUTHZ-1 creates the trusted AFA database doorway.

It does not implement the actual AFA processor.

Still pending includes:

- Test 031 seed-compatibility maintenance
- persistent service-catalog initialization
- actual trusted AFA backend processor
- automatic AFA invocation/integration
- Automated Cost Computation
- remaining Registered-Customer configuration flow
- payment
- final order creation
- production queueing
- downstream customer tracking/claim workflow
- remaining modules
- final UI/Design Fidelity Pass
- final production deployment/configuration

The next package after this documentation closure is:

`DBTEST-SERVICE-SEED-COMPAT-1 — Permanent Test 031 Seed-Compatibility Correction`

## DBTEST-SERVICE-SEED-COMPAT-2 — Cross-Test Persistent-Service Fixture Durability Correction

### Status

Completed, architecture-reviewed, mechanically verified across current and
future system states, committed, pushed, and synchronized.

### Completion Date

August 14, 2026

### Package Classification

Permanent database-test durability maintenance.

No production database behavior was changed.

No database migration was created or modified.

No application source was modified.

No RLS, authorization, SECURITY DEFINER, privilege, trigger, service-contract,
backend-processing, or customer-workflow implementation was changed.

### Maintenance Commit

Commit:

`0212903edabfe53736b5c88bca2086b18846ec5f`

Message:

`test(db): make service fixtures seed-compatible`

### Prior Repository Checkpoint

The maintenance work began from the synchronized post-RC-AFA documentation
checkpoint:

`45fa511c853abf2fdd90692a3a939cd2913dff4a`

The preceding AFA implementation commit was:

`e3931264a8aefb5bc171861d774f3a2ecd4162ac`

### Modified Files

Exactly three permanent database tests were modified:

- `supabase/tests/database/031_service_contract_and_tarpaulin_size_validation.test.sql`
- `supabase/tests/database/038_registered_customer_draft_submission_security.test.sql`
- `supabase/tests/database/039_registered_customer_pre_upload_branch_reassignment.test.sql`

No other source file changed.

### Reason for Maintenance

The earlier uncommitted persistent-service seed experiment established the
canonical five approved service rows before the permanent test suite ran.

That future-state simulation exposed legacy fixture assumptions in permanent
tests that had originally been written while `public.services` was intentionally
unseeded.

These were not production service-contract defects.

They were durability defects in test prerequisites.

Under the SwiftPress Whole-System Durability and Forward-Compatibility Rule, it
was not sufficient to make the tests pass only in the current unseeded state.

The test fixtures had to remain valid in the known future architecture where
the canonical service records already exist.

### Test 031 Correction

Test 031 continues to contain:

`41`

assertions.

Its successful five-service operational-contract fixture now uses:

```sql
ON CONFLICT (code)
DO UPDATE SET
  maximum_files = EXCLUDED.maximum_files

## DBTEST-SERVICE-SEED-COMPAT-2 — Cross-Test Persistent-Service Fixture Durability Correction

### Status

Completed, architecture-reviewed, mechanically verified across current and
known future system states, committed, pushed, and synchronized.

### Completion Date

August 14, 2026

### Package Classification

Permanent database-test durability maintenance.

This package changed no production database behavior.

It created no migration.

It modified no application source.

It changed no RLS policy, production privilege, SECURITY DEFINER function,
trigger, service contract, backend-processing path, or customer workflow.

### Maintenance Commit

Commit:

`0212903edabfe53736b5c88bca2086b18846ec5f`

Commit message:

`test(db): make service fixtures seed-compatible`

### Starting Repository Checkpoint

The maintenance package began from:

`45fa511c853abf2fdd90692a3a939cd2913dff4a`

The preceding RC-AFA-AUTHZ-1 implementation commit was:

`e3931264a8aefb5bc171861d774f3a2ecd4162ac`

### Modified Files

Exactly three permanent database tests were modified:

- `supabase/tests/database/031_service_contract_and_tarpaulin_size_validation.test.sql`
- `supabase/tests/database/038_registered_customer_draft_submission_security.test.sql`
- `supabase/tests/database/039_registered_customer_pre_upload_branch_reassignment.test.sql`

No other source file was modified.

### Architecture Finding

The earlier uncommitted persistent-service initialization experiment exposed
duplicate-primary-key failures in permanent tests that had originally been
written while `public.services` was intentionally unseeded.

Architecture determined that:

- persistent initialization of the canonical five services remains valid and
  required architecture
- Migration 34 `validate_service_contract()` remains valid
- the business and security assertions in Tests 031, 038, and 039 remain valid
- the problem was limited to test fixtures that assumed the relevant service
  primary keys did not yet exist
- permanent tests must remain valid when the known future persistent-service
  state is introduced

The correction was therefore implemented as a bounded permanent-test
durability package rather than as a production database correction.

### Test 031 Durability Correction

Permanent Test 031 retains exactly:

`41`

assertions.

The successful five-service operational-contract fixture now uses:

```sql
ON CONFLICT (code)
DO UPDATE SET
  maximum_files = EXCLUDED.maximum_files
```

Only `maximum_files` is changed on conflict.

The fixture preserves the intentional values:

- `bw_print.maximum_files = 10`
- `colored_print.maximum_files = 12`
- `book_binding.maximum_files = 8`
- `photo_print.maximum_files = 10`
- `tarpaulin_printing.maximum_files = 1`

Colored Print `12` and Book Binding `8` remain deliberate test values proving
that Migration 34 does not freeze standard-service maximum-file configuration.

`ON CONFLICT DO NOTHING` is not used because future canonical seed values could
otherwise remain unchanged and allow Test 031 to pass without exercising those
legal alternative configurations.

No Test 031 assertion was added, removed, renamed, reordered, or weakened.

Migration 34 remains unchanged.

### Test 038 Durability Correction

Permanent Test 038 retains exactly:

`51`

assertions.

Its transaction-contained service prerequisite fixture now uses:

```sql
ON CONFLICT (code)
DO UPDATE SET
  is_active = EXCLUDED.is_active,
  allows_registered_orders = EXCLUDED.allows_registered_orders
```

Only the two service-state fields required by Test 038 are changed.

The fixture continues to establish:

- active and Registered-eligible B&W Print
- inactive Photo Print
- Registered-ineligible Book Binding

These states are required so the protected Registered-Customer draft creator
continues to prove rejection of:

- inactive services
- services that do not permit Registered-Customer ordering

No authorization, identity, ownership, RLS, privilege, SECURITY DEFINER, or
workflow assertion was weakened.

### Test 039 Durability Correction

Permanent Test 039 retains exactly:

`45`

assertions.

Its B&W Print prerequisite fixture now uses:

```sql
ON CONFLICT (code)
DO UPDATE SET
  is_active = EXCLUDED.is_active,
  allows_registered_orders = EXCLUDED.allows_registered_orders
```

Only the service state needed by the prerequisite is changed.

The protected pre-upload branch reassignment test continues to preserve its
existing:

- ownership rules
- lifecycle restrictions
- RLS behavior
- least-privilege contract
- SECURITY DEFINER contract
- branch-lock behavior
- configuration-lock behavior

### Verification Strategy

Acceptance required successful verification against three distinct SwiftPress
lifecycle states.

Current-state success alone was not sufficient.

### Phase A — Current Repository-Defined State

Local Supabase reset:

PASS through all 48 migrations.

Storage bucket:

recreated successfully.

Database lint:

PASS.

Permanent Test 002:

`65 of 65 PASS`

Permanent Test 031:

`41 of 41 PASS`

Permanent Test 038:

`51 of 51 PASS`

Permanent Test 039:

`45 of 45 PASS`

Complete permanent database suite:

`45 files / 2,313 assertions / 0 failures`

This proves that the durability corrections preserve the current
repository-defined SwiftPress state.

### Phase B — Future Pre-Seeded State

A temporary local future-state fixture established exactly the canonical five
services before the permanent regression suite ran:

- `bw_print`
- `colored_print`
- `book_binding`
- `photo_print`
- `tarpaulin_printing`

Exactly five canonical service rows were established.

The simulation did not create:

- `scanned_document`
- `photo_studio`
- `photo_print_package`
- `photo_print_loose`

Photo Print remained one top-level service:

`photo_print`

Package and Loose Print remained internal Photo Print configuration types.

With all five canonical service records already present:

Permanent Test 002:

`65 of 65 PASS`

Permanent Test 031:

`41 of 41 PASS`

Permanent Test 038:

`51 of 51 PASS`

Permanent Test 039:

`45 of 45 PASS`

Complete permanent database suite:

`45 files / 2,313 assertions / 0 failures`

This proves that the complete current permanent database regression suite is
compatible with the known future SwiftPress state where the five canonical
service rows already persist.

### Phase C — Restored Current State

A final local database reset removed the temporary future-state service fixture
and restored the state defined by the committed repository.

Final reset:

PASS.

Database lint:

PASS.

Permanent Test 031:

`41 of 41 PASS`

Permanent Test 038:

`51 of 51 PASS`

Permanent Test 039:

`45 of 45 PASS`

Final `git diff --check`:

PASS.

Exactly the three authorized permanent tests remained modified before Git
closure.

Nothing was staged during Luna verification.

No untracked implementation file remained.

Luna modified no source.

No remote Supabase operation occurred.

### Infrastructure Observation

An earlier interrupted Phase B attempt encountered a Docker HTTP 502 during
local container restart.

The local `order-files` Storage bucket was then observed missing.

This was classified as a local infrastructure/reset-completion issue rather
than a service-seed, database, Storage-authorization, or application defect.

A subsequent clean reset recreated the bucket successfully.

The complete permanent database suite then passed.

No source correction was required for the incident.

### RLS Advisory

Local Supabase inspection reported the existing advisory that RLS is disabled
on 36 application tables.

No remediation was performed as part of this maintenance package.

At this checkpoint, RLS is intentionally enabled on:

- `public.order_submissions`
- `public.order_files`
- `public.file_analyses`
- `public.file_page_analyses`

The generic local advisory does not authorize blanket RLS enablement on the
remaining application tables.

Future RLS expansion requires separately approved architecture and security
work.

The current count of four RLS-enabled application tables is observational and
is not a permanent system-wide maximum.

### Git Closure

Before maintenance staging:

- branch:
  `module-registered-customer`
- local HEAD:
  `45fa511c853abf2fdd90692a3a939cd2913dff4a`
- remote HEAD:
  `45fa511c853abf2fdd90692a3a939cd2913dff4a`
- ahead:
  `0`
- behind:
  `0`
- staged files:
  none
- untracked files:
  none

Approved implementation diff:

- Test 031:
  4 insertions / 1 deletion
- Test 038:
  5 insertions / 1 deletion
- Test 039:
  5 insertions / 1 deletion
- total:
  14 insertions / 3 deletions

Exactly the three approved paths were explicitly staged.

Staged `git diff --check`:

PASS.

Maintenance commit:

`0212903edabfe53736b5c88bca2086b18846ec5f`

Commit message:

`test(db): make service fixtures seed-compatible`

Push:

PASS.

Final local HEAD:

`0212903edabfe53736b5c88bca2086b18846ec5f`

Final remote HEAD:

`0212903edabfe53736b5c88bca2086b18846ec5f`

Ahead:

`0`

Behind:

`0`

Final working-tree entries:

`0`

Git synchronization:

PASS.

### Architecture Result

`DBTEST-SERVICE-SEED-COMPAT-2` is complete.

The permanent-test durability prerequisite that previously blocked repeatable
persistent service initialization is now resolved.

The complete current permanent database suite has been proven in both:

1. the current repository-defined service state
2. the known future state where all five canonical service rows already persist

The correction therefore solves the lifecycle compatibility problem rather
than merely making the current development state pass.

### Whole-System Durability Result

This maintenance package is a concrete application of the SwiftPress
Whole-System Durability and Forward-Compatibility Rule.

The original fixtures were valid when they were created because
`public.services` was intentionally unseeded at that development stage.

That temporary condition was not a permanent system contract.

The corrected tests no longer depend on that temporary state.

Future SwiftPress migrations, permanent tests, fixtures, application changes,
backend changes, security changes, and corrections must continue to be reviewed
against known downstream system states rather than only the stage where they
are introduced.

### Persistent Service Initialization Status

Persistent initialization of the five canonical services is still not
implemented.

However, the permanent regression-suite compatibility prerequisite is now
satisfied.

The project has proven:

1. the current repository-defined database state passes the full suite
2. the future canonical five-service state passes the full suite
3. the repository-defined local state can be restored cleanly afterward

The previously rejected RC-SERVICE-SEED-1 package must not simply be reused.

Persistent service initialization requires a fresh independent Architecture
review against the latest synchronized repository state.

No persistent-service implementation is authorized solely by this
documentation entry.

## RC-SERVICE-INIT-1 — Persistent Canonical Core Service Catalog Initialization

### Status

Completed, architecture-reviewed, mechanically verified, committed, pushed,
and synchronized.

### Completion Date

August 14, 2026

### Functional Context

Registered Customer shared service-configuration prerequisite.

### Implementation Commit

`7ec9e676710ad7743ebfdaac0207765ed08b2925`

Commit message:

`feat(db): initialize core service catalog`

### Starting Checkpoint

`366f855d5cd079945515373f727377fd3ac2643c`

### Implementation Files

Migration 49:

`supabase/migrations/20260814153000_seed_core_service_catalog.sql`

Permanent Test 046:

`supabase/tests/database/046_core_service_catalog_seed.test.sql`

Implementation size:

- 2 files
- 361 insertions
- 0 deletions

### Purpose

RC-SERVICE-INIT-1 makes the canonical SwiftPress service catalog reproducible
through committed database migration history.

Before this package, clean database reconstruction created the service schema
but did not persistently establish the five required service rows.

Temporary manual service fixtures were previously required during local QA.

That is no longer required for the core service catalog.

### Canonical Service Set

Migration 49 initializes exactly:

- `bw_print`
- `colored_print`
- `book_binding`
- `photo_print`
- `tarpaulin_printing`

No additional top-level service is created.

The migration does not create:

- Scanned Document
- Photo Studio
- Photo Print Package as a service
- Photo Print Loose Print as a service

Photo Print remains one top-level service:

`photo_print`

Its Package and Loose Print types remain internal configuration under the
existing Photo Print architecture.

### Service Contracts

B&W Print, Colored Print, and Book Binding initialize with:

- Registered ordering enabled
- Walk-in ordering enabled
- AFA required
- standard queue lane
- queue-based estimate mode
- initial maximum files of 10

Photo Print initializes with:

- Registered ordering enabled
- Walk-in ordering enabled
- AFA disabled
- standard queue lane
- queue-based estimate mode
- initial maximum files of 10

Tarpaulin Printing initializes with:

- Registered ordering enabled
- Walk-in ordering disabled
- AFA disabled
- maximum files of 1
- Tarpaulin queue lane
- production-window estimate mode

The existing Migration 34 service validator remains authoritative.

Migration 49 does not disable or bypass that validator.

### Idempotent Initialization

Migration 49 uses:

`ON CONFLICT (code) DO NOTHING`

Existing rows therefore remain authoritative when a canonical service code
already exists.

The initialization does not use `DO UPDATE`.

This prevents migration replay from overwriting later legitimate service
configuration.

### Phase A — Normal Clean Rebuild

Verification results:

- `SUPABASE_TELEMETRY_DISABLED=1`:
  set
- local reset:
  PASS
- Migration 49:
  applied successfully
- database lint:
  PASS
- focused permanent tests:
  PASS
- Permanent Test 046:
  `16 of 16 PASS`
- complete suite:
  `46 files / 2,329 assertions / 0 failures`

### Phase B — Existing Configuration Preservation

A local temporary configuration changed:

- `photo_print.is_active = false`
- `photo_print.maximum_files = 7`

The exact Migration 49 SQL was replayed through local PostgreSQL without
creating another migration-history record.

Replay result:

`INSERT 0 0`

The existing configuration remained:

- inactive Photo Print
- maximum files remained 7

All other canonical service rows remained present.

This verifies that the initialization migration does not silently replace
existing runtime configuration.

### Phase C — Repository-State Restoration

A final clean reset restored the committed repository-defined state.

Results:

- reset:
  PASS
- migrations:
  49
- Test 046:
  `16 of 16 PASS`
- database lint:
  PASS
- `git diff --check`:
  PASS
- exact implementation boundary:
  PASS
- tracked source modifications:
  none before Git closure
- Luna source modifications:
  none
- remote Supabase operation:
  none

### Permanent Test 046

Permanent Test 046 contains:

`16`

assertions.

It verifies:

- exactly five persistent services
- exact canonical service-code set
- canonical initial operational configuration
- expected maximum-file-size default
- Scanned Document absence
- Photo Studio absence
- exact AFA service family
- exact non-AFA service family
- Tarpaulin Registered-only contract
- public-safe catalog population
- exact public-safe catalog service set
- continued browser direct-table lockdown
- continued approved public-safe service-catalog read access
- absence of browser service-catalog mutation authority

### Security Boundary

RC-SERVICE-INIT-1 creates no:

- RLS policy
- RLS enablement
- privilege grant
- privilege revoke
- role
- protected function
- trigger
- view
- application API
- backend worker

Migration 37 browser-facing base-table lockdown remains preserved.

Browser service discovery continues through:

`public.public_service_catalog`

Direct browser access to:

`public.services`

remains denied.

### Database Baseline

After RC-SERVICE-INIT-1:

- application tables:
  `40 of 40`
- migrations:
  `49`
- permanent database tests:
  `46`
- passing assertions:
  `2,329`
- failures:
  `0`

### Git Closure

Implementation commit:

`7ec9e676710ad7743ebfdaac0207765ed08b2925`

Local HEAD:

`7ec9e676710ad7743ebfdaac0207765ed08b2925`

Remote HEAD:

`7ec9e676710ad7743ebfdaac0207765ed08b2925`

Ahead:

`0`

Behind:

`0`

Working-tree entries:

`0`

Git synchronization:

PASS.

### Completion Decision

RC-SERVICE-INIT-1 is complete.

The canonical five-service catalog is now reproducibly established during
clean database reconstruction.

The earlier persistent-service initialization blocker is closed.

Detailed pricing, service-option configuration, Automated File Analysis
processing, Automated Cost Computation, payment, final-order creation, and
remaining Registered-Customer workflow work remain separate
architecture-reviewed packages.

The next implementation package requires a fresh independent Architecture
review.

## RC-AFA-STATE-AUTHZ-1 — Trusted Registered-Customer AFA State Read & Processor Recovery Boundary

### Status

Completed, architecture-reviewed, mechanically verified, committed, pushed,
and synchronized.

### Completion Date

August 14, 2026

### Package Classification

High-risk database/security capability boundary.

### Model Routing

Implementation:

Sol.

Mechanical verification:

Luna.

### Implementation Commit

`635fc9d5eebb72458d65009f9e5fffb1ca758839`

Commit message:

`feat(db): add file analysis recovery state read`

### Starting Checkpoint

`f3b3d7bfbb69700fa950c445e7454028c11a6027`

### Implementation Files

Migration 50:

`supabase/migrations/20260814162000_create_registered_customer_file_analysis_state_read.sql`

Permanent Test 047:

`supabase/tests/database/047_registered_customer_file_analysis_state_read.test.sql`

Git implementation size:

- 2 files
- 727 insertions
- 0 deletions

### Purpose

The previously completed Registered-Customer AFA boundary supported:

- queue
- claim
- complete
- fail

Those lifecycle operations deliberately prevent terminal completed or failed
analyses from simply being reclaimed.

RC-AFA-STATE-AUTHZ-1 adds the missing non-mutating recovery read required by
future trusted AFA backend processing.

This allows trusted infrastructure to inspect the persisted state of one
eligible analysis after an ambiguous network or process result without
granting broad direct AFA-table access.

### New Trusted Function

The package adds:

`public.get_registered_customer_file_analysis_state(uuid)`

Return type:

`jsonb`

Volatility:

`STABLE`

Security:

`SECURITY DEFINER`

Owner:

`swiftpress_file_analysis_owner`

Search path:

`pg_catalog`

Execution:

`service_role` only.

Execution remains denied to:

- `PUBLIC`
- `anon`
- `authenticated`

### Least-Privilege Result

The package does not grant `service_role` direct SELECT on:

- `public.file_analyses`
- `public.file_page_analyses`

The protected AFA owner remains:

- `NOLOGIN`
- `NOINHERIT`
- `NOSUPERUSER`
- `NOCREATEDB`
- `NOCREATEROLE`
- `NOREPLICATION`
- `NOBYPASSRLS`

It retains no persistent `CREATE` privilege on the public schema and no unsafe
role membership.

### Recovery Eligibility

The function remains aligned with the existing trusted Registered-Customer AFA
pre-order workflow.

Eligible services remain:

- `bw_print`
- `colored_print`
- `book_binding`

Photo Print remains outside AFA.

Tarpaulin remains outside AFA.

The protected read requires the applicable workflow context to remain valid,
including:

- valid Registered file state
- positive trusted page count
- no logical deletion
- no attached final order
- Registered submission ownership shape
- technical draft/pre-order lifecycle
- branch locked
- configuration unlocked
- AFA-supported service
- service currently requiring AFA

Unknown or unavailable analyses fail closed.

### Minimized Recovery Contract

The function returns only the persisted state needed for trusted processor
recovery.

Verified information includes:

- analysis identity
- file identity
- service code
- lifecycle status
- engine version
- trusted validation page count
- analysis total pages
- persisted summary
- safe error state
- processing start state
- completion state
- persisted page-result count

It does not expose:

- customer PII
- profile data
- Auth metadata
- payment information
- pricing
- final totals
- claim credentials
- signed URLs
- private Storage bucket/path data

### Non-Mutation Contract

The state read is observational only.

It does not:

- queue
- claim
- complete
- fail
- reset
- change lifecycle state
- alter engine information
- create timestamps
- create page-analysis rows
- update page-analysis rows
- modify order files
- modify submissions

Completed and failed state remain recoverable without weakening existing claim
semantics.

### Permanent Test 047

Permanent Test 047 contains:

`25`

assertions.

It verifies:

- exact state-read function existence
- no unintended overload
- `jsonb` return type
- `STABLE` volatility
- `SECURITY DEFINER`
- dedicated AFA owner
- safe search path
- service-role-only execution
- denied browser execution
- denied direct service-role AFA-table SELECT
- restricted protected-owner state
- fail-closed input behavior
- minimized response contract
- queued recovery
- processing recovery
- completed recovery
- failed recovery
- Book Binding zero page-classification rows
- B&W inspection without classification configuration
- configuration-locked rejection
- lifecycle non-mutation
- absence of page-row creation
- continued existence of the four trusted AFA mutation RPCs

### Mechanical Verification

Local Supabase reset:

PASS through 50 migrations.

Database lint:

PASS.

Permanent Test 045:

`58 of 58 PASS`

Permanent Test 046:

`16 of 16 PASS`

Permanent Test 047:

`25 of 25 PASS`

Complete permanent database suite:

`47 files / 2,354 assertions / 0 failures`

### Live Catalog and ACL Verification

Verified:

- function exists exactly once
- return type is `jsonb`
- volatility is `STABLE`
- `SECURITY DEFINER` is enabled
- owner is `swiftpress_file_analysis_owner`
- `search_path=pg_catalog`
- `service_role` EXECUTE is allowed
- `PUBLIC` EXECUTE is denied
- `anon` EXECUTE is denied
- `authenticated` EXECUTE is denied
- direct `service_role` SELECT on both AFA tables remains denied
- AFA RLS remains enabled
- no state-read policy was introduced
- dedicated owner remains restricted
- all four existing AFA mutation RPCs remain present and executable

### Current RLS Observation

Four public application tables currently have RLS enabled:

- `public.order_submissions`
- `public.order_files`
- `public.file_analyses`
- `public.file_page_analyses`

This is an observational checkpoint only.

It is not a permanent maximum and does not authorize blanket RLS enablement or
disablement elsewhere.

### Current Database Baseline

After RC-AFA-STATE-AUTHZ-1:

- application tables:
  `40`
- migrations:
  `50`
- permanent database tests:
  `47`
- passing assertions:
  `2,354`
- failures:
  `0`

### Git Closure

Implementation commit:

`635fc9d5eebb72458d65009f9e5fffb1ca758839`

Local HEAD:

`635fc9d5eebb72458d65009f9e5fffb1ca758839`

Remote HEAD:

`635fc9d5eebb72458d65009f9e5fffb1ca758839`

Ahead:

`0`

Behind:

`0`

Working-tree entries:

`0`

Git synchronization:

PASS.

### Completion Decision

RC-AFA-STATE-AUTHZ-1 is complete.

SwiftPress now has a protected trusted-backend recovery read for the
Registered-Customer AFA lifecycle without broadening service-role table access
or weakening AFA lifecycle integrity.

This package does not implement:

- the actual AFA processor
- B&W page classification
- Colored Print page classification
- coverage-tier initialization
- pricing
- Automated Cost Computation
- payment
- final-order creation

Those remain separately architecture-reviewed work.

The next implementation package requires a fresh independent Architecture
review.

## RC-AFA-BOOK-BINDING-1 — Trusted Book Binding Automated File Analysis Processor

### Status

Completed, architecture-reviewed, security-reviewed, mechanically verified,
committed, pushed, and synchronized.

### Completion Date

August 14, 2026

### Functional Module

Registered Customer

### Package

`RC-AFA-BOOK-BINDING-1 — Trusted Book Binding Automated File Analysis Processor`

### Completed Slice

`RC-AFA-BOOK-BINDING-1A — Book Binding Queue, Claim, Recovery, and Trusted Page-Count Completion`

### Branch

`module-registered-customer`

### Implementation Commit

`cd25ba4c8e64f7935671dfe21a37db3d291bc893`

Implementation message:

`feat(afa): add trusted book binding analyzer`

### Implementation Boundary

Created:

`services/file-analyzer/`

Implementation files:

`19`

Existing tracked implementation files modified:

`0`

Database migrations added:

`0`

Permanent pgTAP files added:

`0`

Database baseline remains:

- application tables: 40
- migrations: 50
- permanent database tests: 47
- passing assertions: 2,354
- failures: 0

### Trusted Analyzer Architecture

The package implements the first executable trusted Automated File Analysis
backend.

Technology:

- Python 3.12
- FastAPI
- Uvicorn
- Supabase Python client
- Pydantic
- Pydantic Settings
- pytest

Internal routes:

- `GET /healthz`
- `POST /v1/analyze`

The analysis request accepts only:

`file_id`

The caller does not authoritatively control:

- service
- page count
- engine version
- analysis lifecycle
- coverage classification
- Storage path
- pricing
- payment
- final-order state

### Trusted Database Path

The analyzer uses only the existing protected AFA RPC capability:

1. `queue_registered_customer_file_analysis`
2. `get_registered_customer_file_analysis_state`
3. `claim_registered_customer_file_analysis`
4. `complete_registered_customer_file_analysis`
5. `fail_registered_customer_file_analysis`

No direct application-table AFA access was introduced.

### Book Binding Processing

Book Binding is the first implemented AFA service-specific processor.

The processor consumes the trusted validated page count from the protected
claim context.

Completion persists:

`total_pages = trusted validated page count`

with:

`page_results = []`

The Book Binding processor performs no page-level coverage classification.

It does not re-download the private document merely to calculate page count
again.

### Retry and Recovery

Completed analyses are idempotently recognized without reclaim or rewrite.

Failed analyses are not silently reset.

Processing owned by another engine version is not stolen.

Ambiguous claim/completion outcomes are reconciled through the protected
persisted-state RPC.

Temporary infrastructure failure remains retryable and is not converted into a
false terminal AFA failure.

### AFA Service Isolation

Implemented processor:

- Book Binding — `book_binding`

Recognized but deliberately not yet implemented:

- B&W Print — `bw_print`
- Colored Print — `colored_print`

The Book Binding processor does not claim, classify, complete, or falsely fail
B&W or Colored work.

Non-AFA services remain:

- Photo Print — `photo_print`
- Tarpaulin Printing — `tarpaulin_printing`

They do not receive AFA results.

This preserves the authoritative AFA scope documented for the system. AFA
applies only to B&W, Colored, and Book Binding, while Photo Print and Tarpaulin
remain outside AFA. :contentReference[oaicite:2]{index=2}

### Future Extensibility

The new analyzer separates common trusted infrastructure from
service-specific analysis.

Reusable shared boundaries include:

- internal authentication
- settings
- Supabase protected-RPC gateway
- queue/state/claim orchestration
- retry/recovery behavior

Book Binding is the first service-specific handler.

Future B&W and Colored analysis processors require fresh Architecture review
and must not invent unresolved page-classification rules.

### Commercial Boundary

The analyzer performs no Automated Cost Computation.

No:

- price
- cost item
- payment
- final order
- queue position
- estimate

is created by Book Binding AFA.

The system specification keeps Automated Cost Computation as the trusted
pricing engine that applies rates to analysis characteristics and customer
selections. :contentReference[oaicite:3]{index=3}

### Storage Boundary

Book Binding processing performs no private Storage read.

Trusted validation already supplies the authoritative page count required by
the current processor.

Future B&W/Colored processors may require separately reviewed private-byte
access.

### Docker Runtime

The analyzer uses the immutable verified base:

`python:3.12.13-slim-bookworm@sha256:4766d8b510c428e595d74b9cc5bbb2fae8e26316fffb4adc89908d79aacd58a2`

The initial floating base:

`python:3.12-slim-bookworm`

was rejected after local verification demonstrated an unusable pulled Python
runtime.

The pinned image successfully built and ran.

Runtime user:

`analyzer`

Privilege:

`non-root`

### Docker Desktop Infrastructure Observation

Docker Desktop temporarily corrupted files while building directly from the
repository workspace.

A clean disposable context containing the identical unchanged analyzer source
built and ran successfully.

The condition was therefore classified as local Docker Desktop
workspace/file-sharing behavior rather than a SwiftPress application defect.

No application-source workaround was introduced.

### Verification

Analyzer Python tests:

`59 of 59 PASS`

ESLint:

`PASS`

Next.js production build:

`PASS`

Docker build:

`PASS`

Container non-root verification:

`PASS`

`/healthz`:

`PASS`

`/docs`:

`404`

`/redoc`:

`404`

`/openapi.json`:

`404`

Missing/wrong internal secret:

`401`

Malformed UUID:

`422`

Local Supabase reset:

`PASS through 50 migrations`

Database lint:

`PASS`

Test 045:

`58 of 58 PASS`

Test 046:

`16 of 16 PASS`

Test 047:

`25 of 25 PASS`

Complete permanent database suite:

`47 files / 2,354 assertions / 0 failures`

### Real Local Book Binding QA

Observed trusted page count:

`3`

Result:

`completed`

Verified:

- exactly one compatible `file_analyses` row
- trusted page count persisted
- server-controlled engine version persisted
- zero page-analysis rows
- no pricing side effects
- no cost-item side effects
- no payment side effects
- no final-order side effects
- no queue side effects
- no estimate side effects

Duplicate invocation:

`PASS`

Completed-state recovery:

`PASS`

### Isolation QA

B&W:

`unsupported by current processor; not claimed or completed`

Colored:

`unsupported by current processor; not claimed or completed`

Photo Print:

`no AFA row`

Tarpaulin:

`no AFA row`

Configuration-locked Book Binding:

`no AFA row`

Unauthorized requests:

`no work`

Malformed requests:

`no work`

Temporary infrastructure failures:

`retryable`

Private Storage access:

`none`

### Git Verification

Implementation commit:

`cd25ba4c8e64f7935671dfe21a37db3d291bc893`

Post-push local HEAD:

`cd25ba4c8e64f7935671dfe21a37db3d291bc893`

Post-push remote HEAD:

`cd25ba4c8e64f7935671dfe21a37db3d291bc893`

Ahead:

`0`

Behind:

`0`

Working tree:

`clean`

Remote Supabase mutation:

`none`

Deployment:

`none`

### Completion Decision

`RC-AFA-BOOK-BINDING-1` is complete.

The Registered-Customer workflow now has a trusted executable AFA backend
foundation and a verified Book Binding processor.

The next implementation package requires a fresh independent Architecture
review against the synchronized repository after this documentation closure.

## RC-AFA-READ-AUTHZ-1 — Protected Registered-Customer AFA Results Read Boundary

### Status

Completed, independently architecture-reviewed, security-reviewed, mechanically
verified, committed, pushed, and synchronized.

### Completion Date

August 14, 2026

### Functional Module

Registered Customer

### Completed Slice

`RC-AFA-READ-AUTHZ-1A — Caller-Owned Mutable-Setup AFA File/Page Result Projection`

### Branch

`module-registered-customer`

### Implementation Commit

`510afebe5fd9bdfeb51b6a67e3d96cea60043fe4`

Commit message:

`feat(db): add protected customer AFA result read`

### Files Added

Migration 51:

`supabase/migrations/20260814200000_create_registered_customer_file_analysis_result_read.sql`

Permanent Test 048:

`supabase/tests/database/048_registered_customer_file_analysis_result_read.test.sql`

Existing committed migration/test files modified:

`0`

### Database Baseline

- application tables: `40`
- migrations: `51`
- permanent database tests: `48`
- passing assertions: `2,403`
- failures: `0`

### Implemented Capability

Created protected customer-facing function:

`public.get_registered_customer_file_analysis_results(p_submission_id uuid)`

Return type:

`jsonb`

Properties:

- `STABLE`
- `SECURITY DEFINER`
- owner `swiftpress_function_owner`
- `search_path=pg_catalog`

Execution:

- authenticated: allowed
- anon: denied
- service_role: denied
- PUBLIC: denied

The existing:

`public.get_registered_customer_file_analysis_state(uuid)`

remains unchanged as a trusted service-role-only processor recovery capability.

### Registered-Customer Authorization

The new read function derives caller identity from the trusted authenticated
request context.

The caller supplies only:

`p_submission_id`

The protected function limits reads to the active Registered Customer's own
eligible mutable setup submission.

Cross-customer submissions remain non-enumerable from nonexistent submissions.

### Lifecycle Scope

The function applies to Registered-Customer mutable pre-Proceed setup state:

- technical draft
- branch locked
- configuration unlocked

AFA services:

- B&W Print
- Colored Print
- Book Binding

Non-AFA services:

- Photo Print
- Tarpaulin Printing

No fabricated `not_required` state was introduced.

### Result Projection

Customer-safe results include:

- ordered active files
- validation state
- persisted AFA state
- trusted persisted total pages
- persisted page classification snapshots where applicable

No-analysis state is represented as:

`analysis = null`

rather than a fabricated lifecycle state.

### Book Binding

Completed Book Binding AFA projects the trusted persisted total page count.

Page results remain:

`[]`

No B&W/Colored page classification is created for Book Binding.

### B&W and Colored Compatibility

Already-persisted B&W/Colored page results can be safely projected.

The function reads persisted tier snapshot fields and does not reclassify files
using current live tier configuration.

No B&W or Colored processor algorithm was introduced by this package.

### RLS and Least Privilege

Created exactly two new SELECT policies:

`file_analyses_protected_owner_select_registered_setup`

`file_page_analyses_protected_owner_select_registered_setup`

Both target only:

`swiftpress_function_owner`

Required AFA read authority is column-scoped.

The protected owner has:

- no AFA table-level SELECT
- no AFA INSERT
- no AFA UPDATE
- no AFA DELETE

Browser/API roles retain zero direct application base-table access.

### Trusted Processor Boundary Preserved

The existing four service-role AFA mutation RPCs remain intact.

The service-role recovery-state function remains intact.

Direct service-role AFA SELECT remains denied.

Customer result reading therefore does not broaden trusted processor database
authority.

### Data Minimization

The customer result excludes:

- engine version
- raw processor summary
- raw errors
- private Storage paths
- SHA
- customer identity
- auth metadata
- internal coverage-tier IDs
- internal analysis payload
- secrets
- pricing
- cost items
- payments
- queue
- estimates
- claim information

### Commercial Separation

This package introduces no Automated Cost Computation.

No authoritative:

- price
- subtotal
- final total
- payment
- order
- queue
- estimate

is created or changed.

### Non-Mutation

The customer read function is observational only.

Verification confirmed it does not mutate:

- file-analysis lifecycle
- page-analysis data
- pricing state
- cost items
- payment state
- order state
- queue state
- estimate state

### Verification

Local reset:

`PASS through Migration 51`

Database lint:

`PASS`

Test 048:

`49/49 PASS`

Test 034:

`7/7 PASS`

Test 042:

`50/50 PASS`

Test 045:

`58/58 PASS`

Test 046:

`16/16 PASS`

Test 047:

`25/25 PASS`

Complete permanent database suite:

`48 files / 2,403 assertions / 0 failures`

### Live Security Verification

Confirmed:

- exact function identity
- authenticated-only execution
- exact two new owner-only SELECT policies
- minimum required AFA column privileges
- no protected-owner AFA table-level SELECT
- no protected-owner AFA mutation
- forbidden AFA columns remain inaccessible
- browser direct application base-table privileges remain zero
- existing five Migration 48 AFA-owner policies preserved
- four service-role mutation RPCs preserved
- processor recovery state read remains service-role-only
- service-role direct AFA SELECT denied
- AFA tables remain RLS-enabled and not FORCE RLS

Observed current application-table RLS count:

`4`

The CLI advisory concerning 36 other public application tables with RLS
disabled is pre-existing state and is not authorization for blanket RLS
changes.

### Git Verification

Implementation commit:

`510afebe5fd9bdfeb51b6a67e3d96cea60043fe4`

Local HEAD after implementation push:

`510afebe5fd9bdfeb51b6a67e3d96cea60043fe4`

Remote HEAD after implementation push:

`510afebe5fd9bdfeb51b6a67e3d96cea60043fe4`

Ahead:

`0`

Behind:

`0`

Working tree:

`clean`

Remote Supabase mutation:

`none`

Deployment:

`none`

### Completion Decision

`RC-AFA-READ-AUTHZ-1` is complete.

The Registered-Customer AFA architecture now contains:

1. protected trusted processor mutation
2. protected trusted processor recovery read
3. protected authenticated customer result read

This establishes the database prerequisite for a future application package to
invoke the trusted Book Binding analyzer and present persisted AFA results
without exposing direct AFA table authority.

The next implementation package requires a fresh independent Architecture
review after this documentation closure is synchronized.

## Registered-Customer Book Binding AFA Application Integration

### Status

Completed, implementation-reviewed, committed, pushed, and synchronized.

### Completion Date

August 15, 2026

### Functional Module

Registered Customer

### Branch

`module-registered-customer`

### Implementation Commit

Commit:

`88a8607a38360ee1b836c09a524405dd8ef4ddcb`

Message:

`feat(afa): integrate registered customer book binding analysis`

### Implementation Files

Modified:

- `app/order/draft/[submissionId]/registered-customer-file-upload.tsx`

Created:

- `app/order/draft/[submissionId]/analysis-actions.ts`
- `app/order/draft/[submissionId]/analysis/page.tsx`
- `lib/order/registered-customer-analysis-results.ts`
- `lib/order/registered-customer-analyzer-client.ts`

Implementation boundary:

`5 application paths`

No database migration was created or modified by this package.

No permanent pgTAP test was created or modified by this package.

### Purpose

This package connects the completed Registered-Customer upload and trusted file
validation workflow to the already implemented protected Automated File Analysis
capability for Book Binding.

The customer can now move from successfully validated Book Binding files into
trusted analysis and then view the persisted analysis result through a protected
application page.

### Implemented Runtime Flow

The implemented path is:

Registered-Customer browser
→ protected upload workflow
→ authoritative file validation
→ `Proceed to Analysis`
→ protected analysis Server Action
→ protected AFA-result read
→ server-only analyzer client
→ trusted SwiftPress analyzer
→ protected AFA database lifecycle
→ authoritative persisted-result reread
→ Book Binding Analysis page

The browser does not receive the trusted analyzer shared secret.

The browser does not directly mutate AFA result tables.

### Proceed-to-Analysis Boundary

`Proceed to Analysis` is currently exposed for:

`book_binding`

only.

It is unavailable when:

- the submission contains no files
- any file remains `pending`
- any file is `invalid`
- another Proceed operation is already running

Only successfully validated files may enter the Book Binding analysis flow.

### Protected Analysis Server Action

File:

`app/order/draft/[submissionId]/analysis-actions.ts`

The action:

1. normalizes the submitted draft UUID
2. independently requires an authenticated Registered Customer
3. reads the protected persisted AFA result projection
4. requires the persisted service to be `book_binding`
5. blocks the transition when files are not authoritatively valid
6. invokes trusted analysis only for eligible files
7. rereads the authoritative persisted AFA result
8. returns a bounded application result instead of trusting browser-generated
   AFA state

The application does not treat browser state as authoritative analysis state.

### Server-Only Analyzer Bridge

File:

`lib/order/registered-customer-analyzer-client.ts`

The analyzer bridge remains server-only.

Configuration:

- `SWIFTPRESS_FILE_ANALYZER_URL`
- `SWIFTPRESS_AFA_SHARED_SECRET`

The bridge:

- validates the configured analyzer URL
- appends the trusted `/v1/analyze` endpoint
- sends the authoritative file UUID
- uses Bearer shared-secret authentication
- uses `cache: no-store`
- applies a bounded request timeout
- validates the analyzer response structure
- fails closed when configuration, transport, or response validation fails

No analyzer secret is intentionally exposed through `NEXT_PUBLIC_*`.

### Protected Result Parser

File:

`lib/order/registered-customer-analysis-results.ts`

The parser accepts only the approved AFA lifecycle states:

- `queued`
- `processing`
- `completed`
- `failed`

The parser validates:

- submission UUID
- service code
- file UUID
- file sequence
- original filename
- validation state
- analysis state
- total-page result
- page-analysis structure where applicable

For Book Binding:

- completed analysis requires a positive total-page result
- B&W/Colored page-level classifications are not accepted
- the trusted result remains file-level page-count analysis

### Customer Analysis Page

Route:

`/order/draft/[submissionId]/analysis`

The page independently:

- normalizes the submission ID
- requires the Registered Customer
- reads `get_registered_customer_file_analysis_results`
- rejects unavailable or malformed results
- rejects a result whose service is not `book_binding`

The page displays:

- service: Book Binding
- uploaded filenames
- per-file analysis status
- completed-file page counts
- combined detected page total once every file is complete

The combined page total is not fabricated while analysis remains incomplete.

### Book Binding Analysis Contract

Book Binding:

1. requires successful file validation
2. uses the trusted validated page count
3. retains file-level analysis results
4. does not use B&W page-coverage classification
5. does not use Colored page-coverage classification

This package does not implement Book Binding pricing.

The future pricing workflow must combine the trusted analysis result with the
approved Book Binding configuration and authoritative rates.

### AFA Service Separation

AFA applies to:

- `bw_print`
- `colored_print`
- `book_binding`

AFA does not apply to:

- `photo_print`
- `tarpaulin_printing`

Photo Print remains one service code:

`photo_print`

with two customer-orderable types:

1. Package
2. Loose Print

Neither type enters AFA.

### Pricing and Commercial Separation

This package performs no Automated Cost Computation.

It does not establish frontend authority for:

- rate selection
- page pricing
- file subtotal
- document subtotal
- final total
- payment
- order creation
- queue placement
- estimates
- claiming
- inventory deduction

Those remain separate backend-authoritative responsibilities.

### Database Impact

This application integration introduced:

- no new migration
- no permanent database test
- no RLS change
- no database privilege change
- no database-owner change
- no Storage-policy change

The already completed protected AFA database boundary, trusted Book Binding
analyzer, and protected Registered-Customer AFA result-read packages remain
unchanged.

### Git Closure

Implementation commit:

`88a8607a38360ee1b836c09a524405dd8ef4ddcb`

Implementation message:

`feat(afa): integrate registered customer book binding analysis`

Push:

PASS.

Post-push synchronization:

```text
Local HEAD:
88a8607a38360ee1b836c09a524405dd8ef4ddcb

Remote HEAD:
88a8607a38360ee1b836c09a524405dd8ef4ddcb

Ahead: 0
Behind: 0

## RC-CONFIG-BOOK-BINDING-AUTHZ-1 — Protected Registered-Customer Book Binding Configuration Boundary

### Status

Completed, architecture-reviewed, security-reviewed, mechanically verified,
committed, pushed, and synchronized.

### Completion Date

August 15, 2026

### Functional Module

Registered Customer

### Package

`RC-CONFIG-BOOK-BINDING-AUTHZ-1`

Protected Registered-Customer Book Binding Configuration Mutation and Read
Boundary.

### Implementation Commit

`f24364fc148175ac96486b7a9edf7fb5b618cf77`

Commit message:

`feat(db): secure book binding configuration`

Branch:

`module-registered-customer`

Implementation synchronization:

- local HEAD = remote HEAD
- ahead = 0
- behind = 0

### Database Objects

Migration:

`supabase/migrations/20260815120000_create_registered_customer_book_binding_configuration.sql`

Permanent test:

`supabase/tests/database/049_registered_customer_book_binding_configuration.test.sql`

### Dedicated Configuration Security Owner

Book Binding customer configuration is isolated under the dedicated PostgreSQL
role:

`swiftpress_customer_configuration_owner`

Required role attributes:

- NOLOGIN
- NOINHERIT
- NOSUPERUSER
- NOCREATEDB
- NOCREATEROLE
- NOREPLICATION
- NOBYPASSRLS

The role has no persistent CREATE privilege on schema `public`.

The role is intentionally separate from:

- `swiftpress_function_owner`
- `swiftpress_file_analysis_owner`
- browser roles
- service-role authority

This separation prevents customer-configuration RLS conditions from broadening
the existing protected branch-mutation privileges owned by
`swiftpress_function_owner`.

### Protected Configuration Functions

The package creates exactly two application-facing functions:

`public.get_registered_customer_book_binding_configuration(uuid)`

and:

`public.set_registered_customer_book_binding_configuration(
  uuid,
  public.paper_size,
  integer,
  smallint,
  smallint
)`

Both functions:

- are SECURITY DEFINER
- use `search_path = pg_catalog`
- are owned by `swiftpress_customer_configuration_owner`
- are executable by `authenticated`
- are not executable by PUBLIC
- are not executable by `anon`
- are not executable by `service_role`

The getter is STABLE.

The setter is VOLATILE.

No overload is approved or implemented.

### Customer-Safe Configuration Projection

The protected getter exposes only:

- submission ID
- service code
- paper size
- quantity
- Book Binding title-line count
- Book Binding name count

It does not expose:

- customer identity internals
- guest identity internals
- branch authorization internals
- analyzer engine data
- analyzer error data
- storage paths
- pricing
- rate IDs
- payment
- order
- queue
- claim
- internal timestamps

### Configuration Mutation Boundary

The customer configuration setter may mutate only:

- `paper_size`
- `quantity`
- `book_title_line_count`
- `book_name_count`

Normal database-maintained `updated_at` behavior remains permitted.

It may not mutate:

- branch
- ownership
- guest-session ownership
- service
- order type
- submission status
- trusted total pages
- monetary amounts
- calculation snapshot
- provisional-configuration state
- branch lock
- configuration lock
- expiry

It creates no:

- finishing-selection side effects
- cost items
- payments
- finalized orders
- queue entries
- order estimates
- AFA mutations

### Book Binding Configuration Values

Approved `paper_size` values remain the existing enum values:

- `short`
- `long`
- `a4`

A3 is not introduced.

No `binding_type` persistence concept is introduced.

`quantity` must be positive.

`book_title_line_count` and `book_name_count` may be zero or positive.

The customer persists actual title/name counts.

The browser does not author a surcharge amount or surcharge boolean.

A future trusted Automated Cost Computation boundary determines the applicable
Book Binding surcharge from the authoritative active rate configuration.

### Configuration Admission Contract

Protected Book Binding configuration is available only for the current
Registered Customer's own setup when:

- order type is Registered
- service is `book_binding`
- submission status is `draft`
- branch is already locked
- configuration is not locked
- at least one active file exists
- every active file is Valid
- every active file has completed trusted Book Binding AFA
- every completed Book Binding analysis has a positive trusted page count
- Book Binding has zero page-analysis rows

Configuration fails closed for:

- zero active files
- Pending validation
- Invalid validation
- missing AFA
- Queued AFA
- Processing AFA
- Failed AFA
- AFA service mismatch
- contradictory Book Binding page-level results
- another customer's submission
- an unknown submission
- branch-unlocked setup
- configuration-locked setup
- non-draft setup
- non-Book-Binding service

### Protected Dependency Execution

`swiftpress_customer_configuration_owner` receives EXECUTE only on these
protected dependencies required by its configuration functions:

- `public.current_profile_id()`
- `public.current_user_role()`
- `public.get_registered_customer_file_analysis_results(uuid)`

It does not receive EXECUTE on:

`public.current_branch_id()`

The migration uses the established temporary protected-owner SET ROLE pattern
to grant the three dependency EXECUTEs with the authority of
`swiftpress_function_owner`.

Temporary SET-enabled memberships are removed before migration completion.

An administrative-only PostgreSQL/Supabase role-creator membership may remain
only where:

- `inherit_option = false`
- `set_option = false`

No unsafe SET-enabled or inherited membership remains.

### RLS and Table Privilege Contract

`public.order_submissions` remains RLS protected.

The configuration policies target only:

`swiftpress_customer_configuration_owner`

They do not target:

- `authenticated`
- `anon`
- `service_role`
- `swiftpress_function_owner`

The dedicated configuration owner does not receive broad table-level SELECT or
UPDATE.

Column-level UPDATE is limited to exactly:

- `paper_size`
- `quantity`
- `book_title_line_count`
- `book_name_count`

The configuration owner has no UPDATE authority on:

- `branch_id`
- `branch_locked_at`
- `configuration_locked_at`
- `total_pages`
- money fields
- snapshot fields
- lifecycle fields
- ownership fields

Browser-facing direct base-table grants remain zero.

Existing protected branch policies and privileges remain unchanged.

### AFA Authority Separation

The configuration owner has no direct mutation privilege on:

- `file_analyses`
- `file_page_analyses`

It also does not require direct AFA-table reading.

The configuration boundary reuses the minimized protected customer AFA result
projection:

`public.get_registered_customer_file_analysis_results(uuid)`

This preserves separation between:

- customer configuration authority
- AFA lifecycle authority
- branch authority
- future ACC authority
- payment authority
- finalized-order authority
- queue authority

### Concurrency and Data Integrity

The setter serializes against the authoritative `order_submissions` row.

After row locking, eligibility is revalidated before mutation.

The final UPDATE remains guarded by the authoritative:

- caller ownership
- Registered order type
- Book Binding service
- draft state
- branch-locked state
- configuration-unlocked state

Repeated identical valid configuration is safe and idempotent.

The customer cannot use this boundary to mutate trusted AFA output or trusted
pricing state.

### Verification

Permanent Test 049:

- PASS
- 83 of 83 assertions

Focused immutable regressions:

- Tests 034, 038, 039, 041, 042, 045, 047, 048
- PASS
- 325 assertions

Database lint:

- PASS
- no schema errors

Complete permanent database suite:

- PASS
- 49 test files
- 2,486 assertions
- 0 failures

Catalog review:

- restrictive dedicated-owner attributes: PASS
- no persistent public-schema CREATE: PASS
- exactly three protected dependency EXECUTEs: PASS
- `current_branch_id()` unavailable: PASS
- exactly two application-facing RPCs: PASS
- authenticated-only API execution: PASS
- broad table SELECT/UPDATE denied: PASS
- four-column UPDATE boundary: PASS
- no direct AFA table privileges: PASS
- configuration policies isolated to dedicated owner: PASS
- browser direct base-table grants remain zero: PASS
- unsafe inherited/SET memberships absent: PASS

### Database Baseline After RC-CONFIG-BOOK-BINDING-AUTHZ-1

Application tables:

`40`

Migrations:

`52`

Permanent database tests:

`49`

Passing assertions:

`2,486`

### Deployment Boundary

This package was verified against local Supabase only.

No remote Supabase database mutation occurred.

No deployment occurred.

The Git push containing this migration does not itself deploy the migration to
a hosted Supabase project.

### Architecture Boundary After This Package

SwiftPress now has a protected Registered-Customer Book Binding configuration
persistence boundary after successful validation and trusted AFA.

This package does not implement:

- Book Binding configuration UI integration
- finishing-selection persistence
- Automated Cost Computation
- submission cost items
- read-only cost review
- final Proceed
- `configuration_locked_at`
- online payment
- finalized order creation
- queue creation
- estimate creation

The next implementation task must be selected through a fresh Architecture
review against the current repository.

The next application/UI integration must consume the protected configuration
RPCs instead of giving the browser direct `order_submissions` mutation
authority.

Later ACC remains the trusted authority for Book Binding pricing and must use
the persisted configuration together with trusted AFA output and authoritative
active rates.

## RC-CONFIG-BOOK-BINDING-APP-1 — Registered-Customer Book Binding Configuration Application Integration

### Status

Completed, architecture-reviewed, mechanically verified, committed, pushed,
and synchronized.

### Completion Date

August 15, 2026

### Functional Module

Registered Customer

### Package

`RC-CONFIG-BOOK-BINDING-APP-1`

Registered-Customer Book Binding Configuration Application Integration.

### Branch

`module-registered-customer`

### Starting HEAD

`d4088750d8061e2f2b746f1a4fcf0265a50c2d8c`

### Implementation Commit

`11fbd8de469ca525eff1aa834fc3cbd451525b0f`

Commit message:

`feat(order): add book binding configuration`

Final implementation synchronization:

- local HEAD:
  `11fbd8de469ca525eff1aa834fc3cbd451525b0f`
- remote HEAD:
  `11fbd8de469ca525eff1aa834fc3cbd451525b0f`
- ahead:
  `0`
- behind:
  `0`

### Source Boundary

Created:

- `lib/order/registered-customer-book-binding-configuration.ts`
- `app/order/draft/[submissionId]/configuration/actions.ts`
- `app/order/draft/[submissionId]/configuration/page.tsx`
- `app/order/draft/[submissionId]/configuration/book-binding-configuration-form.tsx`

Modified:

- `app/order/draft/[submissionId]/analysis/page.tsx`
- `lib/order/registered-customer-submission.ts`

Implementation diff:

- 6 files
- 591 insertions
- 1 deletion

### Purpose

This package connects the already-completed protected Book Binding
configuration database boundary to the Registered-Customer application.

The Book Binding customer workflow now moves from completed trusted AFA
Analysis to a separately protected Configuration stage.

### Analysis Continuation

The Book Binding Analysis page now exposes:

`Continue to Configuration`

only when every current Book Binding file analysis is completed.

No payment, pricing, or fabricated finalized-order information is displayed.

### Configuration Route

Created:

`/order/draft/[submissionId]/configuration`

The route independently:

- normalizes the submission UUID
- requires the Registered Customer
- calls the protected Book Binding configuration getter
- strictly parses the protected projection
- verifies the returned submission ID
- fails closed for unavailable/unauthorized state

Direct route access does not rely on the previous Analysis-page navigation for
authorization.

### Configuration Parser

Created a strict Book Binding configuration parser and shared limits.

The protected projection contains:

- submission ID
- service code
- paper size
- quantity
- title-line count
- name count

Service code must be exactly:

`book_binding`

Paper size may be:

- `short`
- `a4`
- `long`
- null before the customer chooses a value

The parser rejects malformed protected responses.

### Configuration Server Action

The Save Server Action independently:

1. normalizes the submission ID
2. requires Registered-Customer authentication
3. parses and validates input
4. calls:
   `set_registered_customer_book_binding_configuration`
5. rereads through:
   `get_registered_customer_book_binding_configuration`
6. strictly parses the reread
7. returns only safe application states

The browser does not directly mutate `order_submissions`.

### Configuration Fields

Implemented:

- Paper Size
- Copies
- Title Lines on Cover
- Names on Cover

Paper Size choices:

- Short
- A4
- Long

No A3.

No Binding Type.

No customer-authored surcharge selector.

No authoritative frontend surcharge calculation.

The actual cover-detail counts are stored for later trusted ACC processing.

### Configuration Save UX

The customer may save an eligible unlocked configuration without leaving the
Configuration page.

A successful Save:

- updates the form from the authoritative protected reread
- displays a success message

Rapid duplicate Save activation is protected by a synchronous in-flight guard.

The UI does not set `configuration_locked_at`.

The customer remains able to edit configuration while the protected backend
boundary permits it.

### Final Feedback-State Correction

Architecture identified one bounded client-state issue after the first Luna
verification.

A previous success/error message could remain visible after the customer edited
a field.

The final form introduces:

`resetOperationFeedback()`

Every editable configuration control clears stale operation-level feedback when
the value changes.

Verified edit paths:

- paper size
- quantity decrement
- quantity increment
- direct quantity input
- title-line count
- name count

Successful Save still displays:

`Configuration saved successfully.`

A subsequent unsaved edit no longer leaves that success claim visible.

Duplicate-submit behavior and field-error handling remain intact.

### Architecture and Design Alignment

The supplied Book Binding Upload design was used as a visual reference.

The original reference combined upload and Book Binding options.

The final architecture intentionally separates:

Upload
→ Validation
→ Analysis
→ Configuration

The implementation retained relevant design language while removing
architecture-invalid controls:

- no A3
- no Binding Type
- no surcharge Yes/No authority
- no hard-coded authoritative +₱20 result

Pricing remains the responsibility of future trusted Automated Cost
Computation.

### Security Review

Verified absent from the new configuration implementation:

- browser-side direct `order_submissions` mutation
- service-role usage
- AFA-secret exposure
- direct analyzer invocation
- AFA mutation
- trusted-page-count mutation
- finishing mutation
- ACC/pricing mutation
- cost-item creation
- configuration locking
- payment
- finalized-order creation
- queue entry
- estimate creation

Backend/database authorization remains authoritative.

### Accessibility and Responsiveness

Implemented:

- responsive layout
- mobile stacking
- desktop two-column option layout
- labels
- legends
- accessible radio behavior
- accessible quantity controls
- field error association
- live operation feedback
- focus treatment
- pending-state semantics
- minimum touch-target sizing

Exact visual fidelity remains eligible for the later dedicated UI fidelity
pass.

### Verification

Initial bounded mechanical verification:

- TypeScript:
  PASS
- targeted ESLint:
  PASS
- `git diff --check`:
  PASS
- production build:
  PASS
- production route table includes Configuration route:
  PASS

Lightweight runtime check:

- built application started locally
- direct unauthenticated Configuration route was probed
- login/authentication state was returned
- protected Configuration UI was not exposed
- temporary runtime server was stopped afterward

Final feedback correction:

- TypeScript:
  PASS
- targeted ESLint:
  PASS
- `git diff --check`:
  PASS

Production build was not repeated after the final isolated client-state
correction because that change did not affect route, server, or build
architecture.

No Supabase reset or permanent database suite was run because this package
contains no database changes.

### Known Non-Blocking Warnings

Git emitted LF-to-CRLF conversion warnings for package source paths.

These were formatting/environment warnings and did not indicate a material
source defect.

A sandboxed production build initially encountered `spawn EPERM`; an approved
execution rerun passed.

An obsolete targeted-lint CLI flag was initially attempted; direct current
ESLint path invocation passed.

No Playwright/browser binary was available for screenshot-based visual QA.

Those observations do not invalidate the completed package.

### Database Baseline

Unchanged:

- application tables: `40`
- migrations: `52`
- permanent database tests: `49`
- passing permanent database assertions: `2,486`

### Current Book Binding Workflow Progress

Completed customer-side Book Binding stages now include:

1. Registered-Customer pre-order setup
2. branch selection and locking
3. private upload
4. trusted validation
5. trusted Book Binding AFA
6. trusted page-count analysis
7. customer-safe AFA result read
8. Analysis application page
9. protected Book Binding configuration DB read/mutation
10. protected Configuration application page
11. customer configuration Save through Server Action

### Next Development Direction

The project will continue the Book Binding vertical path before switching to
the remaining services.

Architecture intends to evaluate one bounded multi-slice completion package
covering the remaining related Book Binding work:

Slice A:
- finishing integrity
- protected finishing read/write
- Book Binding finishing application integration

Slice B:
- trusted Automated Cost Computation
- authoritative cost items
- read-only cost review
- final Proceed
- configuration locking
- immutable accepted cost snapshot

Slice C:
- PayMongo online payment
- trusted/idempotent payment confirmation
- finalized Registered order
- status history
- queue entry
- applicable estimate
- order confirmation

Slice D:
- customer tracking
- order details
- order history
- notifications where supported
- claim-token presentation when Ready for Claiming

The combined implementation must preserve separate internal verification gates
for each slice.

SOL is required for high-risk database, pricing, payment, finalization, and
data-integrity implementation.

LUNA performs mechanical verification including TypeScript, ESLint, production
build, database tests, catalog verification, runtime QA, and verification
reporting.

Local-only success will not be treated as final SwiftPress release readiness.

Deployment preparation, hosted integration checks, PayMongo test-mode
verification, end-to-end QA, and post-deployment smoke/regression testing remain
required before release.

## Registered-Customer Book Binding Vertical Completion

The Registered-Customer Book Binding vertical is complete for its implemented
end-to-end scope.

Implemented workflow:

- protected Registered-Customer order setup;
- active branch selection and pre-upload reassignment;
- private PDF/DOCX upload;
- first-file branch locking;
- trusted validation and DOCX preview processing;
- trusted Book Binding AFA;
- authoritative file-level page count;
- customer Analysis;
- protected Book Binding configuration;
- finishing persistence and validation;
- database-authoritative exact-decimal costing;
- immutable Proceed lock;
- accepted configuration/cost/file snapshot;
- PayMongo-hosted GCash Checkout;
- signed-webhook-only payment finalization;
- idempotent order creation;
- Standard queue placement;
- applicable ETC;
- status history and notification integration;
- customer Orders and Order Details;
- customer tracking;
- conditional claim-token presentation;
- assigned-branch Processing;
- Ready for Claiming;
- QR/PIN verification;
- secure release;
- Completed status;
- transactional inventory deduction;
- permanent release audit;
- 30-day Registered-file retention scheduling.

The payment browser return remains non-authoritative.

Only the trusted correctly signed PayMongo paid webhook may finalize payment
and create the authoritative registered order.

Canonical provisional Book Binding pricing, ETC, and binding-material inventory
values remain configuration inputs until formally replaced by approved business
values through additive migration/configuration work.

Verified local Book Binding baseline included:

- TypeScript PASS
- production Next.js build PASS
- database pgTAP suite:
  50 files / 2,516 assertions PASS

Git implementation checkpoint:

`module-registered-customer`
→ `7e323bf`
→ `feat: complete registered customer book binding flow`

The human Technical Lead confirms that this completed Book Binding service is
currently deployed to the SwiftPress Vercel staging environment.

Vercel staging tracks:

`database-architecture`

The exact current Book Binding Vercel deployment SHA was not independently
re-verified during this documentation update and must not be fabricated.

The environment remains:

`STAGING / PRE-PRODUCTION`

Book Binding deployment does not mean the entire SwiftPress system is
production-ready.

Remaining project work includes other service verticals, Guest/Walk-in,
complete Branch Admin and Super Admin workflows, full-system security closure,
final UI fidelity, acceptance testing, and production deployment review.

## Registered-Customer B&W Print Vertical Completion — August 25, 2026

### Status

`IMPLEMENTED — VERIFIED FOR CURRENT MODULE SCOPE — COMMITTED — PUSHED`

### Branch

`module-bw-print`

### Implementation Commit

`caa68dfb8cfb1b8187fec7a2fadbcb225ab2bc20`

Commit message:

`feat: complete registered customer B&W print vertical`

### Git Closure

Implementation commit:

- files changed:
  `45`
- insertions:
  `5,887`
- deletions:
  `113`

Push:

`PASS`

Remote branch:

`origin/module-bw-print`

Post-push synchronization:

- local:
  `caa68dfb8cfb1b8187fec7a2fadbcb225ab2bc20`
- remote:
  `caa68dfb8cfb1b8187fec7a2fadbcb225ab2bc20`
- local/remote SHA equality:
  PASS
- upstream:
  configured to `origin/module-bw-print`

`database-architecture` before push:

`3074f5c7e4f1939f066792090bfcaae2ac1863f0`

`database-architecture` after push:

`3074f5c7e4f1939f066792090bfcaae2ac1863f0`

Result:

`database-architecture` unchanged.

No merge occurred.

No Vercel deployment occurred.

No remote Supabase database mutation occurred.

### Functional Scope

The completed Registered-Customer B&W vertical includes:

1. service selection
2. protected draft creation
3. pre-upload branch reassignment
4. private PDF/DOCX upload
5. first-file branch locking
6. trusted validation
7. trusted B&W analyzer invocation
8. per-page persisted analysis
9. customer Analysis
10. protected Configuration
11. Short / A4 / Long paper-size selection
12. quantity/copies
13. finishing
14. database-authoritative Automated Cost Computation
15. itemized Review
16. Proceed lock
17. immutable accepted pricing snapshot
18. PayMongo TEST payment integration through the existing signed-webhook
    authority path
19. registered Confirmed order creation
20. Standard queue
21. ETC
22. customer Orders
23. Order Details
24. historical branch display
25. assigned-branch staff workflow
26. Processing
27. Ready for Claiming
28. secure release
29. Completed status
30. inventory integration
31. release audit
32. retention integration

### B&W Analysis Contract

Analyzer:

`bw-printable-visual-v6`

Commercial coverage:

`commercial_coverage_pct`

Commercial coverage drives:

- Minimum
- Quarter
- Half
- Whole
- Automated Cost Computation

Toner coverage:

`black_coverage_pct`

Toner coverage remains separate and drives toner inventory usage.

Blank pages use:

`blank_content`
→ `bw_blank`

Blank customer price:

`PHP 0.00`

Blank pages still count toward:

- source page count;
- order total page count;
- production page count;
- simplex paper consumption.

Blank pages do not receive:

- ordinary commercial tier charge;
- visual surcharge;
- logo surcharge.

Visual-content rules:

- below 30.00%:
  no surcharge
- 30.00–49.99%:
  LOW
- 50.00% and above:
  HIGH

Active database rates remain authoritative.

Logo handling:

- legitimate single-occurrence logo:
  supported
- legitimate stable repeated document-header branding:
  supported
- QR/barcode:
  excluded
- generic folder/application/UI icons:
  must not become logos merely because they repeat
- internal uncertainty:
  fail-closed / no charge
- customer-visible `UNCERTAIN` terminology:
  prohibited

### B&W Pricing Snapshot

Current B&W pricing snapshot:

`version 3`

Historical locked snapshots remain immutable.

### Blank Architecture Extension

B&W Blank support was introduced through additive migrations:

- `20260824130000_add_blank_content_coverage_trigger.sql`
- `20260824130100_create_bw_blank_page_pricing.sql`

The architecture continues to contain exactly:

`40`

application tables.

No 41st table was introduced.

### Historical Order Branch Visibility

Migration:

`20260825120000_add_customer_order_history_branch_visibility.sql`

Permanent Test:

`054_customer_order_history_branch_visibility.test.sql`

The protected Registered-Customer order-list projection now returns the
canonical branch associated through persisted:

`orders.branch_id`

Customer `/orders`:

- remains customer-owned, not current-selected-branch filtered;
- displays each order's actual branch.

Order Details:

- displays the actual persisted shop branch.

Manual browser acceptance:

- existing historical orders remained visible after current branch change:
  PASS
- old order retained original branch:
  PASS
- `/orders` branch display:
  PASS
- Order Details branch display:
  PASS

Staff branch scoping remains separate and unchanged.

### Analysis → Configuration 404 Investigation

A fresh B&W Analysis page originally produced a 404 after:

`Continue to Configuration`

The route itself existed and the generated URL was correct.

Authenticated inspection proved:

- generic AFA RPC:
  succeeds
- generic parser:
  accepts
- B&W configuration RPC:
  succeeds
- B&W configuration parser:
  accepts

Root cause:

a stale Next.js development route module/manifest.

After route invalidation/recompilation, the identical authenticated request
returned HTTP 200.

The Configuration page was additionally hardened:

- expected unavailable/not-owned `P0002` may map to 404;
- unexpected RPC failures no longer become ordinary 404;
- parser/contract mismatch becomes an integration failure;
- safe server logging contains no secrets or personal document data.

No migration or database-privilege change was required for this correction.

### Verification

Analyzer v6:

- focused repeated-logo/QR tests:
  15 PASS
- complete B&W analyzer file:
  75 PASS
- complete analyzer suite:
  141 PASS
- unrelated Starlette/httpx deprecation warning:
  non-blocking
- rebuilt analyzer runtime:
  healthy
- runtime algorithm:
  `bw-printable-visual-v6`

Database:

- Test 051:
  68 / 68 PASS
- Test 052:
  31 / 31 PASS
- Test 053:
  63 / 63 PASS
- Test 054:
  19 / 19 PASS
- database lint:
  PASS for the latest applicable correction
- application tables:
  exactly 40

Most recent full pgTAP run before Test 054:

- files:
  53
- assertions attempted:
  2,678
- known failure:
  one immutable Test 014 populated-local-state fixture-count assertion
- all other assertions:
  PASS

Test 014 was not weakened.

Legitimate local queue data was not deleted merely to force that assertion
green.

A complete 54-file / 2,697-assertion rerun has not yet been performed after
Test 054.

Application verification for final applicable corrections included:

- TypeScript:
  PASS
- scoped ESLint:
  PASS
- `git diff --check`:
  PASS

### Manual Browser Verification

Confirmed:

- B&W Analysis route loads
- Analysis → Configuration loads after clean recompilation
- Configuration route no longer incorrectly 404s
- historical order branch appears on `/orders`
- historical order branch appears on Order Details
- changing selected branch does not change the old order branch
- changing selected branch does not hide historical orders

The complete expanded fresh-browser v6 document corpus was not fully repeated
for every previously named sample after v6.

That remains a pre-merge/pre-deployment QA item.

### PayMongo Regression State

The Registered-Customer PayMongo TEST workflow had already been human-verified
before the Cloudflare tunnel was later closed.

That verified flow included the trusted signed-webhook finalization boundary.

The later B&W analyzer, Configuration-route, and order-branch-display changes
did not alter the PayMongo authority architecture.

Cloudflare was therefore not reopened merely to repeat unchanged payment
behavior.

### Deployment Boundary

B&W remains intentionally isolated on:

`module-bw-print`

It has NOT been merged into:

`database-architecture`

It has NOT been deployed to:

Vercel staging

It has NOT been remotely migrated to:

hosted Supabase

Until August 29, 2026, unless explicitly changed by the human Technical Lead:

- do not merge `module-bw-print` into `database-architecture`;
- do not push B&W source to `database-architecture`;
- do not replace the current Vercel staging state;
- do not perform remote Supabase B&W deployment.

The currently deployed Book Binding staging state must remain unaffected.
