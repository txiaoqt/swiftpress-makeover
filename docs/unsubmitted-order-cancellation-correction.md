# Unsubmitted Registered and Guest cancellation correction

Human authorization: December 7, 2026. Implemented locally on `system-reliability-correction`. This is implementation evidence for Architecture review, not an Architecture approval, hosted migration, Git closure or deployment.

## Behavior implemented

Unpaid, unsubmitted Registered and Guest setups accept explicit cancellation, including the payment stage. Registered logout preserves the Human-approved account-wide cancellation rule. Closing a tab/browser is a hint: the existing 15-minute participation grace protects refresh, background/BFCache and other active tabs/devices. Each document has its own participant generation. The last lease expiry permits server-side abandonment without depending on delivery of a browser close event. There is no closed-draft recovery UI.

The payment-stage Registered layout now retains participation. Guest setups receive equivalent participation plus the existing confirmation dialog for explicit cancellation. A closed setup cannot resume. Submitted Guest cash/counter-GCash orders, confirmed/submitted orders and successful payments remain protected. Balance-payment admission on submitted orders remains available.

## Database and payment authority

Additive candidate: `supabase/migrations/20261207134216_cancel_unsubmitted_customer_order_sessions.sql`. No applied migration was edited. The current 43-public-table baseline is preserved. Three RLS/FORCE-RLS tables in the private `swiftpress_customer_exit` schema hold sessions, participants and original checkout-dispatch evidence. Existing protected owners retain authority; app roles have no private-table access. Existing function metadata and role memberships are checked before commit. Temporary installer grants are restored.

Guest online selection already creates a linked Pending order before payment. Only this unpaid online shell may close automatically, using the existing closure fields with a narrowly identified automatic cancellation shape; no Human actor is fabricated. Submitted counter orders remain protected. Existing Guest tracking engines exclude closed orders.

Cancellation intent fences stale commercial writes and analysis persistence. Finalization, checkout reconciliation and the signed payment dispatcher serialize on the same submission row. Queued/processing analysis is retired after confirmed cancellation without inventing Storage writer finality. A callback winning unresolved cancellation completes through existing finalizers. A receipt arriving after cancellation uses existing exceptional-receipt accounting without reopening production. Provider reads never mark payment successful; signed callbacks retain that authority.

Checkout requests are journaled before dispatch. Definite local configuration/provider rejection is distinguished from a lost response. Known checkouts are retrieved, expired, and independently retrieved again. Ongoing/unknown payment state prevents cleanup. An external checkout handoff receives a four-hour abandonment allowance; active in-app participants continue their ordinary lease. Explicit cancellation still initiates safe reconciliation. PayMongo keys expire after 24 hours, so original request replay is restricted to a conservative 23-hour window. Reconstructed legacy requests are never replayed. Unresolvable provider state stays pending for reconciliation rather than being declared unpaid. No PayMongo setting was disabled or changed.

Payment observation is bounded to one setup / at most ten attempts per existing maintenance invocation. Unusually large attempt histories and unresolved legacy lost responses remain retained for review; they are not deletion authority. No new cleanup scheduler was added. Existing maintenance activation switches remain in force.

## Storage cleanup

Confirmed cancellation enters the existing retention/discovery/cleanup authority for originals, previews and managed derived objects. Prior blanket payment/configuration-lock protection is bypassed only for a confirmed cancellation with noncollectible attempts. Ownership, shared-reference, exact object/version, writer closure, dispatch and absence safeguards remain. Claimed/dispatched destructive authority is never reset. Legacy Guest signed capabilities retain their existing conservative 24-hour cleanup horizon.

Cancellation acceptance is not physical deletion. Files become removable only after provider and writer finality are established. Permanent payment/order evidence is retained. This implementation performed no hosted order cancellation, provider transaction or customer file deletion.

## Local verification

