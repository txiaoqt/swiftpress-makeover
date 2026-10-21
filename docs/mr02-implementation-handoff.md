# MR-02 local implementation handoff

Date: October 10, 2026 (Asia/Manila). Role: Codex SOL.
Status: local implementation complete; submitted for Architecture review.
No Architecture acceptance, independent verification, Git closure, integration,
production acceptance or deployment is claimed.

## A. Baseline and complete source delta

Worktree: `D:\CAPSTONE\swiftpress-mr02-standardized-pricing`.
Branch: `module-mr02-standardized-pricing`.
Initial and final HEAD: `81e8b62d1cf05fe45c73a6e52ef306388c9d678d`.
Starting index/worktree: clean. Starting divergence from
`origin/database-architecture`: `0/0`.

Human Gate A/B approval authorized three conceptual groups, six independent
Base/Surcharge pairs, and twelve editable monetary inputs. Existing paper-size
selectors remain Short, A4, Long and A5. A4 is shared across applicable stocks.

Modified files:

- `app/guest/order/draft/[submissionId]/analysis/page.tsx`
- `app/order/draft/[submissionId]/analysis/page.tsx`
- `app/super-admin/configuration/page.tsx`
- `components/super-admin/global-configuration-management.tsx`
- `lib/order/registered-customer-colored-print.ts`
- `lib/order/registered-customer-colored-print.test.mjs`
- `services/file-analyzer/app/models.py`
- `services/file-analyzer/app/orchestrator.py`
- `services/file-analyzer/app/supabase_gateway.py`

Added files:

- `app/super-admin/configuration/standard-pricing-actions.ts`
- `components/super-admin/standard-pricing-groups.tsx`
- `lib/super-admin/standard-pricing.ts`
- `lib/super-admin/standard-pricing-loader.ts`
- `lib/super-admin/standard-pricing.test.mjs`
- `services/file-analyzer/app/processors/colored_print_v7.py`
- `services/file-analyzer/tests/test_colored_v7.py`
- `services/file-analyzer/tests/test_mr02_policy_capability.py`
- `supabase/migrations/20261010120000_mr02_standardized_pricing_groups.sql`
- `supabase/migrations/20261010121000_mr02_colored_v7_commercial_policy.sql`
- `supabase/migrations/20261010122000_mr02_consistent_document_pricing_reads.sql`
- `supabase/tests/database/210_mr02_standardized_pricing_groups.test.sql`
- `supabase/tests/database/211_mr02_colored_v7_commercial_policy.test.sql`
- `docs/mr02-implementation-handoff.md`

No Git staging, commit, merge, rebase, reset, push, branch creation or worktree
creation occurred. No applied migration was edited. No hosted Supabase mutation,
Azure/Vercel deployment, payment-provider request or environment-file change
occurred. No package manifest or lockfile change occurred.

## B. Requirement coverage

