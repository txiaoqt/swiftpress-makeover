import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { allowsRoute, portals } from './portals.mjs'
import { publicSettings, vercelConfig } from './vercel-config.mjs'

const { pages, api } = JSON.parse(readFileSync(new URL('./inventory.json', import.meta.url)))
const env = {
  NEXT_PUBLIC_SUPABASE_URL: 'https://abcdefghijklmnopqrst.supabase.co',
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_publishable_fixture',
  NEXT_PUBLIC_SITE_URL: 'https://customer.example.invalid',
  NEXT_PUBLIC_STAFF_SITE_URL: 'https://staff.example.invalid',
  NEXT_PUBLIC_ADMIN_SITE_URL: 'https://admin.example.invalid',
  SUPABASE_SERVICE_ROLE_KEY: 'private',
}
for (const { role, functionName } of portals) {
  test(role + ' dispatches only its pages, actions and handlers', () => {
    const { routes } = vercelConfig({ ...env, SWIFTPRESS_PORTAL: role })
    function target(path, method) {
      for (const rule of routes) {
        if (!rule.src || (rule.methods && !rule.methods.includes(method))) continue
        const re = new RegExp(rule.src)
        if (re.test(path)) return path.replace(re, rule.dest)
      }
    }
    const base = env.NEXT_PUBLIC_SUPABASE_URL + '/functions/v1/' + functionName
    for (const pattern of pages) {
      const path = pattern.replace(/:\w+/g, 'abc-123')
      const allowed = allowsRoute(role, pattern)
      for (const method of ['GET', 'HEAD']) {
        assert.equal(target(path, method), allowed ? '/index.html' : undefined, path)
      }
      assert.equal(target(path, 'POST'), allowed ? base + path : undefined, path)
    }
    for (const entry of api) {
      const [method, pattern] = entry.split(' ')
      const path = pattern.replace(/:\w+/g, 'abc-123')
      assert.equal(target(path, method), allowsRoute(role, pattern) ? base + path : undefined, entry)
    }
    for (const path of ['/.env.local', '/.edge/server.mjs', '/api/unknown', '/unknown']) {
      assert.equal(target(path, 'GET'), undefined)
      assert.equal(target(path, 'POST'), undefined)
    }
  })
}

test('invalid environments fail before bundling and secrets stay out of browser settings', () => {
  assert.throws(() => vercelConfig(env))
  assert.throws(() => publicSettings({ ...env, NEXT_PUBLIC_SITE_URL: env.NEXT_PUBLIC_ADMIN_SITE_URL }))
  assert.throws(() => publicSettings({ ...env, NEXT_PUBLIC_SITE_URL: 'http://localhost:5173' }))
  assert.throws(() => publicSettings({ ...env, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: 'sb_secret_example' }))
  assert.equal(Object.hasOwn(publicSettings(env), 'SUPABASE_SERVICE_ROLE_KEY'), false)
})
