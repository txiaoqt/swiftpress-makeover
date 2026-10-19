# MR-05 private Broadcast successor candidates

These files are unversioned and non-executable planning candidates. They preserve the original approved MR-05 Package A and Package B definitions and add successor preflights that reject prior or partial package installation.

## Mapping and order

1. `mr05_private_broadcast_invalidations.sql` replaces conditional package version `20261012120000_mr05_private_broadcast_invalidations.sql` when the integration owner selects MR-05 inclusion.
2. `mr05_broadcast_emitter_insert_authority.sql` replaces conditional package version `20261012121000_mr05_broadcast_emitter_insert_authority.sql` and must immediately follow MR05-A.
3. The preserved `notification-successor-drafts/mr05_notification_broadcast.sql` follows MR05-B.

## Compatibility prerequisites

MR05-A requires the selected effective MR-04 lineage, `interbranch_stock_events`, `interbranch_stock_requests`, `staff_notifications`, the exact guarded `swiftpress_notify_configuration_changes(text,jsonb,jsonb)` definition and owner, the auth helpers, all four operational mutation tables, and the Realtime `messages`, `send`, and `topic` contracts. The dedicated owner, policies, helper functions, and triggers must be absent; any partial presence is a lineage conflict to reconcile before versioning. Preserve nonblocking Broadcast failure behavior, existing operational topics, ledger and transfer behavior, protected reads, restrictive subscriber scope, and client-publish denial.

MR05-B requires the effective MR05-A emitter with its dedicated owner and the target `realtime.messages` RLS model. Preserve its column-limited INSERT grant, exact private `invalidate` payload, topic/feature allowlist, and emitter-only policy. Test 232 covers catalog ownership, grants, policy composition, topics, and triggers; runtime delivery still requires separately authorized authenticated multi-session QA.

Repository filenames do not authorize inclusion. Final timestamps require the selected lineage plus authoritative applied and reserved migration history.