| Requirement | Implementation and focused evidence | Status |
|---|---|---|
| Three groups; six independent pairs; twelve money inputs | Group RPCs, strict six-selector parser and grouped UI; Test 210, ten pricing-parser tests | Implemented |
| Approved initial amounts and arithmetic | 120000 migration validates all original seeded vectors before any activation; versions only the ten changed rates; Test 210 | Implemented locally |
| Paper-size distinctions, shared A4 stock selector | Four independent Colored selectors use existing size/tier identities; independent saves in Test 210; all sizes and A5 C2S configuration in Test 211 | Implemented |
| PostgreSQL amount authority | Browser submits Base/Surcharge, approval flag and expected-state evidence; SQL derives every authoritative tier | Implemented |
| Precision, nonfinite/negative rejection and overflow | Currency validation and native numeric(12,2) bounds; Visual uses two steps, other groups three; Test 210 | Implemented |
| Atomicity, concurrency, stale requests and no-op history | Existing exclusive configuration advisory key; full ID/amount/flag expected-state comparison; changed rows only; Test 210 and real two-session PT409 experiment | Implemented |
| Consistent multi-page pricing reads | Shared lock on the same key in common B&W and both Colored engines; Test 211 and catalog source assertions | Implemented |
| Existing provisional/promotion semantics | Existing promotion RPC remains unchanged; group save sets explicit provisional state; token includes every current approval flag | Preserved |
| Transactional staff events | Existing notification snapshot/emitter called once around atomic group mutation; Test 210 proves no-op/failure silence and all three typed old/new changes | Preserved |
| Ordinary native black-text exclusion | V7 uses V5's text-suppressed visual count, never adds excluded text to numerator; mixed/text/overlay tests | Implemented |
| Black text-only B&W Base pricing | V9 native_lines and supported paragraph-gap union; approved 20/35/50 policy; Test 211 Minimum/Quarter/Half/Whole and Python V9 parity | Implemented |
| All visual colors, including grayscale/monochrome | Separate commercial mode routes to Colored size-specific tier; preserves physical classification; Tests 211 and V7 Python | Implemented |
| Mixed page charged once; no Low/High or logo surcharge | Early V7 page-charge branch inserts one base component and skips old surcharge path; Test 211 | Implemented |
| Truly blank zero; tiny nonblank not free | Blank companion fixed-zero row; tiny visual Minimum; text with zero-rounded base still B&W Minimum; Test 211 | Implemented |
| Coverage boundaries and whole-page denominator | Unchanged 17.29/26.73/40.97 boundaries; full canonical rendered denominator; Python boundary/overlap/rotation/canonical DOCX tests | Implemented |
| Hidden content/OCR and raster evidence safety | Reuses established V5 text suppression and V9 native evidence; no OCR or image segmentation introduced | Implemented within existing evidence contracts |
| Physical CMYK and inventory isolation | Original V5 black_coverage_pct, colored_coverage_pct and production classification retained; dedicated commercial fields; physical equality tests | Preserved |
| Registered/Guest completion, configuration, cost and locked preview parity | Both protected completion paths, both costing engines, configuration readers/setters and Proceed paths; Test 211 | Implemented |
| Historical V4/V5/V6 interpretation and locked references | Original processors/tests unchanged; original cost branches retained; locked version validators extend with exact V7 pairing; Test 209 | Preserved |
| Mixed historical/new unfinished analyses | Reject before deleting/replacing costs; no silent old reanalysis; Test 211 | Explicitly fail closed |
| UI compatibility-row removal | Individual Standard Pricing editors/filter removed; Low/High excluded from provisional management; identities and active historic data retained | Implemented |
| Fixed logo and blanks | Fixed B&W rows displayed within B&W Base presentation; Colored blanks within Colored group; SQL fixed-row protection retained | Preserved |
| Customer-safe labels | V7 labels distinguish black text and visual coverage; historical labels remain; malformed V7 routing/numbers rejected | Implemented |
| App/database compatibility | Missing new RPC codes only produce unavailable/legacy capability; malformed present responses and other errors fail closed; capability tests | Implemented; rollout gate below |

## C. Database safety and contracts

The migrations are additive development artifacts for disposable local testing.
They add no application table: the public base-table contract stays exactly 41.
The first two tier rows encode each Base/Surcharge pair; the remaining rows are
validated against the formula. No convenience configuration table was added.

New signatures:

```sql
public.swiftpress_standard_pricing_group(text, public.paper_size) returns jsonb
public.get_super_admin_standard_pricing() returns jsonb
public.replace_super_admin_standard_pricing_group(
  text, public.paper_size, numeric, numeric, boolean, jsonb
) returns jsonb
public.swiftpress_colored_v7_evidence_valid(jsonb, numeric, text) returns boolean
public.get_file_analyzer_colored_commercial_policy() returns text
```

The pricing functions belong to `swiftpress_super_admin_configuration_owner`.
Only authenticated users have EXECUTE on the two admin-facing pricing RPCs;
each independently requires an active Super Admin. Internal group reads are
not exposed to anon/authenticated/service_role. The V7 evidence helper belongs
to `swiftpress_colored_cost_owner`, with narrow dependency EXECUTEs for the
existing completion/Registered costing owners. The capability belongs to
`swiftpress_file_analysis_owner`, with service-role-only EXECUTE.

All new functions use SECURITY DEFINER and fixed `search_path=pg_catalog`.
Existing function identities, owners, ACLs, volatility, configuration,
argument types and result types are captured and compared transactionally.
The separate Registered analysis reader retains its actual final owner,
`swiftpress_function_owner`, established by the August 30 owner correction.
Temporary CREATE/SET authority is explicitly removed, preserving pre-existing
ADMIN-only Supabase grants. No permanent owner membership or schema privilege,
new RLS policy, browser table grant or direct customer mutation was introduced.

The old individual-rate RPC keeps its signature/security/notification contract,
but rejects group-managed tiers. Fixed blank/logo protection and legacy
compatibility identities remain. The existing promotion RPC is unchanged.
Expected state includes every rate ID, amount and provisional flag; a stale
submission uses PT409. No application SQLSTATE 40001 was introduced.

Group saves retain inactive prior versions and every historical rate reference.
No saved order, locked quotation, payment, analysis, inventory row or ledger is
repriced or rewritten by the migrations. No-op saves create neither rate history
nor operational notifications. Provisional-only changes retain the established
notification snapshot policy.

The new initial-default activation first checks every active seeded sequence
and its approved flag. Any customized/missing/inconsistent state aborts the
whole transaction. This is not a hosted customization migration. Local initial
activation does not fabricate a Human-origin staff event; later protected
operational saves use the existing transactional event emitter.

