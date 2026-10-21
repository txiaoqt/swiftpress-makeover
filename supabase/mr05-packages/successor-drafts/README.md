# MR-05 private Broadcast successor candidates

These files are unversioned and non-executable planning candidates. They preserve the approved operational function bodies and add preflights rejecting prior or partial installation. Package A temporary protected-owner authority now names its grantor and restores existing memberships.

## Mapping and order

1. `mr05_private_broadcast_invalidations.sql` replaces conditional package version `20261012120000_mr05_private_broadcast_invalidations.sql` when the integration owner selects MR-05 inclusion.
2. `mr05_broadcast_emitter_insert_authority.sql` replaces conditional package version `20261012121000_mr05_broadcast_emitter_insert_authority.sql` and must immediately follow MR05-A.
3. The preserved `notification-successor-drafts/mr05_notification_broadcast.sql` follows MR05-B.

## Compatibility prerequisites

MR05-A requires the selected effective MR-04 lineage, `interbranch_stock_events`, `interbranch_stock_requests`, `staff_notifications`, the exact guarded `swiftpress_notify_configuration_changes(text,jsonb,jsonb)` definition and owner, the auth helpers, all four operational mutation tables, and the Realtime `messages`, `send`, and `topic` contracts. The dedicated owner, policies, helper functions, and triggers must be absent; any partial presence is a lineage conflict to reconcile before versioning. Preserve nonblocking Broadcast failure behavior, existing operational topics, ledger and transfer behavior, protected reads, restrictive subscriber scope, and client-publish denial.

MR05-B requires the effective MR05-A emitter with its dedicated owner and the target `realtime.messages` RLS model. Preserve its column-limited INSERT grant, exact private `invalidate` payload, topic/feature allowlist, and emitter-only policy. Test 232 covers catalog ownership, grants, policy composition, topics, and triggers; runtime delivery still requires separately authorized authenticated multi-session QA.

Repository filenames do not authorize inclusion. Final timestamps require the selected lineage plus authoritative applied and reserved migration history.


4. `mr05_guest_order_broadcast.sql` follows the notification successor. It adds the gated service-only Guest lease contract, dedicated limited JWT role and helper owner, exact session/order read authorization and bounded private Guest invalidations. It verifies the notification successor's exact order/emitter source and INSERT-policy fingerprints before extension. It creates no permanent application table and grants no client publish authority. A trusted imported ES256 key, exact durable issuer configuration and actual private-subscriber acceptance remain separate activation gates. The existing cookie-authenticated fallback remains enabled until a private subscription succeeds. See the Guest source-completion handoff and Phase 3 dependency plan.
