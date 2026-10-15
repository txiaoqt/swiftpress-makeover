# MR-04 migration release bundles

The ordinary `supabase/migrations` directory intentionally ends before MR-04.
Do not use an unselected `supabase db push` for this release. Select a bundle
with `node scripts/mr04-migration-selector.mjs --preview` first.

The selector reads `supabase_migrations.schema_migrations` through `psql` using
the operator's libpq environment (`PGDATABASE`, and any needed `PGHOST`,
`PGPORT`, `PGUSER`, `PGPASSWORD`, or service configuration). It also requires
`MR04_EXPECTED_DATABASE`, `MR04_EXPECTED_SERVER`, and `MR04_EXPECTED_PORT`.
It rejects any history other than the complete canonical pre-MR-04 history,
that history plus the selected initial migration, or that history plus the
selected initial and shared correction. It then stages a complete Supabase
workdir under the OS temporary directory and prints a redacted dry-run command.
The selector never runs `db push` or writes to a database.

| Target history | Selected package | Initial MR-04 version |
| --- | --- | --- |
| All prior migrations, no MR-04 | `corrected-initial` | `20261011121001` |
| Original `20261011121000` recorded | `historical-upgrade` | `20261011121000` |
| Corrected `20261011121001` recorded | `corrected-initial` | `20261011121001` |

Both packages contain the unchanged enum migration `20261011120000` and the
same forward-only correction `20261011122000`. The historical package keeps
the original `20261011121000` byte-for-byte. The corrected package uses a
distinct `20261011121001` version and contains the four approved fixes.
Neither package includes the other initial version. The correction checks the
recorded lineage and protected function definitions before making changes.
It verifies the corrected state without reapplying it when the initial
migration already supplied the fixes.

The historical upgrade is for databases that already recorded the original
version. It does not replay or rewrite that history. If a database's deployed
functions differ from the reviewed historical definitions, the correction
fails closed and requires a separate review. A database with only the enum
migration, both initial versions, missing prior migrations, or an unexpected
later migration is rejected by the selector.

The printed command is a preview for review, not execution authorization.
The operator must independently verify the staged files, target isolation,
Supabase CLI dry-run output, transaction/history behavior, and approval before
any real push. Do not paste a credential-bearing URL into logs or tickets.
