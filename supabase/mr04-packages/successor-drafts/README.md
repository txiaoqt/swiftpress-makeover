# MR-04 successor drafts

These files are source-complete forward-only successor candidates. They are intentionally outside every `migrations` directory and have no migration version, so Supabase tooling cannot select or apply them as migrations.

`mr04_full_approval_only_atomic_decision.sql` requires the protected `atomic-v1` decision and transfer-notification contracts produced by the corrected-initial MR-04 lineage. Before release, the integration owner must verify the effective database history, reconcile any historical lineage, assign an approved unique version, place the reviewed bytes in the selected migration sequence, and run provisional transfer Test 240 in an authorized isolated database after final identity approval.

`mr04_request_created_notifications.sql` implements approved `MR04-NOTIFY-REQUEST-V1` from the committed `requested` event. It requires the effective request/event schema, `staff_notifications`, `swiftpress_notification_owner`, its existing table policies/grants, and the recipient uniqueness constraint. It must precede the MR-05 notification Broadcast successor so request-created rows also produce invalidations. Its relative order with the full-approval decision successor is independent after both share the effective MR-04 notification baseline; package them before MR-05 notification Broadcast.

Phase 2 corrections retain the original historical packages unchanged. The decision candidate now guards exact atomic/notification source hashes, adds shared operation/transaction identifiers to both ledger rows, persists the insufficient-stock rejection reason, and emits detailed decision notifications to active Super Admins as well as eligible Branch Admins. Super Admins retain oversight only. Request notifications include both branch names, item, selected quantity/unit and requested status; zero eligible recipients do not block the request. Temporary owner memberships are restored without deleting existing ADMIN-only authority.

Feature Test 240 (provisional; historically Test 231) has corrected writable Auth fixtures and performs protected staff-table inspection only after RESET ROLE. Its local number was confirmed unused across 99 examined refs but remains unallocated by reservation authority; production `231_walk_in_colored_release_visibility.test.sql` must be retained unchanged. The 40-check rollback probe is a synthetic PostgreSQL source test, not a selected-lineage Supabase replay or concurrency acceptance.

## Approved mandatory remarks and decision attribution

`mr04_request_remarks_and_decision_notifications.sql` implements the Human-approved
reason-bearing request API and requesting/destination-branch attribution for
Super Admin decision notifications. It follows the selected effective MR04
lineage, `mr04_full_approval_only_atomic_decision.sql`, and the accepted
`mr04_request_created_notifications.sql`; place it before MR05 operational and
notification Broadcast successors, then the Guest ACL precondition and unchanged
Guest Broadcast successor. All candidates remain unversioned pending authority.

The exact accepted predecessor body fingerprints are request `4a1cdfe260f8bb291387031f54974d3e`,
decision producer `1c03ef03f99ab03f95e8fc99f843084e`, and request-created producer
`5ee9c0a76c9fc3a6c2cc876495d8262a`. The new six-argument request validates trimmed
1–200 character remarks and writes the existing immutable requested event's
`reason`. Same-ID retries require the same normalized reason and details.
Existing five-argument function source/history remain, but browser execution is
revoked to close the no-reason bypass. Only its existing owner retains internal
authority. No historical requests or notifications are rewritten. Existing
authorized history readers display the reason without a new API/table.

The decision producer changes only the Super Admin `branch_id` expression from
fulfilling/source to requesting/destination. All eligible recipients, actor
exclusion, rich payload keys, transactional and replay behavior remain. The
accepted request-created producer and its actual-owner 42501 installation repair
are unchanged. Temporary memberships and schema CREATE are restored exactly;
the successor rejects unexpected source/security/ACL drift. Remote draft bytes
and their obsolete guards were not adopted.

### Coordinated release cutover — prepare only, do not execute

This contract cannot be activated through an ordinary rolling app/SQL deployment.
The new app does not fall back to the no-reason API; missing RPC codes fail closed
with an explicit unavailable result. Do not deploy it to active traffic while the
database offers only the old RPC, or restrict the old RPC while old clients can
still submit requests.

Before Phase6, the Human must approve a maintenance/quiescence mechanism covering
all application instances, existing browser tabs/direct request-RPC callers and
in-flight requests. Prepare/validate artifacts first. Then stop stock-request
submission traffic and drain old calls, keeping the old application inactive;
apply the approved allocated SQL, verify six-argument behavior and five-argument
denial, switch every application instance to the approved six-argument caller,
verify the paused environment, and only then resume request traffic. No interval
may expose either incompatible app/schema pair to active callers. If complete
quiescence cannot be established, obtain a separate Architecture-approved staged
compatibility design before any release; do not invent a legacy fallback.

Failed SQL leaves the old contract intact. Once the SQL commits, an application
rollback must retain the new caller/maintenance state until an approved
forward-only remedy is available; never restore a browser-accessible no-reason
bypass. No cutover, deployment or hosted mutation is authorized by this document.
