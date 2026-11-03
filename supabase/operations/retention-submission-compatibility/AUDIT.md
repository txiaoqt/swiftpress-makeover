# Trigger compatibility audit — separate creation correction

Local disposable verification only, 2026-11-03. Final decision: **NOT SAFE TO MERGE**.

## Exact creation failure and correction

The current authenticated `create_registered_customer_submission(uuid,text)` RPC
runs as `swiftpress_function_owner`. Its INSERT supplies only id, branch_id,
customer_id, service_code and order_type. The BEFORE INSERT
`retention_absolute_submission` trigger executes the SECURITY DEFINER
`guard_absolute_draft_deadline()` and sets `NEW.expires_at` to
`NEW.created_at + interval '24 hours'`. PostgreSQL then evaluates INSERT RLS.
`order_submissions_protected_owner_insert_registered` still required
`expires_at IS NULL`, so this exact INSERT raised 42501. This is an INSERT
WITH CHECK conflict, distinct from the earlier SELECT FOR UPDATE payment failure.
The active branch was created/invited/onboarded through current protected RPCs.
`failure-before.json` contains the full failing SQL/context and the original
rolled-back trigger counterfactual; `creation-after.json` proves success with
all triggers enabled. No trigger is disabled by the correction.

Migration 164000 ALTERs only that existing policy. It retains every other
predicate and replaces the null-expiry requirement with:

```sql
isfinite(created_at)
AND expires_at = created_at + interval '24 hours'
```

