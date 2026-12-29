import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'

const require = createRequire(import.meta.url)
const source = readFileSync(new URL('./protected-screen.tsx', import.meta.url), 'utf8')
const { outputText } = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
})

function load(profileId, branchId, denied = false) {
  async function authorize() {
    if (denied) throw new Error('Access denied')
    return { profileId, customerId: profileId, branchId }
  }
  const mocks = {
    '@/lib/auth/registered-customer': { requireRegisteredCustomer: authorize },
    '@/lib/auth/branch-admin': { requireBranchAdmin: authorize },
    '@/lib/auth/super-admin': { requireSuperAdmin: authorize },
    './screen-preview': { ScreenPreview: () => null, ScreenScope: () => null },
  }
  const mod = { exports: {} }
  new Function('module', 'exports', 'require', outputText)(mod, mod.exports, id => mocks[id] ?? require(id))
  return async (role, filters = {}, title = 'Reports') => {
    const result = await mod.exports.ProtectedScreen({ role, filters: Promise.resolve(filters), title })
    return result.props.scope
  }
}

test('cached views require fresh authorization for every role', async () => {
  for (const role of ['customer', 'branch_admin', 'super_admin']) {
    await assert.rejects(load('a', 'north', true)(role), /Access denied/)
  }
})

test('an isolated streaming fallback renders without a browser query provider', () => {
  const preview = readFileSync(new URL('./screen-preview.tsx', import.meta.url), 'utf8')
  const js = ts.transpileModule(preview, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText
  const mod = { exports: {} }
  new Function('module', 'exports', 'require', js)(mod, mod.exports, id =>
    id === './admin-loading' ? { default: () => 'Loading' } : require(id))
  const scope = ['screen', 'branch_admin', 'a', 'north', 'Dashboard', 'filters']
  assert.equal(renderToStaticMarkup(React.createElement(mod.exports.ScreenPreview, { scope })), 'Loading')
})

test('previews are isolated by profile, role, assigned branch, page and filter', async () => {
  const view = load('a', 'north')
  const scope = await view('branch_admin')
  assert.notDeepEqual(scope, await load('b', 'north')('branch_admin'))
  assert.notDeepEqual(scope, await load('a', 'south')('branch_admin'))
  assert.notDeepEqual(await view('customer'), await view('super_admin'))
  assert.notDeepEqual(scope, await view('branch_admin', {}, 'Inventory'))
  const filtered = await view('branch_admin', { period: 'week', q: 'private search' })
  assert.notDeepEqual(scope, filtered)
  assert.deepEqual(filtered, await view('branch_admin', { q: 'private search', period: 'week' }))
  assert.ok(!JSON.stringify(filtered).includes('private search'))
})
