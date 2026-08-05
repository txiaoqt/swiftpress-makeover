# SwiftPress Development Progress Report

## Verified Repository State

| Item                            | Verified state                                                                    |
| ------------------------------- | --------------------------------------------------------------------------------- |
| Repository remote               | `OVnicole/swiftpress`                                                             |
| Local path                      | `D:\CAPSTONE\swiftpress`                                                          |
| Branch                          | `database-architecture`                                                           |
| Current HEAD                    | `a07f402` — `feat(db): create protected function security foundation`             |
| Latest implementation commit    | `a07f402` — `feat(db): create protected function security foundation`             |
| Latest migration                | Migration 27 — `20260804231414_create_protected_function_security_foundation.sql` |
| Tracked migrations              | 27                                                                                |
| Tracked permanent pgTAP tests   | 24                                                                                |
| Application tables              | 40 / 40 implemented                                                               |
| Working tree                    | Clean before this documentation update                                            |
| Ahead/behind                    | `0 / 0` against `origin/database-architecture`                                    |
| Latest documented full suite    | 24 files, 1,445 assertions, PASS                                                  |
| Latest documented targeted test | 1 file, 8 assertions, PASS                                                        |

Migration 27 is committed at `supabase/migrations/20260804231414_create_protected_function_security_foundation.sql`, and its permanent test is `supabase/tests/database/024_protected_function_security_foundation.test.sql`.

The protected-function security foundation is implemented, architecture-reviewed, committed, pushed, and synchronized with `origin/database-architecture`.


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

## Current Verified Project Checkpoint

As of August 5, 2026:

- **40 of 40 approved database tables implemented**
- **28 committed database migrations**
- **25 permanent database pgTAP test files**
- **1,481 database assertions passing**
- Current branch: `database-architecture`
- Latest verified implementation commit: `dccf2d0`
- Migration 28 is complete and immutable

Future tasks must be selected according to the actual remaining dependency-safe
project work. Do not assume that the next task requires another database
migration.