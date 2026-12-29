import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { parseEnv } from 'node:util'
import { portals } from './portals.mjs'
import { siteKeys, vercelConfig } from './vercel-config.mjs'

for (const [i, { role, functionName }] of portals.entries()) {
  const env = parseEnv(readFileSync('.env.vercel.' + role + '.local', 'utf8'))
  vercelConfig(env)
  const origin = env[siteKeys[i]]
  const base = env.NEXT_PUBLIC_SUPABASE_URL + '/functions/v1/' + functionName
  const post = (path, extra) => fetch(base + path, {
    method: 'POST', headers: { origin, 'x-swiftpress': '1', ...extra },
    redirect: 'manual', signal: AbortSignal.timeout(30000),
  })
  const context = await post('/', { 'x-session-context': '1' })
  console.log(role, 'session context', context.status)
  assert.equal(context.status, 200)
  assert.deepEqual(await context.json(), { branch: null, recovery: false })
  assert.match(context.headers.get('cache-control'), /no-store/)
  assert.equal((await post('/login', { origin: 'https://untrusted.invalid' })).status, 403)
  assert.equal((await post('/login', { 'x-action': 'unknown' })).status, 404)
  if (role === 'super_admin') {
    for (const name of ['staff', 'branches']) {
      const res = await fetch(base + '/api/super-admin/' + name, { redirect: 'manual' })
      assert.equal(res.status, 403)
    }
  }
  console.log(role, 'hosted worker checks passed')
}
