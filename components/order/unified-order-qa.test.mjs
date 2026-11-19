import assert from 'node:assert/strict'
import test from 'node:test'
import { verifyMemberships, buildReplayPlan } from './unified-order-qa.mjs'

const attrs = name => ({ name, superuser: false, createdb: false, createrole: false, inherit: false, login: false, replication: false, bypassrls: false })
const before = () => ({ context: { version: 170006, installer: 'postgres', superuser: false, createrole: true, selfGrant: '', bootstrap: 'supabase_admin', bootstrapSuper: true }, roles: [], members: [] })
test('QA replay refuses absent genuine historical evidence before Docker or SQL', () => {
  assert.throws(() => buildReplayPlan('.', null), /genuine external/)
})
test('QA role audit accepts only expected PostgreSQL creator authority', () => {
  const b = before(), role = 'synthetic_qa_owner'
  const a = { ...b, roles: [attrs(role)], members: [{ role, member: 'postgres', grantor: 'supabase_admin', admin: true, inherit: false, set: false }] }
  verifyMemberships({ creates: [{ role }] }, b, a)
  for (const field of ['admin', 'inherit', 'set']) {
    const tampered = structuredClone(a); tampered.members[0][field] = !tampered.members[0][field]
    assert.throws(() => verifyMemberships({ creates: [{ role }] }, b, tampered))
  }
  for (const field of ['superuser', 'createdb', 'createrole', 'inherit', 'login', 'replication', 'bypassrls']) {
    const tampered = structuredClone(a); tampered.roles[0][field] = true
    assert.throws(() => verifyMemberships({ creates: [{ role }] }, b, tampered))
  }
})
test('QA role audit rejects temporary authority left behind and existing-role mutation', () => {
  const b = before(), role = 'synthetic_qa_owner'; b.roles = [attrs(role)]
  verifyMemberships({}, b, structuredClone(b))
  const a = structuredClone(b); a.members.push({ role, member: 'postgres', grantor: 'postgres', admin: false, inherit: false, set: true })
  assert.throws(() => verifyMemberships({}, b, a), /Unexpected role authority/)
  const changed = structuredClone(b); changed.roles[0].bypassrls = true
  assert.throws(() => verifyMemberships({}, b, changed), /Existing role attributes/)
})
