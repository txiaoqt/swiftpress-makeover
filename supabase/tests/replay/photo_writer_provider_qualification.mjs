/** Genuine disposable-provider prerequisite probe. No writer acceptance, receipt,
 * cleanup claim or application finality is fabricated here. Uses ONLY newly
 * created, unregistered test objects; never deletes an order's uncertain file. */
import assert from 'node:assert/strict'
import fs from 'node:fs'
import path from 'node:path'
import { randomUUID } from 'node:crypto'
import { spawnSync } from 'node:child_process'
import { createClient } from '@supabase/supabase-js'
import { evidence, project, assertOwned, sql, closeSql } from '../../../components/order/unified-order-qa.mjs'

const cloneMode = process.argv[3] === '--isolated-clone'
const resume = process.argv[4] === '--resume-before-auth'
assert.deepEqual(process.argv.slice(2), ['--execute-owned-provider-probe', ...(cloneMode ? ['--isolated-clone'] : []), ...(resume ? ['--resume-before-auth'] : [])])
assertOwned()
const out = path.join(evidence, 'photo-engineering-20261118', cloneMode ? 'provider-clone' : 'provider')
fs.mkdirSync(out, { recursive: true })
assert.equal(fs.existsSync(path.join(out, 'result.json')), resume, 'Preserve existing probe evidence; never replay statefully')
const result = resume ? JSON.parse(fs.readFileSync(path.join(out, 'result.json'))) : { started: new Date().toISOString(), project, run: randomUUID(), scope: 'Actual provider prerequisites only; NOT full writer qualification', checks: [], requests: [] }
if (resume) {
  assert.ok(cloneMode && result.error && result.checks.length === 3 && result.checks.every(x => x.pass) && result.requests.every(x => x.method !== 'DELETE'))
  fs.copyFileSync(path.join(out, 'result.json'), path.join(out, 'auth-setup-failure.json'))
  result.setupHistory = [{ error: result.error, finished: result.finished }]
  delete result.error; delete result.finished
}
const save = () => fs.writeFileSync(path.join(out, 'result.json'), JSON.stringify(result, null, 2))
const check = (name, pass, detail) => { result.checks.push({ name, pass, detail }); save() }
let cfg, query = sql, http = fetch
try {
  if (cloneMode) {
    cfg = JSON.parse(fs.readFileSync(path.join(evidence, 'photo-engineering-20261118', 'clone-private.json')))
    assert.equal(cfg.API_URL, 'http://127.0.0.1:58481'); assert.equal(cfg.clone, 'swiftpress-photo-engineering-20261118')
    const identity = spawnSync('docker', ['inspect', '--format', '{{index .Config.Labels "swiftpress.task"}}', cfg.clone], { encoding: 'utf8', windowsHide: true })
    assert.equal(identity.status, 0); assert.equal(identity.stdout.trim(), 'photo-engineering-20261118')
    query = async input => {
      const r = spawnSync('docker', ['exec', '-i', cfg.clone, 'psql', '-U', 'supabase_admin', '-d', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { input, encoding: 'utf8', windowsHide: true, timeout: 15000 })
      assert.equal(r.status, 0, 'Owned clone query failed'); return r.stdout.trim()
    }
    result.project = cfg.clone
    http = (await import('./photo_writer_qa_environment.mjs')).cloneFetch
  } else {
    const cli = spawnSync(process.execPath, ['node_modules/supabase/dist/supabase.js', 'status', '--workdir', path.join(evidence, 'platform'), '-o', 'json'], { encoding: 'utf8', windowsHide: true })
    assert.equal(cli.status, 0)
    cfg = JSON.parse(cli.stdout); assert.equal(cfg.API_URL, 'http://127.0.0.1:58381')
  }
  const admin = createClient(cfg.API_URL, cfg.SERVICE_ROLE_KEY, { global: { fetch: http }, auth: { persistSession: false, autoRefreshToken: false } })
  const actor = '77b143cc-7f52-4945-b4bb-0fe5b5c42e7c', sid = resume ? result.prefix.split('/')[2] : randomUUID()
  result.prefix = `registered/${actor}/${sid}/1/`
  assert.equal(await query(`SELECT count(*) FROM public.order_submissions WHERE id='${sid}';`), '0')
  const before = await query('SELECT md5(to_jsonb(c)::text) FROM swiftpress_abandoned_drafts.coordinator c WHERE singleton;')
  const request = async (method, route, { body, key = cfg.SERVICE_ROLE_KEY, mime = 'application/json', headers = {} } = {}) => {
    const start = Date.now(), response = await http(cfg.API_URL + '/storage/v1' + route, { method, redirect: 'error', signal: AbortSignal.timeout(10000), headers: { apikey: cfg.ANON_KEY, Authorization: `Bearer ${key}`, 'Content-Type': mime, ...headers }, body })
    const text = await response.text(); let data; try { data = JSON.parse(text) } catch { data = text }
    result.requests.push({ at: new Date().toISOString(), method, route, status: response.status, ms: Date.now() - start })
    save(); return { status: response.status, data }
  }
  const info = async p => request('GET', '/object/info/authenticated/order-files/' + p)
  const upload = (p, bytes, upsert = false, key) => request('POST', '/object/order-files/' + p, { body: bytes, mime: 'image/png', headers: { 'x-upsert': String(upsert) }, key })
  const bytesA = fs.readFileSync(path.join(evidence, 'authenticated-verified', 'synthetic-artwork.png')), bytesB = Buffer.concat([bytesA, Buffer.from('\nprovider-qualification-B')])
  result.provider = await request('GET', '/version')
  const p = resume ? result.checks[0].detail.path : result.prefix + randomUUID()
  if (!resume) assert.equal((await upload(p, bytesA)).status, 200, 'Real provider first upload rejected')
  const a = await info(p); assert.equal(a.status, 200); assert.ok(a.data.id && a.data.version)
  if (resume) assert.equal(a.data.version, result.checks[0].detail.version, 'Interrupted pre-auth probe object changed')
  else {
    check('genuine_upload_and_immutable_catalog_identity', true, { path: p, object: a.data.id, version: a.data.version })
    const replay = await upload(p, bytesB), afterReplay = await info(p)
    check('nonupsert_replay_cannot_overwrite', replay.status >= 400 && afterReplay.data.version === a.data.version, { status: replay.status, version: afterReplay.data.version })
    const anon = await upload(p, bytesB, true, cfg.ANON_KEY), afterAnon = await info(p)
    check('anonymous_cannot_overwrite_attempt', anon.status >= 400 && afterAnon.data.version === a.data.version, { status: anon.status })
  }
  const magic = await admin.auth.admin.generateLink({ type: 'magiclink', email: 'photo-lifecycle-f35c70bf-05a0-4eba-acea-95fb209f0b15@example.invalid' })
  assert.equal(magic.error, null)
  const auth = createClient(cfg.API_URL, cfg.ANON_KEY, { global: { fetch: http }, auth: { persistSession: false, autoRefreshToken: false } })
  const signed = await auth.auth.verifyOtp({ token_hash: magic.data.properties.hashed_token, type: 'magiclink' }); assert.equal(signed.error, null)
  const foreign = await upload(p, bytesB, true, signed.data.session.access_token), afterForeign = await info(p)
  check('authenticated_browser_cannot_overwrite_attempt_namespace', foreign.status >= 400 && afterForeign.data.version === a.data.version, { status: foreign.status })
  const concurrentPath = result.prefix + randomUUID(), concurrent = await Promise.all([upload(concurrentPath, bytesA), upload(concurrentPath, bytesB)])
  check('concurrent_nonupsert_has_one_winner', concurrent.filter(x => x.status === 200).length === 1, { path: concurrentPath, statuses: concurrent.map(x => x.status), identity: (await info(concurrentPath)).data })
  // Service-only overwrite of our unattached fixture models a changed generation.
  assert.equal((await upload(p, bytesB, true)).status, 200)
  const b = await info(p); assert.equal(b.status, 200); assert.notEqual(b.data.version, a.data.version)
  const stale = await request('DELETE', '/object/order-files', { body: JSON.stringify({ prefixes: [{ path: p, versionId: a.data.version }] }) }), remains = await info(p)
  check('stale_version_delete_preserves_new_bytes', remains.status === 200 && remains.data.version === b.data.version, { staleStatus: stale.status, oldVersion: a.data.version, replacementVersion: b.data.version, observedStatus: remains.status, observedVersion: remains.data?.version })
  if (remains.status === 200 && remains.data.version === b.data.version) {
    const exact = await request('DELETE', '/object/order-files', { body: JSON.stringify({ prefixes: [{ path: p, versionId: b.data.version }] }) }), absent = await info(p)
    check('current_exact_version_delete_supported', exact.status === 200 && absent.status >= 400 && absent.data?.code === 'NoSuchKey', { status: exact.status, response: exact.data, subsequentInfo: absent.status, code: absent.data?.code, path: p })
  } else check('current_exact_version_delete_supported', false, { reason: 'Stale deletion already violated exact-version protection; stop destructive probes' })
  assert.equal(await query('SELECT md5(to_jsonb(c)::text) FROM swiftpress_abandoned_drafts.coordinator c WHERE singleton;'), before, 'Provider probe changed coordinator')
  result.qualified = result.checks.every(x => x.pass)
  result.accepted = false
  result.remainingObjects = [p, concurrentPath]
  result.disposition = result.qualified ? 'Provider prerequisite probe passes; full exclusive-writer qualification still required' : 'Provider prerequisite FAILED; cannot accept writer model or activate exact-version cleaner on this provider'
  process.exitCode = result.qualified ? 0 : 2
} catch (error) { result.error = error.message; result.qualified = false; result.accepted = false; process.exitCode = 1 }
finally { result.finished = new Date().toISOString(); save(); closeSql(); console.log({ checks: result.checks.map(x => ({ name: x.name, pass: x.pass })), qualified: result.qualified, disposition: result.disposition, error: result.error }) }