- Permanent Test 311: **85/85** focused database assertions. Covers all five Registered and four Guest service admissions, explicit/automatic cancellation, payment-stage behavior, cash/counter-GCash protection, stale generations, multiple participants, account-wide logout, cross-account/session authority, analysis retirement, uncertain/failed checkout, both callback orderings, late-receipt accounting and retention qualification.
- Independent local PostgreSQL connections: parent-row lock contention aborts the competing operation within its lock budget and preserves the unpaid transaction.
- Existing cleanup worker integration: **4/4** assertions groups pass against the disconnected task database with a deterministic Storage catalog double. Original assertions are unchanged; the ignored harness binds the exact task-owned container/database/label and adds a network-isolation assertion. This is not evidence of real provider physical erasure.
- Production build: **PASS**, Next.js 16.2.10 with webpack, offline service placeholders and the repository font fixture. Build ID and route manifests retained. **440 application source files** matched the isolated build copy. The generated copy was removed after preserving evidence so it cannot affect later TypeScript checks.
- TypeScript: **PASS**. Focused ESLint: **PASS**. PostgreSQL lint of the eleven new PL/pgSQL entry/helper routines: **no findings** after the explicit JSONB literal correction. Complete Node unit inventory: **1,762/1,762 PASS** across 158 files. The four guarded database/worker cases are reported separately above.
- Existing SQL regressions 259, 295, 298, 299, 300, 301 and 304: **133 assertions pass**. Test 301 used the existing transaction-local owner-membership fixture qualification; assertions were unchanged.

Wider database regression limits were compared with the unchanged baseline: Test 256 stops on its old Photo generation fixture; Test 257 on the existing installment-helper permission; Test 260 has the same Ready assertion failure and unavailable local Vault/pgsodium key; Test 293 has the same historical policy-hash mismatch; Test 302 requires an unavailable session-authorization test context. These tests are not reported as passing or silently weakened.

Evidence is under ignored `qa-local-evidence/customer-exit/`, including migration rollback output, baseline comparisons, source hashes, build manifests, concurrency results and integration TAP. The local baseline is a disconnected copy of the qualified 329-migration fixture with the five current December 5 migrations applied; its journal was not rewritten to pretend a raw full-history replay.

## Remaining acceptance boundary

Architecture review and real browser QA remain separate. Hosted application-first/database-second acceptance, actual PayMongo/provider outage recovery, and verified hosted object removal have not been performed for this package. Uncertain provider outcomes must remain retained until their identities/finality can be established. No unrelated reliability, pricing, queue, inventory, service or navigation feature was redesigned.

Provider references: [checkout expiry semantics](https://docs.paymongo.com/docs/payment-channels-key-concepts), [24-hour idempotency retention](https://docs.paymongo.com/reference/idempotent-requests).

## December 8 release preflight

The Human explicitly authorized production deployment on December 8. Read-only hosted checks confirmed the 334-migration baseline, 43 public base tables and exact protected predecessor hashes. The pinned Supabase CLI dry run selected only this additive migration, without seeds, roles or Vault changes. Application deployment must precede database installation.

The existing coordinator runs every 15 minutes. Both application and database physical-deletion controls are OFF. This is an existing safety pause: the exact-version Storage adapter does not qualify the hosted Storage contract. This release preserves that pause and does not enable historical or unrelated deletion. Logical cancellation and payment reconciliation can operate under enabled maintenance, but physical file removal remains an outstanding operational limitation; no claim of cleared hosted Storage is made.

## Hosted application and primary migration

PR #37 merged as `0d3b8b8ceba1928ab4f06dc45b3bf4a72829ce9c`. Its tree exactly matches tested candidate `ce91643`. All three PR workflows passed; the production Vercel build is READY in deployment `dpl_4wGkvxojTeAUWy8YnQPbvyF6y7qA`, serving the public alias. Eight non-destructive live smoke checks passed before and after migration `20261207134216`, which installed through the pinned CLI without seeds, roles or Vault changes. Hosted catalog checks confirmed 335 migrations, 43 public tables, three private FORCE-RLS tables, correct RPC access/owners/search paths, restored installer memberships and no temporary public CREATE grants. Existing physical-deletion controls remain OFF; hosted Storage reports `1.100.1`.

Postflight found an installation backfill gap: the installer had no service-role claims, so protected eligibility readers returned no existing setups. A read-only service-context check found 21 qualifying pre-existing setups. Additive follow-up `20261207162240_backfill_existing_customer_order_sessions.sql` supplies the trusted reader context only within its installer block and restores it afterward. Temporary SET membership follows the existing preservation pattern; permanent memberships are checked unchanged. It inserts missing participation sessions with the existing 24-hour-from-creation / 15-minute-from-installation / longer-active-lease maximum, and leaves existing sessions unchanged. It neither cancels orders nor observes payments nor deletes objects. Eight isolated rollback assertions passed, including no-claims reproduction, actual backfill, active-device lease protection, existing-state preservation, restored claims/role and repeat execution. The already applied migration remains immutable. Follow-up hosted application is reported separately.