All 185 previously tracked migration blobs match HEAD using repository-aware
`git hash-object --path` normalization. No existing migration write occurred.
Frozen permanent Tests 207/208/209 were not edited.

## D. Commercial evidence and versioning

New algorithm: `colored-printable-color-v7`.
New policy: `colored-v7-mr02-visual-only-bw-text-v1`.
New calculation snapshot version: 7.

For V7, let Q be the qualifying rendered count after eligible native near-black
text suppression, X the excluded native-text count, and W the original exact
white count. The commercial visual percentage is:

```text
round_half_up(100 * Q / (W + Q + X), 2)
```

The denominator stays the complete canonical page. Q is not a sum of overlapping
region areas; it is the established text-suppressed render count. X is never
added back to the visual numerator. Native colored text and visible raster
content retain established qualification. Raster letters are visual content;
no claim of perfect image/text separation is made. Uncertain visual evidence
stays conservatively in Colored pricing.

When Q is positive (even if the rounded percentage is zero), or color evidence
is uncertain, the page uses one Colored rate at its selected paper size. For
conclusively ordinary black text only, V7 uses exactly V9's native line and
supported paragraph-gap union over full page area and the approved 20/35/50
Base policy. Genuine blanks use the fixed zero row. The evidence helper checks
policy, routing, tier, count partition, percentage and text-tier consistency.

`page_classification`, legacy `pricing_family` and physical coverage retain
production/physical meaning. `commercial_pricing_mode` and
`commercial_pricing_family` carry the new monetary route separately. This avoids
routing monochrome ink consumption through a color-only physical contract.

Historical V5/V6 cost branches remain. Mixed V5/V6 snapshots remain supported
as before. A draft combining historical analyses with V7 fails closed before
cost-item deletion; no automatic historical reanalysis was authorized or added.
Already locked old snapshots retain original amounts and IDs.

Payment-function source changes only extend lawful snapshot-version admission.
No provider signing, provider evidence, amount matching, payment transitions,
branch authority, queues, claims or release behavior was changed.

## E. Actual focused verification

Project dependencies: `npm ci --no-audit --no-fund` completed from the existing
lockfile. No new dependency was added. npm reported blocked optional install
scripts for sharp/unrs-resolver; no script approval or package change was made.
Installed Next.js `use-server.md` and `revalidatePath.md` were read before app
edits. The React component review skill was used for accessibility/state checks.

| Check | Actual result |
|---|---|
| TypeScript, `node node_modules/typescript/bin/tsc --noEmit` | PASS |
| Targeted ESLint across changed app/components/contracts | PASS |
| `git diff --check` | PASS; Git separately notes future LF/CRLF normalization on the appended JS test |
| Node tests: pricing parser, Colored contract and customer page-cost adapter | 77/77 PASS |
| Historical analyzer files: `test_colored_v6.py`, `test_bw_v9.py` | 76/76 PASS |
| V7/capability/gateway/orchestrator files | 65/65 PASS |
| Test 210 | 49/49 PASS |
| Test 211 | 232/232 PASS |
| Frozen Test 208, explicit original historical monetary fixture | 144/144 PASS |
| Frozen Test 209, current MR-02 database | 86/86 PASS |
| Frozen Test 207, current MR-02 database | 243/247 PASS; four preserved expectations differ, detailed below |
| Real concurrent group mutation | One COMMIT; competing identical-state request rejected with PT409; approved defaults restored afterward |
| Existing migration identity check | 185 checked, zero differences |

Executed command forms:

```powershell
node --test --test-isolation=none lib/super-admin/standard-pricing.test.mjs lib/order/registered-customer-colored-print.test.mjs lib/order/customer-page-costs.test.mjs
node node_modules/typescript/bin/tsc --noEmit
node node_modules/eslint/bin/eslint.js <changed TS/TSX paths>
```

Python tests ran in an ephemeral, network-disabled existing MR-01 analyzer image,
with this worktree's analyzer source mounted read-only:

```text
python -m pytest -p no:cacheprovider tests/test_colored_v6.py tests/test_bw_v9.py -q
python -m pytest -p no:cacheprovider tests/test_colored_v7.py tests/test_mr02_policy_capability.py tests/test_gateway.py tests/test_orchestrator.py -q
```

Database checks used `psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -f`
inside a network-isolated disposable PostgreSQL container, copied from the
local synthetic MR-01 QA baseline with role passwords excluded from the dump.
The new migrations replayed in order. The final currency-scale/two-step Visual overflow
correction was also refreshed and tested in that disposable environment.
Original QA containers/databases were not reset or mutated. Two isolated test
cluster bootstrap attempts failed on role/grantor conflicts before schema
restore; matching Supabase's bootstrap owner resolved the environment issue.
All test containers are stopped after evidence capture, with artifacts retained.

Test 208 ran with a separate BEGIN/preamble restoring its original synthetic
current prices before the unchanged test, followed by that test's ROLLBACK.
This preserves its historical monetary proof and does not claim its old prices
are MR-02's new defaults.

