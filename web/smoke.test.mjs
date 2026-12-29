import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import { allowsRoute, portals } from './portals.mjs'

const site = 'http://127.0.0.1:4173'
const admin = 'http://127.0.0.1:4175'
const inventory = JSON.parse(fs.readFileSync(new URL('inventory.json', import.meta.url)))

test('all original page paths are available in their portal and isolated from other apps', async () => {
  const pages = new Set()
  for (const { preview, role } of portals) {
    const entry = fs.readFileSync(new URL('dist/' + role + '/index.html', import.meta.url), 'utf8')
    for (const pattern of inventory.pages) {
      const path = pattern.replace(/:\w+/g, '00000000-0000-4000-8000-000000000001')
      const res = await fetch('http://127.0.0.1:' + preview + path, { redirect: 'error' })
      const allowed = allowsRoute(role, pattern)
      assert.equal(res.status, allowed ? 200 : 404, role + ' ' + pattern)
      if (allowed) {
        assert.equal(await res.text(), entry, pattern)
        pages.add(pattern)
      }
    }
  }
  assert.deepEqual([...pages].sort(), inventory.pages)
})

test('private files and unknown or cross-origin action calls are denied', async () => {
  for (const path of ['/.env.local', '/.edge/server.mjs', '/web/edge/server.mjs', '/app/login/actions.ts']) {
    assert.equal((await fetch(site + path)).status, 404)
  }
  const post = (origin, name, target = site) =>
    fetch(target + '/login', {
      method: 'POST',
      headers: { origin, 'x-swiftpress': '1', 'x-action': name },
    })
  assert.equal((await post('https://example.invalid', 'loginAction')).status, 403)
  assert.equal((await post(site, 'unknown')).status, 404)
  assert.equal((await post(site, 'loadNotificationsAction')).status, 404)
  assert.equal((await post(site, 'loginAction')).status, 404)
  assert.equal((await post(site, 'createStaffAction')).status, 404)
  assert.equal((await post(admin, 'createStaffAction', admin)).status, 415)
})

test('anonymous directory requests cannot return customer or staff data', async () => {
  for (const name of ['branches', 'staff']) {
    const res = await fetch(admin + '/api/super-admin/' + name, { redirect: 'manual' })
    assert.equal(res.status, 403)
    assert.match(res.headers.get('cache-control'), /no-store/)
  }
})

test('the worker only reads state cookies for its portal', async () => {
  const cookie = (role) => `swiftpress-${role}-state-swiftpress_password_recovery=active`
  for (const { preview, role } of portals) {
    const send = async (value) => (
      await fetch('http://127.0.0.1:' + preview + '/', {
        method: 'POST',
        headers: {
          origin: 'http://127.0.0.1:' + preview,
          'x-swiftpress': '1',
          'x-session-context': '1',
          cookie: value,
        },
      })
    ).json()
    const others = portals.filter((portal) => portal.role !== role).map((portal) => cookie(portal.role))
    assert.deepEqual(await send(others.join('; ')), { branch: null, recovery: false })
    assert.deepEqual(await send(cookie(role)), { branch: null, recovery: true })
  }
})
