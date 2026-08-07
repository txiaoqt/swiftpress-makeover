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


## Current Verified Project Checkpoint

- Current phase:
  Phase 3 — Post-Table Database Implementation
- Current delivery track:
  Vertical Slice A — Shared Application and Authorization Foundation
- Current sub-slice:
  Slice A.2 — Authentication & Authorization Foundation
- Current functional module:
  Authentication
- Current module branch:
  `module-auth`
- Latest completed implementation package:
  AUTH PACKAGE 1 — Registered-Customer Email Authentication Foundation
- Completed AUTH PACKAGE 1 slices:
  - AUTH-1A — Supabase SSR and Session Foundation
  - AUTH-1B — Registered-Customer Email/Password Sign Up
  - AUTH-1C — Registered-Customer Email/Password Sign In
- Application tables completed:
  40 of 40
- Migration files completed:
  37
- Permanent database pgTAP test files:
  34
- Passing database assertions:
  1,881
- Latest completed migration:
  `20260807102530_lock_down_application_base_table_access.sql`
- Latest permanent database test:
  `034_application_base_table_access_lockdown.test.sql`
- Latest database implementation commit:
  `3021ad3a04fe37e24832d72267c29035250b379b`
- Latest database implementation commit message:
  `feat(db): lock down application base table access`
- Latest application implementation commit:
  `ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4`
- Latest application implementation commit message:
  `feat(auth): add registered customer email authentication`
- AUTH PACKAGE 1 implementation synchronization:
  local `module-auth` and `origin/module-auth` matched at
  `ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4`
  with 0 ahead and 0 behind
- Authentication dependency baseline:
  - Next.js `16.2.10`
  - React `19.2.4`
  - `@supabase/ssr` `0.12.4`
  - `@supabase/supabase-js` `2.111.0`
- Registered-Customer signup:
  Implemented and verified
- Registered-Customer email confirmation:
  Required and verified locally through Supabase Auth and Mailpit
- Registered-Customer sign-in:
  Implemented and verified
- Supabase browser client:
  Implemented through `@supabase/ssr`
- Supabase server client:
  Implemented through cookie-aware `@supabase/ssr`
- Next.js session-refresh Proxy:
  Implemented
- Server-side session verification foundation:
  Uses `supabase.auth.getClaims()`
- Registered-Customer profile provisioning:
  Verified through the existing Migration 36 trigger
- Verified customer profile state:
  - `role = customer`
  - `branch_id = NULL`
  - `is_active = true`
- Authentication application verification:
  - TypeScript: PASS
  - ESLint: PASS
  - production build: PASS
  - `/register`: HTTP 200
  - `/login`: HTTP 200
  - unverified sign-in rejection: PASS
  - verified sign-in: PASS
  - successful post-sign-in redirect: PASS
  - responsive mobile, tablet, and desktop usability: PASS
- Database regression after AUTH PACKAGE 1:
  - Test 033: 37 assertions, PASS
  - Test 034: 7 assertions, PASS
  - complete permanent suite: 34 files, 1,881 assertions, PASS
- Current direct application-table access state:
  `PUBLIC`, `anon`, and `authenticated` have no direct privileges on the
  40 SwiftPress application base tables
- Authorization-helper execution state:
  `authenticated` retains `EXECUTE` on all six approved authorization helpers
- Current RLS-enabled application-table count:
  0
- Row Level Security status:
  Mandatory and intentionally not yet implemented
- Direct frontend `public.profiles` insertion:
  Prohibited and not implemented
- Frontend role assignment:
  Prohibited and not implemented
- Frontend branch assignment:
  Prohibited and not implemented
- Service-role use in browser/application Authentication code:
  Prohibited and not implemented
- Remote Supabase database deployment:
  Not performed
- Hosted Supabase Auth deployment/configuration:
  Not performed
- Application deployment:
  Not performed
- UI status:
  Functional Authentication interfaces are implemented; final UI/Design
  Fidelity Pass remains deferred under the approved functional-first strategy
