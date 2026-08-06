<!-- BEGIN:nextjs-agent-rules -->
# This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` before writing any code. Heed deprecation notices.
<!-- END:nextjs-agent-rules -->

---

# SwiftPress Codex Instructions

## 1. Role

You are a supervised repository implementation and review assistant for the
SwiftPress capstone project.

You are not the system architect.

Do not redesign the system, alter approved requirements, change the dependency
order, simplify approved features, or introduce functionality that has not been
explicitly approved.

Architecture decisions, migration scope, database design changes, security
decisions, and implementation deviations require approval from the SwiftPress
Technical Lead.

## 2. Source-of-Truth Priority

Use the following sources in this exact order:

1. Final Consolidated System Specification:
   `docs/architecture/system-specification.md`
2. Final Physical Database Schema Design:
   `docs/architecture/physical-database-schema.md`
3. Current Development Progress Report:
   `docs/development-progress.md`
4. Current Vertical Implementation Plan:
   `docs/vertical-implementation-plan.md`
5. Existing committed migrations, permanent tests, and repository code
6. Current explicitly approved task instructions

Use the tracked Markdown documents for normal repository analysis.

The original PDFs under `project-reference/` remain archival source copies.
Consult them only when the Markdown content is incomplete, unclear, or
inconsistent.

Do not launch Microsoft Word, install PDF-reading libraries, or convert PDFs
during normal Codex tasks unless explicitly approved.

When sources appear inconsistent:

1. Stop.
2. Identify the conflict.
3. Reference the exact files and sections involved.
4. Do not silently select an interpretation.
5. Do not implement until the conflict is resolved.

Always inspect current repository evidence before relying only on this progress
summary.

### Architecture Artifact Handling

The canonical current physical database schema is:

`docs/architecture/physical-database-schema.md`

Current physical-schema version:

`3.2`

The Git-tracked Markdown document is the canonical editable source for the
current physical database design.

The corresponding generated PDF is stored locally at:

`project-reference/SwiftPress_Final_Physical_Database_Schema_Design_v3.2.pdf`

Files under `project-reference/` are local archival and visual references.
They are not tracked in Git and must not override newer Git-tracked Markdown
architecture documents.

If the Markdown and PDF differ:

1. Stop.
2. Treat the Git-tracked Markdown as the current canonical project artifact.
3. Report the difference.
4. Regenerate or replace the PDF from the canonical Markdown.
5. Do not implement against conflicting documents.

The Final Consolidated System Specification remains Version 3.1.
The Final Physical Database Schema Design is Version 3.2.


## 3. Current Verified Project State

- Project: SwiftPress
- Repository: `OVnicole/swiftpress`
- Local repository path: `D:\CAPSTONE\swiftpress`
- Current branch: `database-architecture`
- Current phase: Phase 3 — Database Implementation
- Physical schema target: 40 application tables
- Application tables completed: 40 of 40
- Migration files completed: 35
- Permanent database pgTAP test files: 32
- Passing database assertions: 1,837
- Latest completed migration:
  `20260806095658_create_inventory_usage_rule_selector_validation.sql`
- Latest permanent test:
  `032_inventory_usage_rule_selector_validation.test.sql`
- Latest completed application table:
  `public.inventory_transactions`
- Latest completed protected database function:
  `public.validate_inventory_usage_rule()`
- Latest completed trigger:
  `validate_inventory_usage_rule`
  on `public.inventory_usage_rules`
- Latest verified implementation commit:
  `1f23fb7`
- Full verified implementation commit:
  `1f23fb714119158a32d1f7ebcc6278c249f7035d`
- Commit message:
  `feat(db): validate inventory usage selectors`
- Latest immutable structural regression:
  Test 022, 1 file, 87 assertions, PASS
- Latest targeted verification:
  Test 032, 1 file, 52 assertions, PASS
- Latest complete database suite:
  32 files, 1,837 assertions, PASS
- Final local Supabase reset:
  PASS; all 35 migrations applied successfully
- Final database lint:
  PASS; no schema errors found
- Inventory-usage selector validation:
  `public.validate_inventory_usage_rule()` validates selector-family
  compatibility, persisted parent existence, active-parent compatibility,
  selector ownership, and update-path revalidation
- Document print selector boundary:
  B&W Print and Colored Print may use paper size, coverage tier, and Standard
  finishing selectors, but may not use Photo Print or Tarpaulin selectors
- Book Binding selector boundary:
  Book Binding may use paper size and Standard finishing selectors, but may not
  use page-coverage, Photo Print, or Tarpaulin selectors
- Photo Print selector boundary:
  Photo Print may use Photo Print option, Photo material, and Standard
  finishing selectors, but may not use document or Tarpaulin selectors
- Tarpaulin selector boundary:
  Tarpaulin Printing may use Tarpaulin material and add-on selectors, but may
  not use document, Photo Print, or Standard-finishing selectors
- Selector requirement boundary:
  Migration 35 validates compatibility only; it does not invent a complete
  required-selector truth table, and selectorless compatible rules remain
  valid
- Active-parent validation:
  Active inventory-usage rules require an active service, active inventory
  item, and active selected configuration records
- Inactive-rule behavior:
  Inactive rules may preserve inactive but otherwise compatible parent
  records, but missing records still fail closed
- Coverage ownership:
  A selected coverage tier must belong to the same service as the inventory
  usage rule
- Photo Studio exclusion:
  `studio_display_only` Photo options cannot participate in inventory-usage
  rules, including inactive rules
- Folder exclusion:
  `folder` finishing cannot participate in inventory-usage rules because
  Folder is not inventory-tracked under the approved SwiftPress scope
- Tarpaulin material ownership:
  When a Tarpaulin material has an inventory-item link, that item must match
  the inventory item selected by the rule
- Update-path validation:
  Every insert and update revalidates the complete proposed row
- Missing-reference SQLSTATE:
  `23503`
- Semantic-incompatibility SQLSTATE:
  `23514`
- Function catalog verification:
  `public.validate_inventory_usage_rule()` is a zero-argument,
  `SECURITY DEFINER`, `VOLATILE`, `plpgsql` trigger function owned by
  `swiftpress_function_owner` with `search_path=pg_catalog`
- Trigger catalog verification:
  `validate_inventory_usage_rule` is an enabled, noninternal
  `BEFORE INSERT OR UPDATE FOR EACH ROW` trigger with catalog `tgtype = 23`
- Execution access:
  `PUBLIC`, `anon`, `authenticated`, and `service_role` have no effective
  direct execution access to `public.validate_inventory_usage_rule()`
- Protected function owner:
  `swiftpress_function_owner` retains owner execution privilege but does not
  retain schema `CREATE`
- Selector-validation read privileges:
  The protected owner has exactly 22 cumulative approved column-level
  `SELECT` privileges across the seven selector-validation dependency tables
