# MR-04 historical compatibility QA contract

Package A is a read-only planning and validation package. Its selector previews a
lineage and its separate QA runner can inspect or dry-run a supplied plan. Neither
component executes SQL or records migration versions. Package B SQL artifacts and
execution approval are absent.

## Immutable provenance

- The original historical migrations `20261011120000`, `20261011121000`, and
  shared correction `20261011122000` retain their original bytes. Their verified
  SHA-256 values are recorded in
  `supabase/mr04-packages/historical-compatibility/manifest.json`.
- PostgreSQL 17.6 generated the approved *historical source-integrity baseline*
  for `public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)`:
  MD5 `c0792624261e1e2c5ca5b4afe99df8eb`. This is not approval of the
  historical RPC as the final secure implementation.
- Proposed QA-only versions `20261011121002` and `20261011122001` have no SQL
  files or approved hashes in Package A. A version number never proves which SQL
  bytes ran. No transformed QA copy may be labelled as the unchanged `121000`.
- The existing `121000:QA_COMPAT_ONLY_20261015` history is diagnostic. It is not
  clean historical provenance or a permitted fresh replay target.

## Selection and authorization

The compatibility lineage identifier is `mr04-historical-compatibility-qa-v1`.
Only a fresh, disposable, independently isolated QA target can be classified
supported by Package A. A recorded historical initial version or a confirmed
rolled-back shared correction is conditional and requires later catalog and
provenance review. Mixed, unknown, duplicate, or diagnostic history fails closed.
Production targets must reject QA compatibility selection. Existing corrected
initial QA results do not authorize production execution.

A future execution approval must bind the exact database, container, network,
server, port, environment class, lineage identifier, starting versions and
catalog fingerprint, PostgreSQL version, artifact paths and SHA-256 values,
ordered sequence, backup and recovery evidence, scope, expiry or single-use
condition, and Technical Lead approval reference. Preflight must read target
identity and history again before any write; changed state invalidates approval.
Package A's runner rejects execution even when such a record is supplied.

## Future execution and evidence requirements

Package B requires separate source review and Technical Lead authorization.
Its future procedure must verify exact original and new artifact hashes,
prerequisites, target isolation, role and function metadata, and the approved
historical RPC definition before mutation. Record the actual file/version pair,
command, exit code, migration history before and after, function hashes, and
security postflight. Record a version only after the SQL and required cleanup
and postflight pass. Never backfill a version to conceal a failed execution.

For a non-disposable target, require a verified backup and restoration plan
before starting. On SQL failure or interruption, stop further migrations,
capture logs, run only the separately reviewed narrow privilege cleanup, and
compare ACLs, membership edges (including grantors and options), migration
history, and affected catalog objects with the captured baseline. Do not retry
until recovery is verified and separately authorized. A failed shared correction
must be proven rolled back; absence of its version row alone is insufficient.

The final security postflight must verify transfer-owner separation, exact
EXECUTE privileges, `SECURITY DEFINER`, fixed `search_path=pg_catalog`, RLS,
the approved MR-03 item-lock helper owner and its restricted EXECUTE, and the
corrected settlement RPC body. Focused authorization, stock/ledger, idempotency,
rollback, and concurrent item-lock tests remain mandatory before acceptance.

No Package A artifact may be used to migrate production, shared QA, or a
retained acceptance database. Package A performs no replay, deployment, or push.