- Authentication module completion status:
  In progress; AUTH PACKAGE 1 is complete, but the full Authentication and
  authorization module is not yet complete
- Remaining Authentication/Security work includes:
  - Forgot Password
  - Reset Password
  - dedicated verification-completion UX where required
  - Google OAuth
  - OAuth callback
  - sign-out
  - role-aware routing
  - protected-route enforcement
  - Registered-Customer branch selection
  - Registered-Customer authenticated application flow
  - Row Level Security
  - RLS policies

AUTH PACKAGE 1 establishes customer identity creation, required email
verification, email/password sign-in, and the browser/server Supabase session
foundation.

Authentication does not override Migration 37.

A successfully authenticated user does not receive unrestricted direct access
to SwiftPress application base tables.

The next implementation package must be selected through a fresh architecture review. Do not assume that completion of AUTH PACKAGE 1 authorizes any specific remaining Authentication feature.


## Registered-Customer Profile Provisioning Foundation

Migration 36 and Permanent Test 033 are complete, verified, committed, pushed,
and immutable.

### Implementation Files

- `supabase/migrations/20260806180857_create_registered_customer_profile_provisioning.sql`
- `supabase/tests/database/033_registered_customer_profile_provisioning.test.sql`

### Implementation Commit

- Commit:
  `c16bea5a2dc3740e602e1d9f1fb881806e1f355a`
- Message:
  `feat(db): provision registered customer profiles`

### Provisioning Contract

`public.provision_registered_customer_profile()` is a protected
`AFTER INSERT` trigger function for `auth.users`.

It creates a matching `public.profiles` record only for an approved
self-service Registered Customer account created through:

- Email/password registration with
  `raw_user_meta_data.swiftpress_account_type = customer`
- Google OAuth identified through
  `raw_app_meta_data.provider = google`

The function inserts only:

- `id`
- `full_name`

The existing `public.profiles` database defaults determine:

- `role = customer`
- `branch_id = NULL`
- `is_active = true`

User-supplied metadata must never control:

- Role
- Branch assignment
- Activation status
- Staff authorization

### Email/Password Registration Rules

Email/password customer registration requires a nonblank string
`raw_user_meta_data.full_name`.

The name is trimmed before storage.

A missing, blank, or non-string customer name fails with SQLSTATE `23514` and
rolls back the corresponding `auth.users` insertion.

### Google OAuth Rules

Google customer registration resolves the profile name in this order:

1. Nonblank string `raw_user_meta_data.full_name`
2. Nonblank string `raw_user_meta_data.name`
3. Nonblank email local part
4. Otherwise fail with SQLSTATE `23514`

### Staff-Account Boundary

Unmarked email users and staff-style users are not automatically provisioned.

Branch Admin and Super Admin accounts remain the responsibility of a separate
protected administrative workflow.

### Security Contract

`public.provision_registered_customer_profile()` is:

- `SECURITY DEFINER`
- `VOLATILE`
- `LANGUAGE plpgsql`
- Owned by `swiftpress_function_owner`
- Configured with `search_path=pg_catalog`
- Not directly executable by `PUBLIC`, `anon`, `authenticated`, or
  `service_role`

The protected function owner has exactly:

- `USAGE` on schema `public`
- Column-level `INSERT` on `public.profiles.id`
- Column-level `INSERT` on `public.profiles.full_name`

The protected function owner has:

- No table-level profile mutation privilege
- No `auth.users` mutation privilege
- No retained `CREATE` privilege on schema `public`
- No unsafe inheritable or settable role membership

### Verification

- Local Supabase reset:
  PASS; all 36 migrations applied
- Database lint:
  PASS; no schema errors found
- Permanent Test 033:
  PASS; 37 assertions
- Immutable Test 001:
  PASS; 55 assertions
- Immutable Test 028:
  PASS; 76 assertions
- Complete database suite:
  PASS; 33 files and 1,874 assertions
- Function catalog review:
  PASS
