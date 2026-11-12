import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'

const json = path => JSON.parse(readFileSync(path, 'utf8'))
const baseline = json('supabase/drafts/correction02_production_baseline_evidence_REVIEW_ONLY.json')
const normalized = json('supabase/drafts/correction02_hosted_line_endings_evidence_REVIEW_ONLY.json')
const statements = json('supabase/drafts/correction02_hosted_statement_hashes_REVIEW_ONLY.json')
const runner = readFileSync('scripts/diagnose-correction02-qa-source.ps1', 'utf8')
const hash = /^[a-f0-9]{32}$/

test('independent hosted full migration fingerprints retain all canonical identities', () => {
  assert.equal(baseline.history.length, 308)
  assert.equal(normalized.records.length, 308)
  assert.equal(statements.records.length, 284)
  const src = new Map(baseline.history.map(x => [x.version, x]))
  assert.equal(src.size, 308)
  for (const row of normalized.records) {
    const reference = src.get(row.version)
    assert.ok(reference, `missing version ${row.version}`)
    assert.equal(row.name, reference.name)
    assert.equal(row.raw_md5, reference.sql_md5)
    assert.match(row.lf_md5, hash)
  }
})

test('pinned statement-level evidence is complete, ordered, and content-free', () => {
  const src = new Map(normalized.records.map(x => [x.version, x]))
  let count = 0
  for (const row of statements.records) {
    const entry = src.get(row.version)
    assert.ok(entry)
    assert.equal(row.name, entry.name)
    assert.ok(row.version <= '20261201162000')
    assert.ok(Array.isArray(row.sha))
    for (const digest of row.sha) assert.match(digest, hash)
    count += row.sha.length
  }
  assert.equal(count, 7691)
  assert.equal(normalized.records.filter(x => x.version <= '20261201162000'
    && x.raw_md5 !== x.lf_md5).length, 114)
})

test('forensic tool is strictly read-only, source-and-branch scoped and refuses unknown drift', () => {
  assert.match(runner, /swiftpress-three-corrections-qa-20261110/)
  assert.match(runner, /swiftpress_reliability_qa_20261110/)
  assert.match(runner, /refs\/remotes\/origin\/\$branch/)
  assert.match(runner, /QA HEAD does not match local fetched review branch/)
  assert.match(runner, /unnest\(m\.statements\) WITH ORDINALITY/)
  assert.match(runner, /Status=\$status/)
  assert.match(runner, /CRLF_ONLY/)
  assert.match(runner, /SQL_DRIFT/)
  assert.match(runner, /ChangedStatementIndices/)
  assert.match(runner, /Release and existing guarded clone remain HOLD/)
  assert.doesNotMatch(runner, /\b(?:docker\s+(?:rm|run)|git\s+(?:push|reset)|supabase\s+db\s+push)\b/i)
  assert.doesNotMatch(runner, /\b(?:dropdb|createdb|TRUNCATE\s+TABLE)\b/i)
})
