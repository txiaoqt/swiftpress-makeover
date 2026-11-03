# Separate retention row-lock correction investigation

Human authorization: **“Authorize separate additive correction investigation.”**
This authorizes the investigation and disposable local experiments reported here.
It is not treated as approval to install a correction, change Package 1 source,
close Git, deploy, change a hosted database or activate cleanup.

**Investigation outcome: a narrowly scoped additive policy is a viable correction
candidate for Architecture review. No production migration was created. Combined
integration remains blocked until the correction is reviewed, authorized and
implemented.**

## Confirmed cause and proposed scope

The unchanged retention trigger performs `SELECT ... FOR UPDATE` as
`swiftpress_function_owner`. A Registered Customer's locked quotation is visible
through SELECT policies, but its row was excluded from that owner's UPDATE USING
policies. PostgreSQL applies both SELECT and UPDATE row visibility to a locking
SELECT. The trigger therefore sees no parent and raises 55000 when an authorized
payment RPC inserts a payment. This occurs with cleanup controls OFF.

The candidate in `registered-lock.sql.proposal` adds one policy for the existing
NOLOGIN owner, allowing a lock only when all of these conditions hold:

* The row is Registered, has a customer, has no Guest session, and is not Manual.
* Its quotation/configuration is locked.
* The caller is the active owning Customer, the assigned active Branch Admin, or
  an active Super Admin, using the existing protected authorization helpers.

Its `WITH CHECK (false)` does not grant a new update outcome. Service context
continues using existing policies. The candidate changes no existing policy,
role, column grant, function body, function metadata, deadline, financial amount,
payment retry contract or cleanup control. It does not give browsers the owner
role or direct table access. Manual rows and unlocked drafts are excluded.

This is a proposed policy, not a signed migration or universal authorization
acceptance. Existing Guest, Manual and unlocked-row paths remain under their
original contracts; this investigation addresses the reproduced locked Registered
parent failure. Historical Registered rows without a locked configuration are
outside the candidate's new lock surface and require separate evidence if relevant.

## Why the policy composition was examined

`WITH CHECK (false)` on a new permissive policy is not sufficient by itself:
permissive policies combine with OR. The catalog capture contains all nineteen
existing policies for this owner on `order_submissions`, including the restrictive
Manual policy. Its only UPDATE column grants are `branch_id`, `branch_locked_at`,
`id` and `status`, with no table-wide UPDATE grant.

For the candidate's newly lockable **non-service** rows, every existing positive
WITH CHECK requires at least one condition that cannot be met: NULL configuration
lock, Manual origin, Guest/Walk-in identity, or service context. None of those
discriminators is writable by this owner. Changing an already writable ID, branch
or status cannot turn such a row into an accepted update. Existing service and
Manual update envelopes are not enlarged by this policy's predicate.

That reasoning depends on the exact captured policy set and column grants. An
approved migration must guard those prerequisites, retain the restrictive Manual
policy, and verify original policy/function/grant metadata after installation.
The short `.proposal` file is deliberately not presented as deployment-ready SQL.
The implementation package should add these guards and permanent regression
coverage before any acceptance decision.