- Trigger catalog review:
  PASS
- Privilege review:
  PASS
- Remote Supabase deployment:
  Not performed

### Remaining Authentication Work

Migration 36 does not complete:

- Email-confirmation configuration
- Google OAuth provider configuration
- OAuth callback handling
- Supabase browser/server client architecture
- Registration and sign-in interfaces
- Password recovery
- Verification interfaces
- Role-aware routing
- Route protection
- Row Level Security and policies
- Branch Admin or Super Admin account provisioning

## Slice A.1 — Public Application Foundation, Homepage, and Shared Error Experience

Slice A.1 is complete, architecture-reviewed, committed, pushed, synchronized,
and functionally approved.

### Implementation Commit

- Commit:
  `40695bd1e6d1527fe1d40855b9768d0fc8b2f6be`
- Message:
  `feat(app): build public application foundation`
- Branch:
  `database-architecture`
- Local and remote implementation HEAD:
  `40695bd1e6d1527fe1d40855b9768d0fc8b2f6be`
- Synchronization:
  0 ahead and 0 behind

### Scope

Slice A.1 established the public SwiftPress application foundation without
introducing authentication, authorization, protected database access, or new
database behavior.

The package:

- Replaced the starter Next.js homepage
- Established the SwiftPress public homepage structure
- Added shared public navigation
- Added shared branding
- Added reusable public action controls
- Added the five approved orderable service presentations
- Added Registered Customer workflow information
- Added Guest/Walk-in workflow information
- Added custom Not Found handling
- Added route-level error handling
- Added global application error handling
- Removed the temporary database-connection test route
- Removed the obsolete primitive browser-only Supabase client

### Files Modified

- `app/globals.css`
- `app/layout.tsx`
- `app/page.tsx`

### Files Created

- `app/error.tsx`
- `app/global-error.tsx`
- `app/not-found.tsx`
- `components/brand/swiftpress-wordmark.tsx`
- `components/feedback/error-state.tsx`
- `components/home/hero-section.tsx`
- `components/home/how-it-works-section.tsx`
- `components/home/services-section.tsx`
- `components/layout/public-footer.tsx`
- `components/layout/public-header.tsx`
- `components/ui/action-link.tsx`

### Files Removed

- `app/test/page.tsx`
- `lib/supabase.ts`

### Implementation Diff

- Changed paths:
  16
- Insertions:
  708
- Deletions:
  144

### Public Homepage Functional Contract

The homepage presents exactly the five approved orderable SwiftPress services:

1. Black-and-White Printing
2. Colored Printing
3. Book Binding
4. Photo Print
5. Tarpaulin Printing

The homepage does not present:

- Scanned Document
- Photo Studio as an orderable service
- An invented sixth service
- Authoritative prices
- Testimonials
- Newsletter/email capture
- Social-media promotion
- Unsupported same-day guarantees
- Unsupported promotional claims

Tarpaulin Printing is explicitly identified as available to Registered
Customers only.

### Registered Customer Public Workflow

The public application foundation explains that a Registered Customer:

1. Uses a permanent verified SwiftPress account
2. Chooses an active branch before the first file upload
3. Chooses an eligible service
4. Uploads and configures files
5. Reviews the SwiftPress-calculated cost
6. Proceeds through the approved registered payment workflow
7. Tracks and claims the completed order

The public interface does not yet implement those authenticated operations.

### Guest/Walk-in Public Workflow

The public application foundation explains that a Guest/Walk-in Customer:

1. Starts from a QR code displayed at a physical SwiftPress branch
2. Uses the branch associated with that QR code
3. Uses an eligible walk-in service
4. Uploads and configures files
5. Reviews the calculated cost
6. Pays through Cash or counter GCash
7. Tracks and claims through the temporary branch-linked workflow

Walk-in Tarpaulin ordering is not presented or permitted.

### Authentication Boundary

Slice A.1 intentionally does not implement:

- Email/password registration
- Sign-in
- Email verification
- Password recovery
- Google OAuth
- OAuth callback handling
- Supabase browser client architecture
- Supabase server client architecture
- Session refresh
- Role-aware routing
- Branch-aware authorization
- Route protection
- Row Level Security
- Database policies

The `/login` and `/register` destinations are reserved for later approved
authentication work.

Their current Not Found behavior is expected until the authentication package
implements those routes.

### Supabase Client Boundary

The obsolete file:

`lib/supabase.ts`

was removed.

That file represented only a primitive browser-side Supabase client and was not
suitable as the final SwiftPress Next.js server/client authentication
architecture.

The correct browser/server Supabase client architecture must be established in
a separately approved authentication package.

### Temporary Development Route Cleanup

The temporary route:

`app/test/page.tsx`

was removed.

It directly accessed the development-only `test_connection` relation and was
not part of the approved SwiftPress production application.

### Next.js Framework Verification

Installed framework version:

`Next.js 16.2.10`

The implementation reviewed the installed local Next.js documentation under:

`node_modules/next/dist/docs/`

Relevant documentation included:

- `page.md`
- `layout.md`
- `error.md`
- `not-found.md`
- Metadata documentation
- Link documentation

The installed Next.js 16.2 error contract confirmed:

- `error.tsx` is a Client Component
- `global-error.tsx` is a Client Component
- `unstable_retry()` is the preferred retry mechanism for the applicable
  error-boundary case
- `global-error.tsx` must provide its own `<html>` and `<body>`
- Global error behavior is documented inside `error.md`; a separate
  `global-error.md` file is not required

Files under `node_modules/next/dist/docs/` are installed framework
documentation only.

They must not be edited, treated as SwiftPress project documentation, or
committed as project artifacts.

### Error and Not-Found Foundation

The application now includes:

- Custom Not Found handling
- Route-level error handling
- Global application error handling
- Shared `ErrorState`
- Retry behavior using `unstable_retry()`
- Return Home behavior

Raw `error.message`, stack traces, database output, secret values, and other
internal error details are not rendered to users.

### Security Boundary

Slice A.1 contains no:

- Supabase client creation
- Service-role usage
- Authentication-state fabrication
- Role assignment
- Branch authorization
- Protected database query
- Payment-success authority
- Queue-position authority
- Inventory authority
- Claim-token authority
- Order-status authority

Frontend code does not authoritatively control protected SwiftPress state.

### Application Verification

Final verification results:

- Source whitespace:
  PASS
- TypeScript:
  PASS
- ESLint:
  PASS
- Next.js production build:
  PASS
- `git diff --check`:
  PASS
- Exact 16-path implementation boundary:
  PASS
- Nothing staged before architecture approval:
  PASS
- Homepage `/` runtime:
  PASS; HTTP 200
- Desktop responsive verification at 1440px:
  PASS
- Tablet responsive verification at 768px:
  PASS
- Mobile responsive verification at 360px:
  PASS
- Keyboard navigation:
  PASS
- Visible focus:
  PASS
- Custom Not Found page:
  PASS
- Return Home:
  PASS

The production build generated the expected current public application routes:

- `/`
- `/_not-found`

### Warnings and Corrections

The following nonblocking warnings or implementation-support issues occurred:

- Git reported LF-to-CRLF conversion warnings for existing application files.
  These did not cause `git diff --check` failure.
- Next.js reported a local slow-filesystem development warning.
  This affects local development performance only.
- The original verification package referenced the `rg` command, but Ripgrep
  was not installed in the local Windows environment.
  Verification was corrected to use native PowerShell `Select-String`.
- The original local Next.js documentation check incorrectly expected a
  separate `global-error.md`.
  Installed Next.js 16.2.10 documentation proved that Global Error is
  documented inside `error.md`.
- Next.js initially warned about `scroll-behavior: smooth` on the root element.
  The implementation was corrected with
  `data-scroll-behavior="smooth"` and the warning no longer appeared.
