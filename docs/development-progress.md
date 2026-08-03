# SwiftPress Development Progress Report

## Current Verified Checkpoint

- Phase: Phase 3 — Database Implementation
- Branch: `database-architecture`
- Application tables completed: 36 of 40
- Migration files completed: 22
- Permanent pgTAP test files: 19
- Latest migration:
  `supabase/migrations/20260803183000_create_notifications.sql`
- Latest permanent test:
  `supabase/tests/database/019_notifications.test.sql`
- Latest completed table:
  `notifications`
- Latest commit:
  `4a80df1`
- Commit message:
  `feat(db): create notifications`
- Targeted permanent test:
  1 file, 47 assertions, PASS
- Full database suite:
  19 files, 1,175 assertions, PASS
- Push:
  Successfully pushed to `origin/database-architecture`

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

### Verification

- Local reset:
  PASS; all 21 migrations applied
- Database lint:
  PASS
- Targeted permanent test:
  1 file, 64 assertions, PASS
- Complete permanent database suite:
  18 files, 1,128 assertions, PASS
- Implemented application tables:
  35 of 40
- Permanent database tests:
  18
- Initial `release_records` rows:
  0
- Identity sequence:
  `public.release_records_id_seq`

### Git

- Implementation commit:
  `<ACTUAL_FULL_IMPLEMENTATION_HASH>`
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

- Implementation commit:
  `<ACTUAL_FULL_IMPLEMENTATION_HASH>`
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