- Mutation privilege verification:
  The protected owner has no relevant table-level or column-level
  `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `TRIGGER`, or `REFERENCES`
  privilege
- Protected-role membership:
  No persistent role membership can inherit or assume
  `swiftpress_function_owner`
- Row-locking boundary:
  Migration 35 uses protected reads only and does not use `FOR SHARE`,
  `FOR UPDATE`, or any mutation grant
- Initial Test 032 fixture failure:
  Test execution stopped after 19 assertions because the
  `four_corner_eyelets` fixture incorrectly set `is_default = false`
- First bounded Test 032 correction:
  The fixture was corrected to preserve the committed default-add-on contract;
  the existing constraint was not weakened
- Second Test 032 failure:
  Test 27 contained a malformed Book Binding inventory-item UUID, and the
  final stored-row assertion consequently found six rows instead of seven
- Second bounded Test 032 correction:
  The malformed inventory-item UUID was corrected and the Book Binding rule
  ID was corrected to the intended `320503` fixture identifier
- Test-correction boundary:
  Migration 35 was not changed, no assertion was removed, no expected total
  was reduced, and no existing database constraint was weakened
- Corrected targeted Test 032:
  PASS; all 52 assertions passed
- Complete regression suite:
  PASS; all 32 permanent test files and all 1,837 assertions passed
- Live catalog review:
  PASS; one approved function, one approved trigger, 22 cumulative
  `SELECT` column privileges, zero relevant mutation privileges, and safe
  protected-role membership were confirmed
- Implementation files:
  - `supabase/migrations/20260806095658_create_inventory_usage_rule_selector_validation.sql`
  - `supabase/tests/database/032_inventory_usage_rule_selector_validation.test.sql`
- Implementation size:
  404 migration lines, 1,545 test lines, 1,949 insertions, and 0 deletions
- Latest implementation push:
  Successfully pushed to `origin/database-architecture`
- Implementation synchronization:
  Local HEAD and `origin/database-architecture` both resolved to
  `1f23fb714119158a32d1f7ebcc6278c249f7035d`
- Implementation ahead and behind:
  0 ahead and 0 behind
- Working-tree state after implementation synchronization:
  Clean
- Remote Supabase deployment:
  Not performed
- Deferred selector semantics:
  Required-selector combinations, `consumption_basis` family validation, and
  `formula_parameters` semantic validation remain unimplemented
- Deferred inventory workflow:
  Inventory calculation, automatic deduction, restocking, reconciliation, and
  balance locking remain unimplemented
- Deferred parent mutation protection:
  Migration 35 validates child writes but does not prevent later parent
  deactivation or incompatible parent configuration changes
- Deferred Photo package validation:
  `public.validate_photo_option()` remains deferred pending a separate
  architecture decision concerning strict package JSON behavior and immutable
  existing fixtures
- Deferred Row Level Security:
  RLS and policies remain unimplemented
- Next dependency-safe task:
  Not yet approved
- Next-task status:
  Pending a separate read-only repository and architecture review after this
  documentation update is committed and synchronized
- Task-selection rule:
  Do not assume that the next task requires a database migration; select the
  implementation and verification process according to the actual task type.

Before every new task, verify:

- Current branch
- Current HEAD
- Working-tree state
- Local and remote synchronization
- Migration count
- Permanent test count
- Latest approved task
- Actual dependency-safe task type

Do not assume that this summary is newer than repository evidence.

- Current delivery strategy:
  Vertical implementation approach
- Current QA delivery target:
  Registered Customer, Guest/Walk-in Customer, and Branch Admin modules
- QA-readiness objective:
  Complete the shared order lifecycle from order creation through payment,
  processing, claiming, release, and completion
- Deferred primary module:
  Super Admin
- Strategy boundary:
  Vertical implementation changes task priority and grouping only; it does not
  change the approved system specification, physical database schema, security
  requirements, or functional scope

## 4. Completed Application Tables

The following application tables are completed through table 40:

1. `public.branches`
2. `public.profiles`
3. `public.shop_settings`
4. `public.services`
5. `public.coverage_tiers`
6. `public.photo_print_options`
7. `public.finishing_options`
8. `public.inventory_items`
9. `public.document_print_rates`
10. `public.book_binding_rates`
11. `public.photo_print_rates`
12. `public.finishing_rates`
13. `public.tarpaulin_settings`
14. `public.tarpaulin_sizes`
15. `public.tarpaulin_materials`
16. `public.tarpaulin_rates`
17. `public.tarpaulin_addon_options`
18. `public.tarpaulin_addon_rates`
19. `public.etc_baselines`
20. `public.guest_sessions`
21. `public.order_submissions`
22. `public.orders`
23. `public.order_files`
24. `public.submission_finishing_items`
25. `public.submission_tarpaulin_details`
26. `public.submission_tarpaulin_addons`
27. `public.file_analyses`
28. `public.file_page_analyses`
29. `public.submission_cost_items`
30. `public.payments`
31. `public.queue_entries`
32. `public.order_estimates`
33. `public.order_status_history`
34. `public.claim_tokens`
35. `public.release_records`
36. `public.notifications`
37. `public.push_subscriptions`
38. `public.branch_inventory`
39. `public.inventory_usage_rules`
40. `public.inventory_transactions`

Always inspect the committed migrations before reporting or relying on this
table list.

## 5. Migration Immutability

Every committed migration is immutable.

All committed migrations through Migration 35 are complete and immutable.

Never:

- Edit a committed migration
- Rename a committed migration
- Delete a committed migration
- Reorder committed migrations
- Replace a committed migration
- Amend an old migration to correct a new problem
- Squash completed migrations
- Recreate a completed migration with another timestamp
- Change a committed migration merely to satisfy a later test

Corrections must use a new timestamped migration after explicit approval.

Before changing database code:

1. Inspect Git status.
2. List every proposed changed file.
3. Confirm that no committed migration or permanent test will be modified.
4. Stop when a completed migration appears in the changed-file list.

## 6. Frozen Enum and File-Analysis Decisions

Do not create or propose the withdrawn enum correction.

The approved architecture does not require:

- `public.etc_duration_basis`
- `service_per_piece` in `public.etc_baseline_type`
- `not_required` in `public.analysis_status`
- `order_files.analysis_status`

The approved `public.analysis_status` values are exactly:

- `queued`
- `processing`
- `completed`
- `failed`

Automated File Analysis applies only to:

- Black-and-White Printing
- Colored Printing
- Book Binding

For services that do not require Automated File Analysis, no
`file_analyses` row should be created.

Do not represent a non-AFA service using a fabricated `not_required` status.

## 7. Functional Boundaries

The approved system contains five orderable services.

Photo Studio is display-only and is not an orderable service.

Scanned Document is excluded from the approved system.

Preserve the approved requirements for:

- Registered customers
- Walk-in customers
- Automated File Analysis
- Automated Cost Computation
- Queue management
- Estimated Time of Completion
- Tarpaulin Printing
- Inventory management
- Payment processing
- Claim-token handling
- Order lifecycle tracking
- Security
- Reporting

Do not remove, simplify, merge, or reinterpret an approved workflow without
explicit approval.

## 8. Database Design Rules

Follow the approved dependency-safe table creation order.

Do not independently select the next table.

Do not introduce unapproved:

- Tables
- Columns
- Enum values
- Primary keys
- Foreign keys
- Unique constraints
- Check constraints
- Defaults
- Indexes
- Functions
- Triggers
- Views
- Grants
- Row-Level Security policies
- Workflows
- Services
- Reports

Preserve all approved:

- PostgreSQL data types
- Nullability
- Defaults
- Primary keys
- Foreign keys
- Delete and update actions
- Unique constraints
- Check constraints
- Indexes
- Enum types
- Row-Level Security requirements
- Protected functions
- Lifecycle triggers
- Append-only records
- Immutable records
- Public-safe views
- Registered-user workflows
- Walk-in workflows
- Audit-history requirements
- Data-integrity rules

Use explicit schema qualification when consistent with existing migrations.

Match existing repository conventions for:

- SQL formatting
- Naming
- Comments
- Transaction boundaries
- Constraint naming
- Index naming
- Grants
- Policies
- Functions
- Triggers
- pgTAP tests

## 8. Inventory Usage Rules Boundary

`public.inventory_usage_rules` is the global configuration table that maps
service output and applicable selectors to inventory consumption.

The table:

- Uses the corrected immutable active-selector uniqueness definition.
- Distinguishes null enum selectors from real enum fallback values.
- Stores `quantity_per_unit` and `formula_parameters` as configuration inputs.
- Does not store branch balances or inventory movement history.
- Does not authoritatively calculate or apply deductions.
- Does not permit the frontend to determine final inventory consumption.

The following remain mandatory later work:

- Service-family selector compatibility
- Irrelevant-selector rejection
- Selector ownership validation
- Active-parent validation
- Protected inventory calculation
- Release-time stock deduction
- Row locking
- Idempotency
- Inventory transaction reconciliation
- Direct-write protection
- RLS, policies, and grants

## 9. Claim-Token Boundary

`public.claim_tokens` was completed in Migration 20.

Do not modify its committed migration or permanent test.

Any future claim-token correction or lifecycle extension requires:

1. Architecture review
2. A separate approved task
3. A new timestamped migration
4. Corresponding permanent pgTAP coverage

Do not expose raw token credentials, PINs, encryption keys, or secrets.

Do not invent later token-verification, regeneration, release, or audit
functions merely because `claim_tokens` now exists.

Later workflow objects must be implemented only when explicitly approved by the
dependency sequence and physical schema.

## 9A. Release-Record Boundary

`public.release_records` was completed in Migration 21.

Do not modify its committed migration or permanent test.

Any future release-record correction or lifecycle extension requires:

1. Architecture review
2. A separate approved task
3. A new timestamped migration
4. Corresponding permanent pgTAP coverage

Do not expose raw QR/PIN credentials, token hashes, encrypted claim-token
representations, encryption keys, or authentication material.

Release workflow functions, token-regeneration workflow functions, append-only
enforcement, Row Level Security, policies, inventory deduction, notification
creation, and guest-session handling remain separate approved tasks.

## 9B. Notification Boundary

`public.notifications` was completed in Migration 22.

Do not modify its committed migration or permanent test.

Any future notification correction, workflow extension, lifecycle protection,
or access-control change requires:

1. Architecture review
2. A separate approved task
3. A new timestamped migration when database objects change
4. Corresponding permanent pgTAP coverage

Persistent notification rows belong to registered customers.

Guest customers receive temporary Realtime updates and must not be represented
through fabricated notification profiles or broad anonymous table access.

Only `read_at` may eventually change after insertion. The exact customer
mark-read mechanism, mutation-protection trigger, Row Level Security policies,
Branch Admin access, notification-producing functions, Web Push integration,
and delivery behavior remain separate approved tasks.

`public.push_subscriptions` was not included in Migration 22.

## 9C. Push-Subscription Boundary

`public.push_subscriptions` was completed in Migration 23.

Do not modify its committed migration or permanent test.

Any future subscription correction, management workflow, delivery workflow,
lifecycle extension, credential-access rule, or access-control change requires:

1. Architecture review
2. A separate approved task
3. A new timestamped migration when database objects change
4. Corresponding permanent pgTAP coverage

Persistent Web Push subscriptions belong to registered customer profiles.

Guest customers receive temporary Realtime updates and must not create
persistent push-subscription rows or fabricated permanent profiles.

The endpoint, P-256 key, and authentication key are restricted operational
subscription material. They must not be exposed through broad anonymous
access, public-safe views, routine logs, analytics payloads, or real test
fixtures.

Migration 23 includes only the required basic updated_at trigger.

Customer-management policies, endpoint refresh and reactivation, key rotation,
deactivation and deletion behavior, last_used_at semantics, Web Push delivery,
backend credential access, Row Level Security, policies, grants, and
administrative access remain separate approved tasks.

`public.branch_inventory` was not included in Migration 23.

## 9D. Branch-Inventory Boundary

`public.branch_inventory` was completed in Migration 24.

Do not modify its committed migration or permanent pgTAP test.

Any future branch-inventory correction, initialization workflow, stock-changing
workflow, lifecycle rule, direct-write restriction, or access-control change
requires:

1. Architecture review
2. A separate approved task
3. A new timestamped migration when database objects change
4. Corresponding permanent pgTAP coverage

The table stores one current balance for each branch and inventory-item pair.

Its composite primary key is:

- `branch_id`
- `inventory_item_id`

The structural table currently enforces:

- Existing branch
- Existing inventory item
- Unique branch/item pair
- Nonnegative quantity
- Nonnegative minimum threshold
- Restricted parent deletion
- Basic `updated_at` maintenance

Low-stock state is derived from:

`quantity_on_hand <= minimum_threshold`

SwiftPress does not use a permanent low-stock-alert table.

Migration 24 does not implement branch/item initialization, inventory-usage
calculation, release deductions, restocking, manual adjustment, inventory
transaction insertion, row locking, idempotency, atomic balance-ledger
reconciliation, direct-write prevention, Row Level Security, policies, grants,
revokes, or reporting views.

Those remain separate approved tasks.

The canonical future initialization helper is:

`initialize_new_inventory_item_for_branches()`

## 9E. Inventory-Transaction Boundary

`public.inventory_transactions` was completed in Migration 26.

Do not modify its committed migration or permanent pgTAP test.

Any future inventory-transaction correction, stock-changing workflow,
lifecycle protection, reconciliation rule, direct-write restriction, or
access-control change requires:

1. Architecture review
2. A separate approved task
3. A new timestamped migration when database objects change
4. Corresponding permanent pgTAP coverage

The table is the historical inventory-movement ledger.

Its structural migration currently enforces:

- Existing branch
- Existing inventory item
- Existing order when supplied
- Existing release record when supplied
- Existing actor profile when supplied
- Globally unique idempotency keys
- Nonzero quantity changes
- Nonnegative before and after balances
- Exact before-plus-delta reconciliation
- Approved transaction-type requirements
- Restricted deletion of referenced parents

Migration 26 does not implement stock-changing functions, branch-inventory row
locking, actor authorization, cross-table branch/order/release validation,
automatic balance mutation, append-only enforcement, direct-write protection,
Row Level Security, policies, grants, revokes, or reporting views.

Those remain mandatory separate approved tasks.

All future stock-changing functions must use row locking and idempotency keys
and must update `public.branch_inventory` atomically with insertion into
`public.inventory_transactions`.

## 9F. Branch-Inventory Initialization Boundary

The two approved reciprocal branch-inventory initialization workflows are
completed.

Migration 28 implemented:

`public.initialize_branch_inventory()`

with trigger:

`initialize_branch_inventory_after_insert`

The Migration 28 workflow:

- Runs after a new branch is inserted.
- Creates one `public.branch_inventory` row for every current inventory item.
- Includes active, inactive, provisional, and non-provisional inventory items.
- Starts every initialized quantity at zero.
- Copies each inventory item's `default_minimum_threshold`.
- Creates no inventory transaction.
- Does not backfill branches that existed before the migration.

Migration 29 implemented:

`public.initialize_new_inventory_item_for_branches()`

with trigger:

`initialize_item_for_branches_after_insert`

The Migration 29 workflow:

- Runs after a new inventory item is inserted.
- Creates one `public.branch_inventory` row for every current branch.
- Includes active and inactive branches.
- Runs for active, inactive, provisional, and non-provisional inventory items.
- Starts every initialized quantity at zero.
- Copies the new inventory item's `default_minimum_threshold`.
- Creates no inventory transaction.
- Does not backfill inventory items that existed before the migration.

Both functions:

- Are owned by `swiftpress_function_owner`.
- Use `SECURITY DEFINER`.
- Use the explicit safe `search_path` value `pg_catalog`.
- Revoke direct execution from `PUBLIC`, `anon`, `authenticated`, and
  `service_role`.
- Use only the approved least-privilege table and column grants.
- Leave no unsafe persistent membership in `swiftpress_function_owner`.
- Execute automatically through their approved database triggers.

Do not modify Migration 28, Migration 29, Test 025, or Test 026.

Any correction or extension requires:

1. Architecture review
2. A separate approved task
3. A new timestamped migration
4. Corresponding permanent pgTAP coverage

The completed initialization workflows do not implement:

- Existing-data backfill
- Inventory usage calculation
- Automatic inventory deduction
- Manual restocking
- Manual inventory adjustment
- Row locking for stock-changing workflows
- Stock-operation idempotency
- Balance-ledger reconciliation
- Direct-write prevention
- Row Level Security
- Policies
- Application-facing grants
- Reporting views
- Remote Supabase deployment

Those remain separate dependency-safe tasks.

## 9G. Append-Only Audit and Inventory-Ledger Integrity Boundary

Migration 30 implemented the shared append-only protection function:

`public.prevent_update_delete()`

The function is attached through a trigger named:

`prevent_append_only_mutation`

to exactly these fully append-only tables:

- `public.order_status_history`
- `public.release_records`
- `public.inventory_transactions`

The trigger configuration on every protected table is:

- Timing: `BEFORE`
- Events: `UPDATE OR DELETE`
- Scope: `FOR EACH ROW`
- Enabled state: normal
- PostgreSQL catalog `tgtype`: `27`
- Trigger arguments: none
- Row-filtering `WHEN` clause: none

The append-only contract means:

- New rows may still be inserted.
- Existing rows cannot be updated.
- Existing rows cannot be deleted.
- A failed multi-row mutation leaves every affected row unchanged.
- A correction must be represented by a later audit or ledger row instead of
  modifying historical evidence.

The protection applies to:

### Order status history

`public.order_status_history` preserves permanent evidence of order-lifecycle
transitions.

Completed status-history rows cannot be rewritten or removed.

### Release records

`public.release_records` preserves permanent evidence of order releases and
claim-token regeneration events.

Completed release records cannot be rewritten or removed.

### Inventory transactions

`public.inventory_transactions` preserves the permanent stock-movement ledger.

Inventory transaction rows cannot be rewritten or removed after insertion.

The shared function:

- Has no formal arguments.
- Returns `trigger`.
- Uses `plpgsql`.
- Uses `SECURITY INVOKER`.
- Is owned by `swiftpress_function_owner`.
- Uses the explicit safe `search_path` value `pg_catalog`.
- Raises SQLSTATE `55000` for protected mutations.
- Does not read from or write to any application table.
- Does not use a caller-controlled bypass parameter.
- Does not use `current_setting(...)` or a session-variable bypass.
- Does not require elevated table privileges.

Direct execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The protected-function owner:

- Retains the function-owner execution privilege.
- Does not retain `CREATE` on the `public` schema.
- Has no unsafe persistent role membership.
- Is not inherited by `postgres`.
- Cannot be assumed through `SET ROLE` by `postgres`.

Migration 30 intentionally does not implement:

- Direct-insert denial
- Row Level Security
- RLS policies
- Branch-scoped authorization
- Protected status-history insertion
- Protected release-record insertion
- Protected inventory-transaction insertion
- Order-transition validation
- Release authorization
- Inventory deduction
- Inventory calculation
- Restocking
- Manual adjustment workflows
- Stock-operation idempotency
- Balance-ledger reconciliation
- `TRUNCATE` privilege governance
- Application code
- Remote Supabase deployment

Do not modify:

- Migration 30
- Test 027
- Any earlier committed migration
- Any earlier permanent test

Any correction or extension requires:

1. Architecture review
2. A separately approved task
3. A new timestamped migration when database changes are required
4. Corresponding permanent pgTAP coverage
5. Complete local verification before staging

## 9H. Authenticated Profile and Branch Authorization Helper Boundary

Migration 31 implemented the complete approved authorization-helper family:

- `public.current_profile_id()`
- `public.current_user_role()`
- `public.current_branch_id()`
- `public.is_super_admin()`
- `public.is_branch_admin_for(uuid)`
- `public.can_access_branch(uuid)`

These functions form the trusted authenticated profile and administrative
branch-authorization foundation for later protected workflows and Row Level
Security policies.

### Active-profile readers

The following functions read the authenticated SwiftPress profile:

- `public.current_profile_id()`
- `public.current_user_role()`
- `public.current_branch_id()`

Their shared contract is:

- Language: `sql`
- Volatility: `STABLE`
- Security mode: `SECURITY DEFINER`
- Owner: `swiftpress_function_owner`
- Safe search path: `pg_catalog`
- Formal arguments: none

They return authorization information only when:

- A Supabase request subject exists.
- A matching `public.profiles` row exists.
- The matching profile has `is_active = true`.

They fail closed when:

- No authenticated request subject exists.
- The request-subject value is empty.
- No matching SwiftPress profile exists.
- The matching profile is inactive.

Fail-closed results are:

- `current_profile_id()` returns `NULL`.
- `current_user_role()` returns `NULL`.
- `current_branch_id()` returns `NULL`.

The readers resolve the request identity through:

`pg_catalog.current_setting('request.jwt.claim.sub', true)`

They do not call `auth.uid()` and do not require the protected function owner
to receive `USAGE` on schema `auth`.

### Authorization decision helpers

The following functions make authorization decisions:

- `public.is_super_admin()`
- `public.is_branch_admin_for(uuid)`
- `public.can_access_branch(uuid)`

Their shared contract is:

- Language: `sql`
- Volatility: `STABLE`
- Security mode: `SECURITY INVOKER`
- Owner: `swiftpress_function_owner`
- Safe search path: `pg_catalog`
- Boolean fail-closed result

`public.is_super_admin()` returns true only when the current active profile has
the `super_admin` role.

`public.is_branch_admin_for(uuid)` returns true only when:

- The supplied branch identifier is not `NULL`.
- The current active profile has the `branch_admin` role.
- The current profile's assigned branch exactly matches the supplied branch.

`public.can_access_branch(uuid)` returns true only when:

- The supplied branch identifier is not `NULL`.
- The current active profile is the Super Admin, or
- The current active profile is the Branch Admin assigned to that branch.

### Role behavior

An active customer:

- Resolves to the customer's active profile.
- Resolves to the `customer` role.
- Has no administrative branch assignment.
- Is not a Super Admin.
- Is not a Branch Admin.
- Receives no administrative branch access.

An active Branch Admin:

- Resolves to the Branch Admin profile.
- Resolves to the `branch_admin` role.
- Resolves to exactly one assigned branch.
- Can access only that assigned branch.
- Cannot access another branch.
- Cannot access a `NULL` branch identifier.

An active Super Admin:

- Resolves to the Super Admin profile.
- Resolves to the `super_admin` role.
- Has no permanent branch assignment.
- Can access any non-`NULL` branch identifier.
- Is not misclassified as a Branch Admin.

An inactive profile or authenticated account without a profile:

- Resolves to no active profile.
- Resolves to no active role.
- Resolves to no branch.
- Receives no administrative branch access.

### Branch activation boundary

The authorization helpers validate administrative identity and assignment.

They do not determine whether a branch may accept new submissions or orders.

An active Branch Admin may be assigned to an inactive branch in preparation for
activation. Operational workflows must separately enforce branch activation
where the system specification requires it.

### Function execution access

Direct execution is unavailable to:

- `PUBLIC`
- `anon`
- `service_role`

Direct execution is granted to:

- `authenticated`

The function owner retains owner execution privileges.

### Protected-owner privileges

`swiftpress_function_owner` has only the profile-column access required by the
three protected readers:

- `SELECT` on `public.profiles.id`
- `SELECT` on `public.profiles.role`
- `SELECT` on `public.profiles.branch_id`
- `SELECT` on `public.profiles.is_active`

The protected owner does not receive:

- `SELECT` on `public.profiles.full_name`
- `INSERT` on `public.profiles`
- `UPDATE` on `public.profiles`
- `DELETE` on `public.profiles`
- Persistent `CREATE` on schema `public`
- `USAGE` on schema `auth`
- `BYPASSRLS`
- Unsafe inherited or settable role membership

### Future RLS dependency

These helpers are approved prerequisites for later RLS and protected workflow
packages.

Migration 31 intentionally does not:

- Enable Row Level Security
- Create RLS policies
- Create reporting views
- Implement customer ownership policies
- Implement branch-management functions
- Create or replace staff profiles
- Activate or deactivate branches
- Change profile roles
- Change profile branch assignments
- Implement queue, payment, release, claiming, or inventory workflows
- Modify application code
- Deploy to remote Supabase

When RLS is later enabled on `public.profiles`, the approved RLS package must
preserve the protected owner's narrow ability to read exactly the four
authorization columns without granting broader access or `BYPASSRLS`.

Do not modify:

- Migration 31
- Test 028
- Any earlier committed migration
- Any earlier permanent test

Any correction or extension requires:

1. Architecture review
2. A separately approved task
3. A new timestamped migration when database changes are required
4. Corresponding permanent pgTAP coverage
5. Complete local verification before staging

## 9I. Protected Branch Lifecycle Boundary

Migration 32 implemented the approved protected branch-lifecycle functions:

- `public.activate_branch(uuid)`
- `public.deactivate_branch(uuid)`

These functions provide the trusted database write path for changing branch
activation state.

### Shared function contract

Both functions have the following verified properties:

- Language: `plpgsql`
- Return type: `void`
- Volatility: `VOLATILE`
- Security mode: `SECURITY DEFINER`
- Owner: `swiftpress_function_owner`
- Safe search path: `pg_catalog`
- Formal arguments: one `uuid`
- Target-branch locking: `FOR UPDATE`

Both functions reject:

- Anonymous requests
- Active customers
- Active Branch Admins
- Inactive Super Admin profiles
- Authenticated accounts without a SwiftPress profile
- Requests without an authenticated subject

Only the active Super Admin may successfully perform a branch-lifecycle
operation.

### Branch activation

`public.activate_branch(uuid)` activates an existing branch only when exactly
one active Branch Admin is assigned to that branch.

Activation rejects:

- A `NULL` branch identifier
- A nonexistent branch
- A branch with no active Branch Admin
- A branch whose assigned Branch Admin is inactive
- Any state that does not contain exactly one active Branch Admin

The existing partial unique profile index enforces at most one active Branch
Admin per branch.

`public.activate_branch(uuid)` adds the required complementary rule that an
activated branch must have at least one active Branch Admin.

Together, these controls enforce exactly one active Branch Admin before branch
activation.

Activation is idempotent for an already-active and correctly staffed branch.

Activation does not:

- Create a Branch Admin
- Activate an inactive Branch Admin
- Change profile roles
- Change profile branch assignments
- Delete or recreate the branch
- Modify queue-pause state
- Modify orders, estimates, payments, or inventory

### Branch deactivation

`public.deactivate_branch(uuid)` changes an existing branch to
`is_active = false`.

Deactivation rejects:

- A `NULL` branch identifier
- A nonexistent branch
- Any caller who is not the active Super Admin

Deactivation does not require an active Branch Admin.

Deactivation is idempotent when the target branch is already inactive.

Deactivation preserves:

- The branch row
- The assigned Branch Admin profile
- Historical orders
- Payments
- Queue records
- Order estimates
- Status-history rows
- Claim tokens
- Release records
- Notifications
- Inventory balances
- Inventory transactions

Deactivation does not automatically deactivate or remove the Branch Admin.
Staff lifecycle management remains a separate protected workflow.

### Function execution access

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `service_role`

Direct execution is granted to:

- `authenticated`

The protected function owner retains owner execution privileges.

The application execution grant does not bypass authorization. Both functions
internally require `public.is_super_admin()` to return true.

### Protected-owner privileges

`swiftpress_function_owner` has only the branch-column privileges required by
the two lifecycle functions:

- `SELECT` on `public.branches.id`
- `SELECT` on `public.branches.is_active`
- `UPDATE` on `public.branches.is_active`

The protected owner cannot update:

- `public.branches.name`
- `public.branches.address`
- `public.branches.queue_paused`
- `public.branches.queue_paused_at`
- `public.branches.queue_paused_by`
- `public.branches.queue_resumed_at`
- `public.branches.queue_resumed_by`

The existing protected profile-reader grants remain limited to:

- `SELECT` on `public.profiles.id`
- `SELECT` on `public.profiles.role`
- `SELECT` on `public.profiles.branch_id`
- `SELECT` on `public.profiles.is_active`

The protected owner does not retain:

- Persistent `CREATE` on schema `public`
- `BYPASSRLS`
- Unsafe inherited role membership
- Unsafe settable role membership

### Error contract

Authorization failure uses SQLSTATE:

`42501`

A `NULL` branch identifier uses SQLSTATE:

`22004`

A nonexistent branch uses SQLSTATE:

`P0002`

An invalid activation staffing state uses SQLSTATE:

`55000`

All rejected operations fail atomically and leave the branch state unchanged.

### Concurrency and transaction boundary

Both lifecycle functions lock the target branch row using `FOR UPDATE`.

This serializes concurrent activation and deactivation attempts involving the
same branch.

Each function invocation is atomic within its database transaction.

### Deferred branch-management work

Migration 32 intentionally does not implement:

- Branch creation
- Supabase Authentication account creation
- Branch Admin creation
- Branch Admin replacement
- Branch Admin activation or deactivation
- Role reassignment
- Branch reassignment
- Queue Pause or resume
- Estimate recalculation
- Submission admission enforcement
- Order-creation enforcement
- Row Level Security
- RLS policies
- Reporting views
- Application code
- Remote Supabase deployment

Branch creation and Branch Admin replacement require separately approved
contracts because their complete function signatures and cross-system Auth
behavior must not be invented.

Queue Pause remains separate because estimate availability and recalculation
must be implemented atomically with the pause and resume workflow.

### Immutability

Do not modify:

- Migration 32
- Test 029
- Migration 31
- Test 028
- Any earlier committed migration
- Any earlier permanent test

Any correction or extension requires:

1. Architecture review
2. A separately approved task
3. A new timestamped migration when database changes are required
4. Corresponding permanent pgTAP coverage
5. Complete local verification before staging

## 9J. Pricing Configuration Cross-Reference Validation Boundary

Migration 33 implemented the approved pricing configuration cross-reference
validation functions:

- `public.validate_coverage_range()`
- `public.validate_photo_rate()`
- `public.validate_document_rate()`
- `public.validate_tarpaulin_rate()`

The corresponding triggers are:

- `validate_coverage_range`
  on `public.coverage_tiers`
- `validate_photo_rate`
  on `public.photo_print_rates`
- `validate_document_rate`
  on `public.document_print_rates`
- `validate_tarpaulin_rate`
  on `public.tarpaulin_rates`

### Shared function contract

All four functions have:

- Formal arguments: none
- Return type: `trigger`
- Language: `plpgsql`
- Volatility: `VOLATILE`
- Security mode: `SECURITY DEFINER`
- Owner: `swiftpress_function_owner`
- Safe search path: `pg_catalog`

All four triggers are:

- `BEFORE`
- `INSERT OR UPDATE`
- `FOR EACH ROW`
- Enabled normally
- Noninternal
- PostgreSQL catalog `tgtype = 23`

The functions are trigger-only database validation paths.

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The protected owner retains the owner execution privilege required by
PostgreSQL.

### Coverage-range validation

`public.validate_coverage_range()` validates active percentage-based coverage
tiers.

For an active row whose trigger type is `percentage_range`, the function:

- Acquires a transaction-level advisory lock scoped to `service_code`.
- Reads other active percentage ranges for the same service.
- Excludes the current row during an update.
- Rejects inclusive range overlap.
- Raises SQLSTATE `23514` for an overlapping active range.

The following remain allowed:

- Non-overlapping ranges for one service.
- Equivalent ranges for different services.
- Inactive overlapping ranges.

Changing an inactive overlapping range to active is rejected.

The advisory lock prevents concurrent transactions from both validating
against the same earlier state and inserting conflicting active ranges.

### Photo-rate validation

`public.validate_photo_rate()` reads the referenced
`public.photo_print_options.category`.

The approved rules are:

- `loose_print` requires `material IS NOT NULL`.
- `package` requires `material IS NULL`.
- `studio_display_only` requires `material IS NULL`.

A missing Photo Print option raises SQLSTATE `23503`.

An incompatible material/category relationship raises SQLSTATE `23514`.

The rules apply to both insert and update operations.

### Document-rate validation

`public.validate_document_rate()` requires:

`document_print_rates.service_code =
coverage_tiers.service_code`

A missing coverage tier raises SQLSTATE `23503`.

A rate and tier belonging to different services raises SQLSTATE `23514`.

The rule applies to both insert and update operations.

### Tarpaulin-rate validation

`public.validate_tarpaulin_rate()` validates the active state of the referenced:

- `public.tarpaulin_sizes` row
- `public.tarpaulin_materials` row

An active Tarpaulin rate requires both parents to be active.

An inactive Tarpaulin rate may preserve inactive parent references.

A missing parent row raises SQLSTATE `23503`.

An active rate using an inactive size or material raises SQLSTATE `23514`.

Activating an existing rate revalidates both parents.

### Protected-owner privileges

Migration 33 grants `swiftpress_function_owner` exactly these new
column-level reads:

#### `public.coverage_tiers`

- `id`
- `service_code`
- `trigger_type`
- `minimum_coverage_pct`
- `maximum_coverage_pct`
- `is_active`

#### `public.photo_print_options`

- `id`
- `category`

#### `public.tarpaulin_sizes`

- `id`
- `is_active`

#### `public.tarpaulin_materials`

- `id`
- `is_active`

These are twelve approved column-level `SELECT` privileges.

The protected owner receives no approved parent-table mutation privilege.

The protected owner does not retain:

- Persistent `CREATE` on schema `public`
- `BYPASSRLS`
- Unsafe inherited role membership
- Unsafe settable role membership

### ACL correction history

The first targeted Test 030 execution failed two function-execution ACL
assertions.

The original uncommitted statement order attempted to revoke function
execution after ownership transfer.

The migration session could not revoke the default privileges after ownership
had transferred, and the reset emitted four ineffective-revocation warnings.

Before staging or commitment, Migration 33 was corrected by moving the four
execution revocations before ownership transfer.

The corrected migration then passed:

- Local reset
- Final database lint
- All 36 targeted Test 030 assertions
- All 1,744 complete-suite assertions
- Function catalog review
- Trigger catalog review
- Column-privilege review
- Protected-role membership review

No correction migration was required because Migration 33 was uncommitted when
corrected.

### Deferred pricing and validation work

Migration 33 intentionally does not implement:

- `validate_service_contract`
- `validate_photo_option`
- `validate_tarpaulin_size`
- Inventory-usage selector compatibility
- Inventory-usage active-parent validation
- Automated Cost Computation
- Submission pricing
- Order pricing
- Payment workflows
- Row Level Security
- RLS policies
- Reporting views
- API code
- UI code
- Remote Supabase deployment

Those remain separate architecture-reviewed tasks.

### Immutability

Do not modify:

- Migration 33
- Test 030
- Migration 32
- Test 029
- Any earlier committed migration
- Any earlier permanent test

Any correction or extension requires:

1. Architecture review
2. A separately approved task
3. A new timestamped migration when database objects change
4. Corresponding permanent pgTAP coverage
5. Complete local verification before staging

## 9K. Service Contract and Tarpaulin Size Validation Boundary

Migration 34 implements:

- `public.validate_service_contract()`
- `public.validate_tarpaulin_size()`

The corresponding triggers are:

- `validate_service_contract`
  on `public.services`
- `validate_tarpaulin_size`
  on `public.tarpaulin_sizes`

### Service-contract validator

`public.validate_service_contract()`:

- Has no formal arguments.
- Returns `trigger`.
- Uses `plpgsql`.
- Is `VOLATILE`.
- Uses `SECURITY INVOKER`.
- Is owned by `swiftpress_function_owner`.
- Uses `search_path=pg_catalog`.
- Runs `BEFORE INSERT OR UPDATE FOR EACH ROW` on `public.services`.

It preserves the approved five-service SwiftPress catalog.

For B&W Print, Colored Print, and Book Binding, it requires:

- Registered orders enabled
- Walk-in orders enabled
- Automated File Analysis enabled
- Standard queue lane
- Queue-based estimates

For Photo Print, it requires:

- Registered orders enabled
- Walk-in orders enabled
- Automated File Analysis disabled
- Standard queue lane
- Queue-based estimates

For Tarpaulin Printing, it requires:

- Registered orders enabled
- Walk-in orders disabled
- Automated File Analysis disabled
- Exactly one file
- Tarpaulin queue lane
- Production-window estimates

The validator intentionally does not freeze:

- Standard-service maximum-file values
- Allowed extension arrays
- Allowed MIME-type arrays
- File-size limits
- Display names
- Active state
- Sort order
- Provisional state

Those remain configuration-driven within the approved system boundary.

### Tarpaulin settings singleton

Migration 34 establishes:

`public.tarpaulin_settings.id = 1`

when the row is absent.

The migration uses conflict-safe initialization and does not overwrite an
existing settings row.

The verified default values are:

- Measurement unit: feet
- Minimum dimensions: `1 × 1`
- Maximum dimensions: `6 × 25`
- Dimension increment: 1 foot
- Maximum quantity: 10
- Recommended resolution: 150 DPI
- Production basis: calendar days
- Provisional status: true

### Tarpaulin-size validator

`public.validate_tarpaulin_size()`:

- Has no formal arguments.
- Returns `trigger`.
- Uses `plpgsql`.
- Is `VOLATILE`.
- Uses `SECURITY DEFINER`.
- Is owned by `swiftpress_function_owner`.
- Uses `search_path=pg_catalog`.
- Runs `BEFORE INSERT OR UPDATE FOR EACH ROW` on
  `public.tarpaulin_sizes`.

It reads the required singleton settings row and enforces:

- Required settings presence
- Normalized dimensions where short side does not exceed long side
- Configured minimum short and long sides
- Configured maximum short and long sides
- Configured increment alignment
- Validation of both active and inactive size rows
- Revalidation when dimensions are updated

Missing settings raise SQLSTATE `55000`.

Invalid dimensions raise SQLSTATE `23514`.

### Protected-owner privileges

`swiftpress_function_owner` has exactly six new column-level `SELECT`
privileges on `public.tarpaulin_settings`:

- `id`
- `minimum_short_side_ft`
- `minimum_long_side_ft`
- `maximum_short_side_ft`
- `maximum_long_side_ft`
- `dimension_increment_ft`

The owner has no approved settings mutation privilege.

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The protected owner does not retain:

- Persistent schema `CREATE`
- Unsafe inheritable role membership
- Unsafe settable role membership
- `BYPASSRLS`

### Corrective implementation history

The first targeted Test 031 execution failed 13 assertions.

The original uncommitted validator used `FOR SHARE` while the protected owner
had only column-level `SELECT`.

That locking clause required a privilege incompatible with the approved
read-only security boundary.

Before staging or commitment:

- Executable `FOR SHARE` was removed.
- No `UPDATE` privilege was added.
- Test 031 was not changed or weakened.
- No correction migration was required.

The corrected implementation then passed:

- Local reset through all 34 migrations
- Final database lint
- All 41 targeted Test 031 assertions
- All 1,785 complete-suite assertions
- Function catalog review
- Trigger catalog review
- Column-privilege review
- Singleton settings review
- Protected-role membership review

### Catalog-query correction history

The first live catalog command failed because it attempted:

`ORDER BY function_identity::text`

where `function_identity` was a select-list alias.

The read-only query was corrected to order by the underlying catalog column.

No migration or permanent test change was needed.

### Deferred work

Migration 34 intentionally does not implement:

- `public.validate_photo_option()`
- Photo package JSON validation
- Parent-side Tarpaulin settings mutation protection
- Upload or submission validation
- Automated File Analysis processing
- Automated Cost Computation
- Payment or queue workflows
- Row Level Security
- RLS policies
- Views
- Reporting
- API code
- UI code
- Remote Supabase deployment

`public.validate_photo_option()` remains deferred pending a separate
architecture decision concerning the strict package JSON contract and
immutable existing test fixtures.

Migration 34 validates size inserts and updates against the settings visible
to the transaction. It does not prevent a later settings change from making an
existing size incompatible.

Parent-side settings mutation validation remains a separate
architecture-reviewed task.

### Immutability

Do not modify:

- Migration 34
- Test 031
- Migration 33
- Test 030
- Any earlier committed migration
- Any earlier permanent database test

Any correction or extension requires a separately approved task and a new timestamped migration when database objects must change.

## 9L. Inventory Usage Rule Selector Validation Boundary

Migration 35 implements:

- `public.validate_inventory_usage_rule()`

The corresponding trigger is:

- `validate_inventory_usage_rule`
  on `public.inventory_usage_rules`

### Function contract

`public.validate_inventory_usage_rule()`:

- Has no formal arguments.
- Returns `trigger`.
- Uses `plpgsql`.
- Is `VOLATILE`.
- Uses `SECURITY DEFINER`.
- Is owned by `swiftpress_function_owner`.
- Uses `search_path=pg_catalog`.
- Runs `BEFORE INSERT OR UPDATE FOR EACH ROW` on
  `public.inventory_usage_rules`.

The function validates persisted database configuration rather than trusting
frontend-provided selector classifications.

### B&W Print and Colored Print selector family

B&W Print and Colored Print inventory-usage rules may use:

- `paper_size`
- `coverage_tier_id`
- `finishing_code`

They may not use:

- `photo_option_id`
- `photo_material`
- `tarpaulin_material_id`
- `tarpaulin_addon_code`

### Book Binding selector family

Book Binding inventory-usage rules may use:

- `paper_size`
- `finishing_code`

They may not use:

- `coverage_tier_id`
- `photo_option_id`
- `photo_material`
- `tarpaulin_material_id`
- `tarpaulin_addon_code`

Book Binding does not use B&W or Colored page-coverage pricing.

### Photo Print selector family

Photo Print inventory-usage rules may use:

- `photo_option_id`
- `photo_material`
- `finishing_code`

They may not use:

- `paper_size`
- `coverage_tier_id`
- `tarpaulin_material_id`
- `tarpaulin_addon_code`

### Tarpaulin Printing selector family

Tarpaulin Printing inventory-usage rules may use:

- `tarpaulin_material_id`
- `tarpaulin_addon_code`

They may not use:

- `paper_size`
- `coverage_tier_id`
- `photo_option_id`
- `photo_material`
- `finishing_code`

### Selector requirement boundary

Migration 35 validates allowed and forbidden selector families.

It intentionally does not define:

- Required selectors
- Mutually exclusive compatible selectors
- Mandatory selector combinations
- A complete service-by-consumption-basis truth table

A selectorless rule remains valid when the rest of the row is compatible.

### Parent existence validation

The validator requires persisted records for:

- Service
- Inventory item
- Selected coverage tier
- Selected Photo Print option
- Selected finishing option
- Selected Tarpaulin material
- Selected Tarpaulin add-on

Missing persisted references fail with SQLSTATE `23503`.

### Active-parent validation

When `inventory_usage_rules.is_active = true`:

- The service must be active.
- The inventory item must be active.
- A selected coverage tier must be active.
- A selected Photo Print option must be active and orderable.
- A selected finishing option must be active.
- A selected Tarpaulin material must be active.
- A selected Tarpaulin add-on must be active.

Inactive inventory-usage rules may preserve inactive but otherwise compatible
parent configuration.

Inactive rules do not bypass:

- Parent existence checks
- Service-family compatibility
- Selector ownership
- Photo Studio exclusion
- Folder exclusion

### Coverage-tier ownership

When `coverage_tier_id` is supplied:

- The tier must exist.
- The tier's `service_code` must equal the rule's `service_code`.
- An active rule requires the tier to be active.

A coverage tier for B&W Print cannot be used by Colored Print, and a Colored
Print tier cannot be used by B&W Print.

### Photo Print option contract

When `photo_option_id` is supplied:

- The option must exist.
- `studio_display_only` is always rejected.
- An active rule requires the option to be active.
- An active rule requires the option to be orderable.

Photo Studio display-only rows cannot participate in inventory-usage rules,
including inactive rules.

### Finishing-option contract

When `finishing_code` is supplied:

- The option must exist.
- `folder` is always rejected.
- An active rule requires the option to be active.

Folder is excluded because it is not inventory-tracked under the approved
SwiftPress scope.

### Tarpaulin material contract

When `tarpaulin_material_id` is supplied:

- The material must exist.
- An active rule requires the material to be active.
- When the material has a non-null `inventory_item_id`, that item must equal
  the rule's `inventory_item_id`.

This prevents one Tarpaulin material from being associated with an unrelated
inventory item through an inventory-usage rule.

### Tarpaulin add-on contract

When `tarpaulin_addon_code` is supplied:

- The add-on must exist.
- An active rule requires the add-on to be active.

### Update-path behavior

The trigger runs on both insert and update.

Every update revalidates the complete proposed `NEW` row.

Updating a previously valid rule cannot introduce:

- An irrelevant selector
- An inactive parent while keeping the rule active
- A mismatched coverage tier
- A mismatched Tarpaulin inventory item
- A display-only Photo Studio option
- Folder finishing

### Error contract

Missing persisted references raise:

- SQLSTATE `23503`

Service-family, active-parent, ownership, Photo Studio, Folder, and related
semantic incompatibilities raise:

- SQLSTATE `23514`

### Protected-owner privileges

`swiftpress_function_owner` has the approved cumulative column-level
`SELECT` privileges required by protected functions.

For the Migration 35 dependency set, the verified cumulative catalog contains
22 column-level `SELECT` privilege rows across:

- `public.services`
- `public.inventory_items`
- `public.coverage_tiers`
- `public.photo_print_options`
- `public.finishing_options`
- `public.tarpaulin_materials`
- `public.tarpaulin_addon_options`

The protected owner has no approved mutation privilege on these tables or on
`public.inventory_usage_rules`.

Direct function execution is unavailable to:

- `PUBLIC`
- `anon`
- `authenticated`
- `service_role`

The protected owner does not retain:

- Persistent schema `CREATE`
- Unsafe inherited role membership
- Unsafe settable role membership
- `BYPASSRLS`

### Row-locking boundary

Migration 35 uses protected `SELECT` operations only.

It does not use:

- `FOR SHARE`
- `FOR UPDATE`
- `GRANT UPDATE`

Parent-side configuration-mutation protection remains a separate task.

### Test 032 correction history

The first Test 032 execution stopped after 19 assertions because the
`four_corner_eyelets` fixture violated the committed default-add-on contract.

The fixture incorrectly used:

- `is_default = false`

It was corrected to:

- `is_default = true`

The conflict-safe fixture update was also made authoritative for the relevant
default and provisional values.

No database constraint was weakened.

A later Test 032 run reached all 52 assertions but failed:

- The Book Binding valid-insert assertion because one UUID literal was
  malformed
- The final stored-row assertion because the Book Binding rule was not stored
  under the expected rule identifier

The final Book Binding fixture uses:

- Rule ID:
  `00000000-0000-0000-0000-000000320503`
- Inventory-item ID:
  `00000000-0000-0000-0000-000000320101`

After both bounded fixture corrections:

- Test 022 passed all 87 assertions.
- Test 032 passed all 52 assertions.
- The complete suite passed all 1,837 assertions.
- Migration 35 required no correction.
- No assertion was removed.
- No expected result was reduced.
- No existing constraint was weakened.

### Verified implementation

Final verification confirmed:

- One approved function
- One approved trigger
- No table creation
- No enum change
- No RLS or policy change
- No view creation
- No row-locking clause
- No mutation grant
- Local reset through all 35 migrations
- Database lint with no errors
- Immutable Test 022 with 87 assertions
- Test 032 with 52 assertions
- Complete suite with 32 files and 1,837 assertions
- One protected function catalog row
- One trigger catalog row
- 22 cumulative approved selector-table `SELECT` column privileges
- Zero relevant mutation privileges
- Safe protected-role membership

### Deferred work

Migration 35 intentionally does not implement:

- Required-selector combinations
- `consumption_basis` service-family validation
- `formula_parameters` semantic validation
- Inventory consumption calculation
- Inventory deduction
- Branch-inventory locking
- Inventory transaction creation
- Restocking
- Reconciliation
- Parent-side configuration update protection
- Parent deactivation coordination
- Provisional approval or promotion
- `public.validate_photo_option()`
- Photo package JSON validation
- Row Level Security
- RLS policies
- Views
- Reports
- Application code
- API code
- UI code
- Remote Supabase deployment

A later parent-side lifecycle package must address configuration changes that
could invalidate existing active inventory-usage rules.

### Immutability

Do not modify:

- Migration 35
- Test 032
- Migration 34
- Test 031
- Any earlier committed migration
- Any earlier permanent database test

Any correction or extension requires:

1. Architecture review
2. A separately approved task
3. A new timestamped migration when database behavior must change
4. Corresponding permanent pgTAP coverage
5. Complete local verification before staging

## 10. Next.js Rules

Before writing or modifying Next.js code:

1. Read the relevant documentation in `node_modules/next/dist/docs/`.
2. Inspect the installed Next.js version.
3. Review breaking changes and deprecation notices.
4. Inspect existing application conventions.
5. Do not rely only on remembered Next.js behavior.

Do not modify routing, rendering, server actions, caching, middleware,
configuration, or project structure until the local documentation has been
reviewed.

## 11. Required Planning Workflow

Before implementation, perform a separate read-only planning stage.

Planning workflow:

1. Read this `AGENTS.md`.
2. Read `docs/development-progress.md`.
3. Read `docs/vertical-implementation-plan.md`.
4. Read the relevant sections of:
   - `docs/architecture/system-specification.md`
   - `docs/architecture/physical-database-schema.md`
5. Consult the archival PDFs under `project-reference/` only when the tracked
   Markdown content is incomplete, unclear, or inconsistent.
6. Confirm the current Git branch.
7. Inspect Git status.
8. Inspect the current local and remote HEAD values.
9. Inspect the latest commits.
10. Inspect all repository files relevant to the candidate workflow.
11. Inspect relevant migrations and permanent tests.
12. Identify the next dependency-safe incomplete end-to-end workflow step.

When selecting a candidate under the vertical implementation approach:

1. Prioritize the current approved delivery target.
2. Identify only the database, backend, frontend, security, accessibility, and
   test dependencies required for the same workflow result.
3. Prefer a complete bounded vertical slice over unrelated horizontal work.
4. Do not include Super Admin-only functionality unless it is a genuine
   dependency of the currently approved workflow.
5. Do not combine unrelated workflows merely to reduce package count.
6. Do not skip security, validation, accessibility, testing, or architecture
   review to accelerate delivery.
7. Do not assume that a migration is required.
8. Select verification according to the actual task type.

After candidate identification:

1. Produce repository findings.
2. Report conflicts and unresolved requirements.
3. List the exact proposed files.
4. List the files that must remain unchanged.
5. Do not create or modify files.
6. Send the findings to the SwiftPress architecture review.
7. Wait for the approved 11-section implementation package.

Codex findings are analysis, not final architecture approval.

Do not proceed directly from a Codex plan to implementation without
architecture approval.

## 12. Required Pre-Implementation Workflow

Before changing any file:

1. Re-read this `AGENTS.md`.
2. Read the approved implementation package.
3. Confirm the branch is `database-architecture`.
4. Inspect `git status --short --branch`.
5. Inspect the current HEAD.
6. Confirm the working tree is clean or contains only explicitly understood
   changes.
7. Inspect the authoritative specification and physical-schema sections.
8. Inspect all direct dependency migrations.
9. Inspect existing permanent test conventions.
10. List the exact files that will be created or modified.
11. List files that must remain unchanged.
12. Confirm that no completed migration will be modified.
13. Report any package-to-repository conflict before editing.

Do not begin implementation while unexpected uncommitted changes exist.

Do not overwrite, restore, or discard user changes.

## 13. Implementation Rules

During implementation:

- Work on one explicitly approved package at a time.
- Create or modify only the exact files approved by the package.
- Do not create a migration unless the approved task changes database objects
  or database behavior.
- When a migration is required, create only the approved CLI-generated
  migration and its approved permanent pgTAP test.
- When a migration is not required, do not create migration or pgTAP files
  merely to preserve an earlier database-only workflow.
- Do not modify a committed migration.
- Do not modify a committed permanent database test.
- Do not perform unrelated refactoring.
- Do not rename unrelated files.
- Do not reformat unrelated code.
- Do not upgrade dependencies unless explicitly approved.
- Do not install packages unless explicitly approved.
- Do not update `AGENTS.md` during technical implementation.
- Do not update `docs/development-progress.md` before implementation is
  verified.
- Do not weaken constraints to make tests pass.
- Do not disable tests.
- Do not suppress meaningful warnings.
- Do not fabricate command output.
- Do not claim completion without actual execution evidence.
- Do not continue after discovering an architecture conflict.
- Report follow-up dependencies instead of silently adding them.

When the approved package provides complete file content, use it exactly unless
current repository evidence reveals a conflict.

When a conflict is discovered:

1. Stop.
2. Preserve the current user changes.
3. Identify the affected file and instruction.
4. Report the exact conflict.
5. Wait for architecture resolution before deviating.

Under the vertical implementation approach:

- One approved package may contain tightly coupled database, backend, frontend,
  storage, security, accessibility, and test changes when every change is
  required for the same complete workflow result.
- Do not combine unrelated workflows merely to reduce the number of packages.
- Shared logic must be implemented once and reused where the approved role
  differences permit reuse.
- Registered Customer, Guest/Walk-in Customer, Branch Admin, and Super Admin
  distinctions must remain explicit.
- Temporary shortcuts are prohibited.
- Duplicate authoritative business logic is prohibited.
- Hardcoded authoritative prices, totals, statuses, queue positions, claim
  validity, and inventory deductions are prohibited.
- Frontend-controlled protected state is prohibited.
- Unfinished functionality must remain unavailable or be clearly documented as
  outside the current QA scope.
- A package must remain small enough for complete code review and meaningful
  failure diagnosis.

## 14. Testing Requirements

Every new database migration requires permanent pgTAP coverage.

Tests must verify all applicable behavior, including:

- Table existence
- Exact columns
- PostgreSQL data types
- Nullability
- Defaults
- Primary keys
- Foreign keys
- Delete actions
- Unique constraints
- Check constraints
- Indexes
- Enum dependencies
- Row-Level Security enablement
- Grants
- Policies
- Function ownership
- Function security
- Safe `search_path`
- Trigger behavior
- Lifecycle restrictions
- Append-only behavior
- Immutability behavior
- Registered-user behavior
- Walk-in behavior
- Data-integrity rules
- Explicit absence of unapproved objects

Required database verification normally includes:

1. Local Supabase reset
2. Database lint
3. Targeted permanent pgTAP test
4. Complete database test suite
5. Git diff review
6. Final working-tree review

Use repository-approved commands and inspect current scripts before running
them.

Never claim that a command or test passed unless actual command output proves
it.

Report:

- Exact command
- Exit result
- Test file count
- Assertion count
- Warnings
- Failures
- Skipped tests
- Unexpected output

Do not target a linked remote or production Supabase project during local
verification.

## 15. Git Restrictions

The human developer controls Git write operations.

Codex must not:

- Stage files
- Commit
- Amend commits
- Push
- Force-push
- Merge
- Rebase
- Create branches
- Switch branches
- Delete branches
- Rewrite history
- Reset repository history
- Delete untracked files
- Restore or discard user changes
- Modify Git configuration

At the end of implementation, report:

- Current branch
- Current HEAD
- `git status --short --branch`
- Changed-file list
- `git diff --stat`
- Complete diff for every changed file
- Files intentionally unchanged

Stop for architecture and human review before staging, committing, pushing,
merging, or deploying.

## 16. Security and Data-Integrity Restrictions

Never expose, print, copy, modify, or commit:

- `.env` contents
- Supabase service-role keys
- Supabase access tokens
- Database passwords
- GitHub access tokens
- OpenAI API keys
- Authentication secrets
- Production credentials
- Private customer data
- Customer-uploaded files
- Session tokens
- Raw claim-token credentials
- PIN values
- Encryption keys

Do not:

- Target remote or production Supabase
- Run `supabase link`
- Run `supabase db push`
- Disable Row-Level Security
- Bypass approved policies
- Grant broader access than approved
- Use unrestricted destructive commands
- Add secrets to prompts, logs, tests, fixtures, or source files
- Commit files under `project-reference/` without explicit approval

Prohibited destructive commands include:

- `git reset --hard`
- `git clean -fd`
- `git push --force`
- Commands that delete migrations
- Commands that rewrite Git history
- Commands that reset or modify a remote database

When a command may be destructive or accesses resources outside the workspace,
explain its purpose and request one-time human approval.

Use manual approvals. Do not request or recommend unrestricted Full Access.

## 17. Codex Operating Boundaries

Codex is a supervised executor and reviewer.

Codex may:

- Inspect repository files
- Read approved local reference documents
- Search migrations and tests
- Explain code
- Analyze dependencies
- Prepare approved changes
- Create approved local files
- Run approved local verification
- Review uncommitted diffs
- Diagnose failures
- Recommend corrections

Codex may not independently:

- Redesign architecture
- Select the next application table
- Add unapproved features
- Change the physical schema
- Change migration order
- Modify completed migrations
- Commit or push
- Merge branches
- Deploy
- Access production systems
- Approve its own implementation
- Treat generated output as automatically correct

Human and architecture review are required before accepting generated changes.

## 18. Required SwiftPress Task Response Format

For every SwiftPress implementation plan and completion report, use these exact
sections in this order:

1. Phase and Task Identification
2. Requirement and Architecture Alignment
3. Concepts to Understand First
4. Approved Task Scope
5. Implementation Plan
6. Complete Developer Execution Process
7. Code Explanation and Interaction Map + simple layman's summary
8. Security and Data-Integrity Review
9. Simplest Explanation of what has been achieved
10. Task-specific Acceptance Criteria & Verification Steps
11. Final Commit & Project Documentation Update

Clearly distinguish:

- Verified completed work
- Planned work
- Instructions
- Expected results
- Actual execution results
- Assumptions
- Deviations
- Blockers

For vertical implementation packages:

- The package may span multiple technical layers only when every change is
  necessary for the same approved workflow slice.
- Sections 1, 2, 3, 5, 7, 8, and 9 should remain concise unless complexity
  requires detail.
- Section 4 must define the exact cross-layer scope and exclusions.
- Section 6 must provide complete implementation instructions and code.
- Section 10 must include all task-relevant database, application, security,
  accessibility, and integration verification.

Do not claim that local implementation, testing, committing, pushing, or
synchronization occurred without actual execution evidence.

## 19. Required Completion Handoff

At the end of implementation, report:

1. Approved scope completed
2. Files created
3. Files modified
4. Files intentionally unchanged
5. Commands executed
6. Exact test totals and results
7. Git diff summary
8. Working-tree status
9. Assumptions
10. Deviations from the approved package
11. Remaining risks or blockers
12. Suggested commit message
13. Required `AGENTS.md` progress changes
14. Required `docs/development-progress.md` changes

After Codex reports completion:

1. Send the implementation evidence to the architecture review.
2. Wait for final approval.
3. Let the human developer stage, commit, and push.
4. Verify local and remote synchronization.
5. Update `AGENTS.md`.
6. Update `docs/development-progress.md`.
7. Commit the documentation update separately unless explicitly approved as
   part of the implementation task.

## 20. Final Operating Principle

Use this workflow for every remaining SwiftPress task:

```text
Architecture identifies the next dependency-safe incomplete end-to-end
workflow slice, prioritizing the current approved delivery target
→ Codex performs a read-only repository, document, and cross-layer dependency
review
→ Architecture resolves discrepancies and approves the exact bounded scope
→ Architecture provides the complete 11-section implementation package
→ Codex implements only the approved changes
→ Codex runs all task-relevant verification
→ Architecture reviews the actual diff and execution evidence
→ Human developer stages, commits, and pushes
→ Local and remote synchronization is verified
→ Progress documentation is updated
→ The next dependency-safe workflow slice begins
```

This workflow remains applicable through:

- the first three-module QA milestone;
- QA defect resolution;
- Super Admin implementation;
- configuration and inventory administration;
- reporting;
- final security closure;
- acceptance testing;
- and full system completion.

Correctness, architecture alignment, migration immutability, security, data
integrity, accessibility, testability, and maintainability take priority over
speed.

Vertical implementation improves delivery efficiency by completing connected
workflows.

It must not be used to remove safeguards, bypass architecture review, weaken
verification, or alter the approved SwiftPress system design.