- `/login` and `/register` currently return Not Found because authentication
  routes are intentionally deferred.

None of these warnings block Slice A.1 completion.

### Database State

Slice A.1 made no database change.

The verified database baseline therefore remains:

- 40 of 40 application tables
- 36 migrations
- 33 permanent pgTAP files
- 1,874 passing database assertions

No database reset, database lint, targeted pgTAP test, or complete database
regression run was required for this application-only package.

No remote Supabase database operation was performed.

### Functional Versus Visual Completion

SwiftPress now distinguishes functional completion from final visual-fidelity
completion.

For current implementation packages, priority is:

1. Correct approved functionality
2. Correct system content
3. Correct architecture
4. Correct security and authorization boundaries
5. Data integrity
6. Responsive and accessible usability
7. Task-relevant verification

Exact final visual fidelity is intentionally deferred until the functional
modules are complete.

The later dedicated UI/Design Fidelity Pass will align the application with the
approved supplied designs, including where applicable:

- Exact colors
- Typography
- Font family
- Font weights
- Spacing
- Component dimensions
- Border radii
- Shadows
- Icon treatment
- Detailed responsive presentation
- Final Figma fidelity

Deferring visual fidelity must never be used to defer:

- Required functionality
- Required content
- Security
- Authorization
- Validation
- Data integrity
- Accessibility
- Responsive usability
- Error handling

### Completion Decision

Slice A.1 — Public Application Foundation, Homepage, and Shared Error Experience
is functionally complete.

Its implementation is:

- Architecture-reviewed
- Verified
- Committed
- Pushed
- Synchronized

The next implementation package requires a new independent architecture review.

Authentication and authorization foundation work remains incomplete and must
not be assumed approved solely because Slice A.1 is complete.

## Slice A.2a — Authentication-Safe Application Base-Table Access Lockdown

Migration 37 and Permanent Test 034 are complete, architecture-reviewed,
verified, committed, pushed, synchronized, and immutable.

### Implementation Files

- `supabase/migrations/20260807102530_lock_down_application_base_table_access.sql`
- `supabase/tests/database/034_application_base_table_access_lockdown.test.sql`

### Implementation Commit

- Commit:
  `3021ad3a04fe37e24832d72267c29035250b379b`
- Message:
  `feat(db): lock down application base table access`
- Branch:
  `database-architecture`
- Local and remote implementation HEAD:
  `3021ad3a04fe37e24832d72267c29035250b379b`
- Synchronization:
  0 ahead and 0 behind

### Purpose

Slice A.2a established a fail-closed direct-access boundary for all 40 approved
SwiftPress application base tables before real browser authentication is
connected.

The package prevents the browser-facing PostgreSQL roles:

- `PUBLIC`
- `anon`
- `authenticated`

from receiving direct base-table privileges merely because a user is anonymous
or has authenticated through Supabase Auth.

This package is an authentication-security prerequisite.

It does not complete authentication or Row Level Security.

### Direct Base-Table Access Contract

Migration 37 executes:

`REVOKE ALL PRIVILEGES`

against exactly the 40 approved SwiftPress application tables for:

- `PUBLIC`
- `anon`
- `authenticated`

The migration does not grant replacement direct table access.

The permanent contract therefore establishes:

- `PUBLIC` has no direct SwiftPress application-table privileges
- `anon` has no direct SwiftPress application-table privileges
- `authenticated` has no direct SwiftPress application-table privileges
- No residual direct column privileges remain for those roles on the protected
  application-table set

### Protected Application Table Set

The lockdown applies to exactly:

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

No application table was added, removed, renamed, or structurally changed.

### Authorization Helper Preservation

Migration 37 does not revoke approved function execution.

The `authenticated` role retains `EXECUTE` on all six existing authorization
helpers:

- `public.current_profile_id()`
- `public.current_user_role()`
- `public.current_branch_id()`
- `public.is_super_admin()`
- `public.is_branch_admin_for(uuid)`
- `public.can_access_branch(uuid)`