This accepts the trigger's mandatory value rather than giving the caller deadline
control. The function owner cannot INSERT created_at. Its pre-existing expires_at
INSERT grant supports Guest paths and is unchanged; the BEFORE trigger overrides
any supplied expiry. The actual creation API has no timestamp arguments.
RLS runs after BEFORE triggers as documented in PostgreSQL's
[CREATE POLICY contract](https://www.postgresql.org/docs/current/sql-createpolicy.html).

The migration guards the exact predecessor digest
`c6c0a1f1bd8e1a3d193a31cdd49193e7`, RLS/table ownership and ACL, protected owner
properties, owner UPDATE columns and inherited memberships, applicable policies,
protected helpers, Manual authority, previous payment correction, creation RPC
source/owner/ACL, and retention trigger definitions/enabled state. Maintenance and
deletion must be OFF. Nine altered-predecessor experiments and reapplication are
rejected. Installation additionally snapshots and checks all functions/triggers,
role memberships and target column ACLs; the only permitted policy metadata
change is this policy's WITH CHECK. There are no grants, memberships, new
functions or changed trigger bodies. Final catalog comparison verifies 17
retention triggers unchanged, unchanged creation/deadline functions, unchanged
column/table grants and RLS, and exactly one policy difference from this task's
starting database. Both packages and the previous correction retain their hashes.

## Operation matrix

| Operation | Evidence | Result and limits |
|---|---|---|
| Registered creation, all five services | 260 | Actual authorized RPCs succeed; exact 24h deadlines and safe defaults |
| Registered registration/configuration/quote/payment/order/production/release | 260, 259, 216 | Book Binding complete public-RPC workflow, synthetic worker/provider evidence; exact 840.00 amount and one-hour completed deadline |
| Registered cancellation before upload | 262 | Owning Customer succeeds; deadline unchanged |
| Registered uploaded Photo cancellation request | 262 | Actual upload registration and request succeed |
| Registered uploaded Photo/Tarpaulin cancellation finalization | **263** | **Confirmed current source conflict: 6 pass / 4 fail. Service finalizer cannot tombstone expired draft files** |
| Guest creation, all four services | 261 | Actual Guest credential/session/creation RPCs; exact 24h deadlines |
| Guest registration/configuration/quote/payment/order | 261 | Actual public workflow succeeds with synthetic completed analyzer and provider event; 840.00 exact; one order, no customer notification |
| Manual creation, all four services | 261, 257 | Actual assigned/onboarded Branch Admin RPCs; distinct Manual identity, exact 24h deadlines |
| Manual configuration/quote/full counter payment/order/Human abandonment | 261 | Actual protected RPCs succeed; file/analyzer evidence is synthetic; 840.00 exact |
| Manual upload admission | 261 | Correctly rejected while approved exclusive-writer gate is disabled. No accepted writer/model evidence is fabricated; successful managed registration remains unverified |
| Manual automatic expiration and capability/writer handling | 257 | 49/49 serially; service-only authority, immutable audit and unresolved writers preserved |
| Expired drafts, actual/active orders, one-hour completed files, late payment evidence | 256, 257, 259 | All assertions pass; actual order/payment and writer finality protections retained |
| Concurrent payment/expiration parent locks and lost-result recovery | concurrency.json | Real authenticator sessions: lock timeout 55P03, due payment rejection 55000, no expired payment, read-only ambiguous recovery |
| Concurrent creation/disabled cleanup | creation-concurrency.json | Two actual sessions; uncommitted rows invisible; existing branch serialization honored; two distinct explicit creations, exact deadlines, no payments/deletion |
| Analyzer priority/exclusivity/restart/lease recovery | 258 + Python | Required DB 21/21 and 145 distinct Python assertions pass |
| CP03A receipt/reconciliation and cleanup safety | 239, 256, application tests | 34/34 and 88/88; no physical operations; all seven CP03A gates and both retention gates OFF after verification |

This audit does not claim a complete browser/provider or successful managed-upload
workflow, nor universal acceptance of every historical service vertical. The
cancellation finalization failure is a real current-workflow defect, not excused
as a historical fixture mismatch.

## Authorization matrix

| Actor | Registered creation | Locked Registered parent/payment | Manual authority |
|---|---|---|---|
| Active Customer | Creates own safe drafts; cannot pass another owner or mutate status directly | Own parent lock permitted; foreign customer rejected; financial business rules still apply | No new authority |
| Inactive Customer | 42501 | Rejected | No new authority |
| Assigned active/onboarded Branch Admin | Cannot impersonate Customer creation | Existing assigned-branch parent lock only; no direct status/id/expiration mutation | Existing creation/configuration/verified counter-payment/Human abandonment succeeds |
| Other Branch Admin | No new Customer creation authority | No foreign-branch parent visibility | Existing branch scoping retained |
| Super Admin | Cannot impersonate Customer creation | Existing parent visibility; payment business authority unchanged | No additional Manual authority granted |
| Guest/anonymous | No authenticated Registered creation capability | No Registered parent/payment authority | No Manual capability |
| Service request | Cannot invoke browser creation RPC; existing bounded maintenance paths retained | Existing lease/recovery/expiration authority only | Dedicated expiration owner and restrictive policies unchanged |

Permanent 259 covers the foreign Customer/other-admin/anonymous/service lock matrix
and rejected owner mutations. Permanent 262 covers current creation role checks,
inactive branch/customer rejection, direct status rejection, immutable creation,
nonextendable deadlines and unchanged metadata/memberships. Exact TAP is retained.

## Remaining failure and required Architecture proposal

A current Customer creates/uploads a Photo or Tarpaulin draft and requests
cancellation. The request correctly changes its status to expired. The service-only
`finalize_registered_customer_active_order_cancellation(uuid)` then executes:

```sql
UPDATE public.order_files
SET deleted_at = COALESCE(deleted_at, clock_timestamp()),
    deletion_reason = 'active_order_canceled', retention_delete_at = NULL
WHERE submission_id = p_submission_id AND order_id IS NULL;
```

The unchanged retention guard locks the parent, sees expired and no actual order,
and raises 55000 at its expired-admission branch. Test 263 reproduces this through
current onboarded branches and actual creation/registration/request RPCs. No
function/trigger was disabled to obtain that reproduction. Both failed finalizer
calls roll back, leaving their files untombstoned; the test outer transaction also
rolls back. The original Test 180 first fails during fixture seeding without a
service request context. Supplying only that context in the rolled-back harness
reveals the same real finalizer failure; that comparison is retained separately.

**Do not simply whitelist this tombstone in the trigger.** The current application
`lib/order/registered-customer-active-order-cancellation.ts` calls this finalizer,
parses its bucket/path output and invokes `admin.storage.from(bucket).remove(paths)`.
It has no exact-generation Storage deletion contract. Allowing the finalizer to
succeed would make that legacy physical deletion path reachable. That conflicts
with the approved disabled-deletion and exact-generation authority boundaries.

Architecture should approve a separate cancellation/retention compatibility package:

1. Route accepted cancellation closure into the existing durable CP03A/retention
   authority, retaining parent serialization, actual-order/payment/writer checks,
   exact object identity and uncertainty handling. Do not create another lifecycle.
2. Replace the application's legacy path-only removal with durable pending cleanup
   and truthful recovery state. With deletion disabled, cancellation may complete
   logically while physical cleanup stays pending; it must never dispatch removal.
3. Define the smallest authorized metadata-closure transition. If a retention guard
   exception is needed, guard exact predecessor source/owner/ACL and permit only
   the reviewed closure fields under existing authority; admit no new artifact,
   financial mutation or writable deadline. Review finalizer side effects on
   analysis/page evidence rather than allowing them wholesale.
4. Pass Test 263, affected analyzer cancellation tests, late-evidence and writer
   races, 256/257/258/259, and a complete managed Manual upload path with separately
   approved writer-model evidence. Keep all hosted/destructive controls OFF.

No cancellation finalizer, retention guard or application deletion path was changed
in this task. The successful creation-policy correction is separately reviewable;
combined integration remains blocked.