Test 207's preserved failures:

- Assertions 46/47 expect old Half PHP 4.00; approved MR-02 returns PHP 4.50.
- Assertion 48 expects old Whole PHP 5.00; approved MR-02 returns PHP 6.00.
- Assertion 228 freezes payment-function hash
  `21dcc18a766a9dbe26fe2cfdc032cea8`. The pre-MR-02 local V6 baseline already
  produces `a1fb12d723290ec53a7221157d933553`; MR-02's explicit V7 admission
  produces `a0906d243b2fdbdf71f60f226a53a8b4` in the tested copy.

No permanent assertion was weakened to remove those differences. Architecture
must classify the superseded checkpoint expectations. No all-tests-pass claim
is made for Test 207 or the repository-wide suite.

Earlier development failures were corrected and retested: narrow owner SELECT
columns in default activation; evidence-validator CASE syntax; actual reader
ownership; Windows CRLF matching in the lock-only patch; UI integration typing;
Unicode presentation encoding; and a paragraph fixture that initially created
separate text runs. The first V7 run was 54/55 on its combined selection; the
corrected focused selection is 65/65. The initial Node parallel-process command
hit sandbox EPERM; supported `--test-isolation=none` completed the tests.

Logs, dump and development helpers remain ignored under `node_modules/`.
No baseline dump, credentials, customer artifact or secret is included in this
tracked handoff.

## F. Review findings and future controlled activation

No unresolved local implementation defect is identified by these focused
checks. Architecture review, browser QA and independent verification remain
pending. The preserved Test 207 expectations need reviewer classification.
No production build, exhaustive browser/payment campaign, full database suite,
benchmark sweep or hosted integration test was run. Final comprehensive
MR-02 + MR-08 hard verification remains expressly deferred until MR-08.

Future rollout requires Human-controlled read-only verification of hosted active
rates, IDs, flags and protected metadata. The local seed guard must not be
removed or broadened merely to apply over unknown custom rates. Any differing
hosted monetary state requires explicit activation approval and a reviewed
forward-only activation strategy; this package does not authorize that action.

Controlled sequence for review, not executed:

1. Verify hosted active pricing and inventory/owner compatibility read-only.
2. Deploy the compatible application and worker under separate Human authority.
   Before the database capability exists, Standard Pricing management reports
   unavailable and the worker continues V6 only for missing RPC codes
   PGRST202/42883. Other errors/malformed present responses fail closed.
3. Coordinate a Colored admission/worker drain for the database activation
   window. Apply all three approved additive contracts in order only after
   monetary validation. Keep V7 work paused until the complete contract,
   including the shared pricing-read lock, is installed.
4. Resume the new worker. Its service-role capability probe selects V7 on normal
   claims; no timer, polling service, retry loop or environment file is added.
5. Verify new Registered/Guest analyses, size-specific pricing, configuration
   events and old locked snapshots in Human browser QA. Identify unfinished
   mixed-policy drafts: they remain fail-closed and require an explicit Human
   handling decision rather than automatic reanalysis or silent repricing.

The local package is ready to be reviewed as a bounded MR-02 delta. This document
is implementation evidence, not Architecture approval or deployment acceptance.

## Final repository state

Final `git status --short` (all changes remain unstaged):

```text
 M app/guest/order/draft/[submissionId]/analysis/page.tsx
 M app/order/draft/[submissionId]/analysis/page.tsx
 M app/super-admin/configuration/page.tsx
 M components/super-admin/global-configuration-management.tsx
 M lib/order/registered-customer-colored-print.test.mjs
 M lib/order/registered-customer-colored-print.ts
 M services/file-analyzer/app/models.py
 M services/file-analyzer/app/orchestrator.py
 M services/file-analyzer/app/supabase_gateway.py
?? app/super-admin/configuration/standard-pricing-actions.ts
?? components/super-admin/standard-pricing-groups.tsx
?? docs/mr02-implementation-handoff.md
?? lib/super-admin/standard-pricing-loader.ts
?? lib/super-admin/standard-pricing.test.mjs
?? lib/super-admin/standard-pricing.ts
?? services/file-analyzer/app/processors/colored_print_v7.py
?? services/file-analyzer/tests/test_colored_v7.py
?? services/file-analyzer/tests/test_mr02_policy_capability.py
?? supabase/migrations/20261010120000_mr02_standardized_pricing_groups.sql
?? supabase/migrations/20261010121000_mr02_colored_v7_commercial_policy.sql
?? supabase/migrations/20261010122000_mr02_consistent_document_pricing_reads.sql
?? supabase/tests/database/210_mr02_standardized_pricing_groups.test.sql
?? supabase/tests/database/211_mr02_colored_v7_commercial_policy.test.sql
```
