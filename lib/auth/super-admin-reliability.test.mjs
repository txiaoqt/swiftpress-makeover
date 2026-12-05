import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const current = readFileSync(new URL('./super-admin.ts', import.meta.url), 'utf8')
function load(source, { claimsError = null, subject = 'admin', role = 'super_admin', roleError = null } = {}) {
  const exports = {}, calls = []
  const client = { auth: { getClaims: async () => ({ data: { claims: { sub: subject } }, error: claimsError }) },
    rpc: async name => { calls.push(name); return { data: role, error: roleError } } }
  new Function('exports', 'require', ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText)(exports, name => ({
    react: {cache:fn=>fn},
    'next/navigation': { redirect: path => { throw new Error(`redirect:${path}`) } },
    '../supabase/server': { createClient: async () => client },
  })[name])
  return { ...exports, calls, client }
}

test('temporary Super Admin dependency failures remain unavailable and never grant access', async () => {
  for (const claimsError of [{ status: 0 }, { status: 503 }, { name: 'AuthRetryableFetchError' }]) {
    const h = load(current, { claimsError })
    await assert.rejects(h.requireSuperAdmin(), /temporarily unavailable/)
    assert.equal(h.calls.length, 0)
  }
  for (const code of ['57014', 'PGRST003']) {
    await assert.rejects(load(current, { roleError: { code } }).requireSuperAdmin(), /access could not be checked/)
  }
})

test('Super Admin permanent denials and successful request identity remain unchanged', async () => {
  for (const [options, path] of [[{ subject: null }, '/login'], [{ claimsError: { status: 401 } }, '/login'],
    [{ role: 'customer' }, '/auth/error'], [{ role: 'branch_admin' }, '/auth/error'], [{ role: null }, '/auth/error']]) {
    await assert.rejects(load(current, options).requireSuperAdmin(), error => error.message === `redirect:${path}`)
  }
  const h = load(current)
  assert.equal((await h.requireSuperAdmin()).supabase, h.client)
  assert.deepEqual(h.calls, ['current_user_role'])
})