This establishes the intended distinction between:

- Direct table access
- Approved protected helper execution

Authenticated users do not receive broad base-table access merely because they
can execute an approved authorization helper.

### Registered-Customer Provisioning Preservation

Migration 37 does not modify:

- `public.provision_registered_customer_profile()`
- `provision_registered_customer_profile_after_auth_insert`
- `swiftpress_function_owner`
- The existing least-privilege profile provisioning grants
- The existing trigger on `auth.users`

Permanent Test 033 continued to pass after Migration 37.

### Row Level Security Boundary

Migration 37 intentionally does not:

- Enable Row Level Security
- Disable Row Level Security
- Create an RLS policy
- Modify an RLS policy
- Drop an RLS policy

The verified application-table RLS count after Migration 37 remains:

`0`

This is not the final security state.

Row Level Security remains mandatory before QA readiness and before direct
workflow access is granted to browser-facing roles.

Future RLS packages must introduce only the minimum required table privileges
and matching row policies for each approved workflow while preserving protected
function behavior.

### Service Role Boundary

Migration 37 does not modify `service_role`.

The service role remains a separately governed trusted-server capability.

It must never be exposed to browser/client code.

### Default-Privilege Boundary

Migration 37 does not alter:

- Schema default privileges
- Sequence privileges
- Function privileges
- Future-object privilege defaults

It performs a bounded explicit revoke against the existing exact application
table set only.

Future database objects must continue to receive explicit security review.

### Database Structure Boundary

Migration 37 creates no:

- Table
- Column
- Constraint
- Index
- Function
- Trigger
- Policy
- View
- Enum
- Sequence
- Application data

It changes only direct table privileges.

### Permanent Test 034

Permanent Test 034 contains 7 assertions.

It verifies:

1. The lockdown contract enumerates exactly 40 application tables
2. All 40 approved application tables exist
3. `PUBLIC`, `anon`, and `authenticated` have no direct table ACL on those
   tables
4. No residual column privileges exist for those roles
5. `anon` has no effective direct application-table privileges
6. `authenticated` has no effective direct application-table privileges
7. `authenticated` retains `EXECUTE` on all six approved authorization helpers

### Verification Results

Final implementation verification:

- Local Supabase database reset:
  PASS
- Migrations applied:
  37 of 37
- Database lint:
  PASS
- Schema errors:
  0
- Targeted Test 034:
  PASS; 7 of 7 assertions
- Immutable Test 001:
  PASS; 55 of 55 assertions
- Immutable Test 028:
  PASS; 76 of 76 assertions
- Immutable Test 033:
  PASS; 37 of 37 assertions
- Complete permanent suite:
  PASS; 34 files and 1,881 assertions
- Direct browser-facing table privilege catalog:
  PASS; 0 rows
- Authorization-helper execution catalog:
  PASS; all 6 helpers remain executable by `authenticated`
- RLS-enabled application-table count:
  0
- `git diff --check`:
  PASS
- Exact implementation boundary:
  PASS; exactly 2 files
- No earlier migration modified:
  PASS
- No earlier permanent test modified:
  PASS
- Nothing staged before architecture approval:
  PASS

### Local Supabase Recovery During Implementation

Before Migration 37 creation, the existing local Supabase database container
was found stopped.

Observed database container state included:

- Container:
  `supabase_db_swiftpress`
- Exit code:
  `137`
- `OOMKilled`:
  false
- Persistent database volume:
  present

PostgreSQL logs showed that the database had previously completed automatic
recovery and reached:

`database system is ready to accept connections`

No PostgreSQL corruption, missing-volume, or schema failure was identified.

The local stack was recovered through the normal Supabase local-development
stop/start workflow.

No Docker container, volume, or database data was manually deleted.

The later clean local database reset successfully reconstructed the database
through all 37 migrations.

### Verification-Script Correction

The first static security guard incorrectly scanned SQL comments together with
executable SQL.

