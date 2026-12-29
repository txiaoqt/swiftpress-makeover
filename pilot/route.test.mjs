import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import ts from 'typescript'

// Exercise the actual handler with isolated backend adapters. No live writes.
function setup(environment = 'development') {
  const calls = []
  const source = readFileSync(new URL('../app/api/super-admin/pilot/route.ts', import.meta.url), 'utf8')
  const code = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText
  const mocks = {
    '@/lib/auth/super-admin': { requireSuperAdmin: async () => ({ profileId: 'profile-a' }) },
    '@/lib/public/shop-branding': { getPublicShopBranding: async () => ({ shop_name: 'Test' }) },
    '@/lib/super-admin/branch-management': { getBranchManagement: async () => ({ branches: [] }) },
    '@/lib/notifications/server': { getStaffNotificationRefresh: async () => { throw Error('Unavailable') } },
    '@/app/super-admin/branches/actions': {
      createBranchAction: async (initial, form) => {
        calls.push([initial.status, form.get('name')])
        return { status: 'success', message: 'Fixture' }
      },
    },
  }
  const mod = { exports: {} }
  new Function('module', 'exports', 'require', 'process', code)(
    mod, mod.exports, name => mocks[name] ?? {}, { env: { NODE_ENV: environment } })
  return { ...mod.exports, calls }
}

function request(query, changes = {}) {
  const headers = {
    host: '127.0.0.1:3000', origin: 'http://127.0.0.1:5173', 'sec-fetch-site': 'same-origin',
    'x-swiftpress-pilot': '1', 'x-staff-profile': 'profile-a', 'content-length': '9', ...changes,
  }
  const init = query.startsWith('action=') ? { method: 'POST', body: new URLSearchParams({ name: 'Test' }) } : {}
  return new Request('http://127.0.0.1:3000/api/super-admin/pilot?' + query, { ...init, headers })
}

test('the pilot contract is disabled outside development and requires its local header', async () => {
  const prod = setup('production')
  assert.equal((await prod.GET(request('view=shell'))).status, 404)
  assert.equal((await prod.POST(request('action=create-branch'))).status, 404)
  assert.equal((await setup().GET(request('view=shell', { 'x-swiftpress-pilot': '' }))).status, 404)
  assert.deepEqual(prod.calls, [])
})

test('notification failure cannot prevent an authorized shell from rendering', async () => {
  const { GET } = setup()
  const response = await GET(request('view=shell'))
  assert.equal(response.headers.get('cache-control'), 'private, no-store')
  assert.deepEqual(await response.json(), { profileId: 'profile-a', shopName: 'Test', branches: { branches: [] } })
  await assert.rejects(GET(request('view=notifications')), /Unavailable/)
  assert.equal((await GET(request('view=scope', { 'x-staff-profile': 'profile-b' }))).status, 403)
})

test('reject cross-origin, mismatched, oversized and unknown actions before any write', async () => {
  const { POST, calls } = setup()
  for (const changes of [{ origin: 'https://example.invalid' }, { 'sec-fetch-site': 'cross-site' }, { 'x-staff-profile': 'other' }]) {
    assert.equal((await POST(request('action=create-branch', changes))).status, 403)
  }
  assert.equal((await POST(request('action=create-branch', { 'content-length': '65537' }))).status, 413)
  assert.equal((await POST(request('action=unknown'))).status, 404)
  assert.deepEqual(calls, [])
  const result = await POST(request('action=create-branch'))
  assert.equal((await result.json()).status, 'success')
  assert.deepEqual(calls, [['idle', 'Test']])
})
