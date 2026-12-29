import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const failures = {}
new Function('exports', ts.transpileModule(readFileSync(new URL('../backend/rpc-failure.ts', import.meta.url), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText)(failures)

function load({ claimsError = null, subject = 'customer', role = 'customer', roleError = null, recovery = false } = {}) {
  const exports = {}, calls = []
  const client = { auth: { getClaims: async () => ({ data: { claims: { sub: subject } }, error: claimsError }) },
    rpc: async name => { calls.push(name); return { data: role, error: roleError } } }
  new Function('exports', 'require', ts.transpileModule(readFileSync(new URL('./registered-customer.ts', import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText)(exports, name => ({
    '@/web/customer-context.mjs': { cookies: async () => ({ get: () => recovery ? { value: 'recovery' } : undefined }) },
    react: {cache:fn=>fn},
    '@/web/nav': { redirect: path => { throw new Error(`redirect:${path}`) } },
    '../supabase/server': { createClient: async () => client },
    '../backend/rpc-failure': failures,
  })[name])
  return { ...exports, client, calls }
}

test('temporary claims and protected-role failures preserve access gating without falsely ending the session', async () => {
  for (const claimsError of [{ status: 0 }, { status: 503 }, { name: 'AuthRetryableFetchError' }]) {
    const h = load({ claimsError })
    await assert.rejects(h.requireRegisteredCustomer(), /temporarily unavailable/)
    assert.equal(h.calls.length, 0)
  }
  const h = load({ roleError: { code: '57014' } })
  await assert.rejects(h.requireRegisteredCustomer(), /could not be checked/)
})

test('missing identity, rejected credentials, wrong role and recovery marker retain their original redirects', async () => {
  for (const [options, path] of [[{ subject: null }, '/login'], [{ claimsError: { status: 401 } }, '/login'],
    [{ role: 'branch_admin' }, '/auth/error'], [{ role: null }, '/auth/error'], [{ recovery: true }, '/reset-password']]) {
    await assert.rejects(load(options).requireRegisteredCustomer(), error => error.message === `redirect:${path}`)
  }
  const h = load()
  assert.equal((await h.requireRegisteredCustomer()).supabase, h.client)
  assert.deepEqual(h.calls, ['current_user_role'])
})
