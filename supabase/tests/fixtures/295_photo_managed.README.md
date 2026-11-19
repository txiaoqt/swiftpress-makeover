# SQL295 fixture modes

An activated exclusive writer forbids the legacy staged-file fixture. Do not
deactivate it or insert managed receipts/Storage catalog rows to run a test.

From the implementation worktree, run:

```powershell
node supabase/tests/fixtures/295_photo_managed.mjs PRIVATE_QA_CONFIG NEW_EVIDENCE_DIRECTORY
```

The private configuration supplies `API_URL`, `ANON_KEY`, `SERVICE_ROLE_KEY`,
`validatorSecret` and `clone`. The runner restricts these to the owned integrated
QA stack (`swiftpress-integrated-photo-20261119`, API loopback 58521, writer and
validator loopback 58524), verifies its ownership label and all three accepted
writer controls, and authenticates the existing synthetic customer through local
Auth. It uses the existing synthetic artwork and distinct replacement PNG under
the ignored acceptance evidence root, plus the established synthetic QA branch
and package pricing. Credentials/tickets are never logged.

The managed branch referenced by SQL295 is `295_photo_managed.sql`. Its 29
assertions retain the removal, failed-operation rollback, costs/snapshots,
ownership, active-file limit, generation, stale registration, authoritative
repricing, idempotency and private-authority guarantees. Actual uploads and
validation happen through the accepted writer/provider/validator, between
explicitly committed synthetic fixture phases. The harness restores service
claims before commit so existing deferred managed-identity guards execute in the
correct context. It does not alter those guards, privileges or activation flags.

The old legacy branch and its 29 assertions remain independently intact. Run the
SQL file normally only against a separately owned, unactivated legacy-mode
checkpoint. On an activated writer the ordinary SQL-only invocation stops with
an actionable message rather than attempting an incompatible legacy upload.

Mode-specific stale semantics differ: legacy admission fences an older path when
a newer one is reserved. Managed admission may reserve distinct pending sequences;
the equivalent managed test uses a genuine pre-removal pending ticket and verifies
PT409 after removal, while a new post-removal ticket is accepted. Both modes retain
exactly one active Photo and never reuse object identities.

External provider operations cannot roll back with PostgreSQL. Synthetic fixture
rows and bytes are intentionally retained for review, including interrupted runs.
The test neither invokes the cleaner nor claims physical deletion. Failure
injection asserts the protected removal's atomic rollback before a successful
removal is committed. Never delete uncertain objects or relabel them as managed.