PostgreSQL's documented rules for locking SELECTs, UPDATE checks and permissive
policy composition support this analysis:
[PostgreSQL 17 CREATE POLICY](https://www.postgresql.org/docs/17/sql-createpolicy.html).

## Local verification

`probe-results.json` records **80 observations**, five operations across eight
caller contexts, both before and with the proposed policy. Expected outcomes are
asserted by `probe.mjs`. Calls execute with session user **authenticator** and the
normal authenticated/anonymous/service role, through temporary probe functions
owned by the same protected owner. Installer-only historical SELECT/lock policy
exceptions therefore cannot produce a false authorization pass.

| Caller | Original parent lock | Proposed parent lock | Payment creation |
|---|---:|---:|---|
| Active owning Customer | 0 rows | 1 row | Original 55000; proposed success |
| Foreign Customer | 0 | 0 | Rejected in both |
| Assigned active Branch Admin | 0 | 1 | Registered-customer payment RPC still rejects staff |
| Admin assigned to another branch | 0 | 0 | Rejected in both |
| Active Super Admin | 0 | 1 | Registered-customer payment RPC still rejects staff |
| Anonymous | 0 | 0 | Rejected in both |
| Service | 1 | 1 | Customer-only payment RPC still rejects service |
| Inactive owning Customer | 0 | 0 | Rejected in both |

For all newly lockable authenticated contexts, direct owner attempts to expire,
change status, or change the locked parent ID reject with 42501. The unchanged
service expiration authority remains accepted in a subtransaction that is forced
to roll back. The matrix asserts **no newly accepted direct owner mutation**.
All test payments are synthetic database rows; no PayMongo API is called.

The main matrix is entirely rollback-only. Complete function, policy and role
membership snapshots and fixture row counts match before and after each run.
Temporary probe functions and their test-only grants do not persist.

`concurrency-results.json` establishes real multi-session locking:

* With a service-authorized session holding the parent lock, the original
  customer probe returns zero rows.
* With the candidate, the customer instead reaches that parent and waits, then
  receives **55P03** at the synthetic 250ms lock timeout.
* After the holder commits, the customer locks one row.

This test uses the dedicated network-isolated
`swiftpress_retention_lock_investigation` database, copied from the existing
disposable race fixture. Multi-session DDL visibility requires committing the
test policy in that database only; it is removed in a finally block. The final
check finds zero candidate policies and disabled controls. No candidate policy
is installed in the primary Package 2 database or the Package 1 proof database.
The holder uses an ephemeral protected-owner function: no table grant was added
to service_role to accommodate the test.

An initial concurrency harness could not exercise a concurrent uncommitted policy
because CREATE POLICY waited on the holder's relation lock. Only that test's
blocked statement was canceled; its transaction rolled back and its read-only
holder committed. The final test uses the isolated committed-schema procedure
above and passes. No unrelated session/container was stopped.

## Permanent regressions and the clock-sensitive fixture

The permanent SQL source files are unchanged. Proposed policy installation and
financial-helper fixture grants are wrapped in the test transaction and rolled
back afterward.

| Test | Candidate result |
|---|---|
| 256 trusted retention | **88/88** |
| 257 Manual absolute expiration, serial timing comparison | **49/49** |
| 216 installment lifecycle and payment finality | **38/38** |

The unmodified Test 216 previously aborted at initial payment creation. With the
candidate, its complete 38-assertion plan passes, including its financial and
finality checks. No amount, installment formula, payment RPC or test assertion
was changed to produce this result.

The first Test 257 run with other investigation work active produced 43 passing
and six failing assertions. Its eight-second future deadlines had elapsed before
the coordinator/before-deadline assertions; additional Manual rows were correctly
due and already expired when later checks ran. Those raw failures are retained in
`regression-results.json`. No clock, creation date, deadline, sleep or assertion
was widened to make the test pass.

The follow-up serial comparison adds only two diagnostic SELECT observations to
the in-memory test execution, leaving every permanent assertion unchanged:

| Run | Time remaining before coordinator | After coordinator | Result |
|---|---:|---:|---|
| Original policy set | 3.042 seconds | 2.257 seconds | 49/49 |
| Candidate policy added | 4.576 seconds | 4.363 seconds | 49/49 |

`manual-timing-results.json` records the complete TAP and timings. This resolves
the immediate regression concern in the serial comparison; it does not establish
the exclusive cause of host timing variation or prove a performance improvement.
The eight-second fixture remains sensitive to local load. The initial failure
is not hidden or treated as a successful run.

## Preservation and next review decision

The original 63 Package 1 files retain their hashes. All eighteen Package 2
implementation/test files also retain their prior handoff hashes. This turn adds
only investigation artifacts and updates the Package 2 handoff/inventory.
`catalog-before.json` captures the policy/owner prerequisites; the main final
catalog check verifies the original protected RPCs and disabled cleanup controls.

Recommended Architecture scope, if approved: one guarded additive migration
after the two Package 1 migrations and Package 2 migration, adding this narrowly
scoped lock policy; one permanent regression test for the role/mutation matrix
and normal payment creation; preservation checks for existing policies, grants,
function metadata and Manual restrictions; and targeted retention/payment/race
verification. No Package 1 file rewrite is needed.

Approval to implement that separate correction is still required. The successful
proposal experiments do not change the current combined integration status:
**not ready while the original installed local contract retains the defect**.
