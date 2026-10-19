# MR-04 successor drafts

These files are source-complete forward-only successor candidates. They are intentionally outside every `migrations` directory and have no migration version, so Supabase tooling cannot select or apply them as migrations.

`mr04_full_approval_only_atomic_decision.sql` requires the protected `atomic-v1` decision and transfer-notification contracts produced by the corrected-initial MR-04 lineage. Before release, the integration owner must verify the effective database history, reconcile any historical lineage, assign an approved unique version, place the reviewed bytes in the selected migration sequence, and run Test 231 in an authorized isolated database.

`mr04_request_created_notifications.sql` implements approved `MR04-NOTIFY-REQUEST-V1` from the committed `requested` event. It requires the effective request/event schema, `staff_notifications`, `swiftpress_notification_owner`, its existing table policies/grants, and the recipient uniqueness constraint. It must precede the MR-05 notification Broadcast successor so request-created rows also produce invalidations. Its relative order with the full-approval decision successor is independent after both share the effective MR-04 notification baseline; package them before MR-05 notification Broadcast.