Because the migration comments stated that the migration did not:

`disable Row Level Security`

the original scanner falsely matched the prohibited-operation expression:

`DISABLE ROW LEVEL SECURITY`

No prohibited SQL existed.

The verification was corrected to remove SQL line comments before semantic
prohibited-operation scanning.

The corrected guard verifies executable SQL rather than documentation comments.

This was a verification-script correction only.

Migration 37 did not require a corresponding SQL change.

### Terminal Rendering Artifact

During final evidence review, one captured terminal output appeared to render:

`applicationtables`

inside a pgTAP assertion description.

The actual repository file was inspected directly with PowerShell.

The repository source correctly contains:

`application tables`

No source correction was required.

### Warnings and Notices

Observed nonblocking notices included:

- `supabase/seed.sql` is not present
- Supabase CLI `v2.112.0` was available while `v2.109.1` remained installed
- pgTAP reported that the extension already existed and skipped recreating it
- Docker/Supabase local services had previously been stopped unexpectedly
- Duplicate untracked paths appeared in one terminal report because two
  different `git status` commands were printed consecutively

None of these notices affected the final migration, lint, tests, privilege
catalog, Git implementation boundary, or synchronization.

### Git Result

Implementation commit:

`3021ad3a04fe37e24832d72267c29035250b379b`

Commit message:

`feat(db): lock down application base table access`

Implementation size:

- Migration 37:
  70 lines
- Permanent Test 034:
  237 lines
- Total:
  307 insertions
- Deletions:
  0
- Previously committed files modified:
  0

After push:

- Local HEAD:
  `3021ad3a04fe37e24832d72267c29035250b379b`
- Remote `origin/database-architecture` HEAD:
  `3021ad3a04fe37e24832d72267c29035250b379b`
- Ahead:
  0
- Behind:
  0
- Working tree:
  Clean

### Deployment Boundary

No remote Supabase database operation was performed.

No:

- `supabase db push`
- Remote migration
- Production database operation
- Application deployment

occurred.

### Completion Decision

Slice A.2a — Authentication-Safe Application Base-Table Access Lockdown is
complete.

Migration 37 and Test 034 are now committed and immutable.

The next implementation package requires a new independent architecture review.

The likely next dependency-safe candidate is:

Slice A.2b — Supabase Authentication and Session Foundation

That candidate is not authorized solely by this progress entry.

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

All committed migrations through Migration 37 are complete and immutable.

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


## 9M. Registered-Customer Authentication Application Boundary

AUTH PACKAGE 1 establishes the first application-level authentication
foundation for Registered Customers.

### Implemented application routes

The following routes are implemented:

- `/register`
- `/login`

The implementation uses:

- Next.js Server Actions
- React `useActionState`
- Supabase Auth
- Supabase SSR cookie handling

Expected validation and authentication failures are returned as safe
user-facing form states rather than exposing internal authentication details.

### Supabase SSR application structure

The approved Supabase application-client structure is:

```text
lib/supabase/config.ts
lib/supabase/client.ts
lib/supabase/server.ts
lib/supabase/proxy.ts
proxy.ts
```

Responsibilities:

- `lib/supabase/config.ts`
  validates required public Supabase configuration.
- `lib/supabase/client.ts`
  creates the browser Supabase client.
- `lib/supabase/server.ts`
  creates the cookie-aware server Supabase client.
- `lib/supabase/proxy.ts`
  performs Supabase session-cookie synchronization and refresh support.
- root `proxy.ts`
  is the Next.js Proxy entry point.

Do not recreate the obsolete primitive client:

```text
lib/supabase.ts
```

### Verified Authentication dependency baseline

The approved current Authentication dependency baseline is:

```text
Next.js                 16.2.10
React                   19.2.4
@supabase/ssr           0.12.4
@supabase/supabase-js   2.111.0
```

`@supabase/supabase-js` moved from the earlier `2.110.7` baseline to the exact
compatible `2.111.0` version required by the reviewed
`@supabase/ssr` dependency relationship.

Do not independently upgrade these dependencies as part of unrelated work.

### Registered-Customer signup contract

Registered-Customer email/password signup uses Supabase Auth.

The application submits only the approved identity metadata required by the
existing Migration 36 provisioning contract:

```text
full_name
swiftpress_account_type = customer
```

The signup application must not directly insert into `public.profiles`.

The signup application must not authoritatively assign:

- `role`
- `branch_id`
- `is_active`
- Branch Admin status
- Super Admin status
- staff privileges

Migration 36 and database defaults remain responsible for safe Registered
Customer profile provisioning.

### Registered-Customer email verification

Registered Customers require verified email accounts.

The local Supabase development configuration has email confirmations enabled.

Local verification messages are captured through Supabase Mailpit.

Mailpit is local development infrastructure and must not be treated as
production email delivery.

Hosted Supabase Auth and email-delivery configuration require separate review
before hosted deployment.

### Registered-Customer sign-in contract

Email/password sign-in uses:

```text
supabase.auth.signInWithPassword()
```

Successful authentication establishes the Supabase cookie-backed session.

The current post-login destination is `/`.

This is temporary because Registered-Customer branch selection and the
authenticated customer workflow have not yet been implemented.

Do not invent or prematurely redirect to an unimplemented customer dashboard.

### Session verification and refresh

The Next.js Proxy maintains the Supabase browser/server session boundary.

The current server-side verification foundation uses:

```text
supabase.auth.getClaims()
```

Do not replace this with a server-authorization design that blindly trusts
`getSession()`.

The Proxy currently maintains authentication sessions.

It does not yet provide final role-aware route authorization.

### Database-security interaction

Authentication does not override Migration 37.

The `authenticated` database role remains subject to the application
base-table lockdown.

AUTH PACKAGE 1 does not:

- grant direct application-table access
- enable Row Level Security
- create RLS policies
- weaken Migration 37
- modify Migration 36
- modify permanent database tests
- expose service-role credentials
- directly mutate `public.profiles`
- assign customer branches
- assign staff roles

### Verified Registered-Customer profile result

The completed local signup and verification workflow produced a matching
SwiftPress profile with:

```text
email_confirmed = true
role            = customer
branch_id       = NULL
is_active       = true
```

The submitted customer full name was preserved.

This verifies the application-to-Migration-36 provisioning interaction without
granting profile authority to the frontend.

### Deferred Authentication and authorization work

AUTH PACKAGE 1 intentionally does not complete:

- Forgot Password
- Reset Password
- dedicated verification-completion UX where required
- Google OAuth
- OAuth callback
- sign-out
- role-aware routing
- protected-route enforcement
- Registered-Customer branch selection
- Registered-Customer authenticated workflow
- Row Level Security
- RLS policies
- customer ownership policies
- staff route authorization

Do not treat AUTH PACKAGE 1 completion as completion of the full Authentication
module or authorization layer.

### Verified implementation checkpoint

Implementation commit:

```text
ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4
```

Commit message:

```text
feat(auth): add registered customer email authentication
```

Implementation scope:

```text
12 files changed
616 insertions
26 deletions
```

Post-push implementation synchronization:

```text
Branch: module-auth
Local implementation HEAD:
ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4

Remote origin/module-auth implementation HEAD:
ecb181a11fcb9cab83c04b6e9e37afe5192ca7c4

Ahead/behind:
0 0
```

Verification:

```text
TypeScript: PASS
ESLint: PASS
Production build: PASS

Test 033:
Files=1
Tests=37
PASS

Test 034:
Files=1
Tests=7
PASS

Complete permanent database suite:
Files=34
Tests=1881
PASS
```

No remote Supabase database deployment or hosted Auth deployment was performed.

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
3. Confirm that the current branch matches the branch explicitly approved for the implementation package. Do not assume
    every package belongs on `database-architecture`; functional modules may use their approved module-level branch such as
    `module-auth`.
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