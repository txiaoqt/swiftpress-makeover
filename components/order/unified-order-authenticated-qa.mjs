// Task-owned local Auth/browser QA. Credentials stay in memory, never in evidence.
import assert from 'node:assert/strict'
import { randomBytes, randomUUID, createHash } from 'node:crypto'
import { spawn, spawnSync } from 'node:child_process'
import { mkdirSync, readFileSync, writeFileSync, openSync, closeSync } from 'node:fs'
import { resolve } from 'node:path'
import { createClient } from '@supabase/supabase-js'
import { createServerClient } from '@supabase/ssr'
import { connect } from 'node:net'
import { deflateSync } from 'node:zlib'
import { root, evidence, project, assertOwned, sql, closeSql, docker, applicationSourceFingerprint } from './unified-order-qa.mjs'

const origin = 'http://127.0.0.1:4173'
const q = v => "'" + v.replaceAll("'", "''") + "'"
const artworkProbe = process.argv.includes('--artwork-probe')
const output = resolve(evidence, artworkProbe ? 'authenticated-artwork-probe' : 'authenticated-verified')
mkdirSync(output, { recursive: true })
writeFileSync(resolve(output, 'invalid-unified.exe'), 'Synthetic invalid file; never executable.')
function pdf(pages) {
  const objects = ['<< /Type /Catalog /Pages 2 0 R >>', `<< /Type /Pages /Count ${pages} /Kids [${Array.from({ length: pages }, (_, i) => `${4 + i * 2} 0 R`).join(' ')}] >>`, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>']
  for (let i = 0; i < pages; i++) {
    const stream = `BT /F1 14 Tf 40 720 Td (Synthetic SwiftPress QA page ${i + 1}) Tj ET`
    objects.push(`<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents ${5 + i * 2} 0 R >>`, `<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`)
  }
  let s = '%PDF-1.4\n', offsets = [0]
  objects.forEach((body, i) => { offsets.push(Buffer.byteLength(s)); s += `${i + 1} 0 obj\n${body}\nendobj\n` })
  const start = Buffer.byteLength(s)
  return s + `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n` + offsets.slice(1).map(n => String(n).padStart(10, '0') + ' 00000 n \n').join('') + `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${start}\n%%EOF\n`
}
writeFileSync(resolve(output, 'synthetic-document.pdf'), pdf(3))
writeFileSync(resolve(output, 'synthetic-book.pdf'), pdf(225))
function png() {
  const crc = b => { let c = 0xffffffff; for (const v of b) { c ^= v; for (let i = 0; i < 8; i++) c = (c >>> 1) ^ ((c & 1) ? 0xedb88320 : 0) } return (c ^ 0xffffffff) >>> 0 }
  const chunk = (name, data) => { const type = Buffer.from(name), length = Buffer.alloc(4), check = Buffer.alloc(4); length.writeUInt32BE(data.length); check.writeUInt32BE(crc(Buffer.concat([type, data]))); return Buffer.concat([length, type, data, check]) }
  const width = 1200, height = 1800, header = Buffer.alloc(13), rows = Buffer.alloc((width * 3 + 1) * height, 255)
  header.writeUInt32BE(width); header.writeUInt32BE(height, 4); header[8] = 8; header[9] = 2
  for (let y = 0; y < height; y++) { const offset = y * (width * 3 + 1); rows[offset] = 0; if (y < 120) for (let x = 0; x < width; x++) { rows[offset + 1 + x * 3] = 20; rows[offset + 2 + x * 3] = 90; rows[offset + 3 + x * 3] = 120 } }
  return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]), chunk('IHDR', header), chunk('IDAT', deflateSync(rows)), chunk('IEND', Buffer.alloc(0))])
}
writeFileSync(resolve(output, 'synthetic-artwork.png'), png())
const results = { environment: project, origin, syntheticIdentities: true, fabricatedAnalysisOrPayment: false, journeys: [], checks: [] }
function save() { writeFileSync(resolve(output, 'results.json'), JSON.stringify(results, null, 2)) }
function record(name, passed, detail) { results.checks.push({ name, passed, detail }); save() }
function expect(result, name) { assert.ok(!result.error, name + ': ' + (result.error?.message ?? '')); return result.data }
const authOptions = { auth: { persistSession: false, autoRefreshToken: false } }
let app, browser, socket, log, validatorStarted = false, analyzerStarted = false
const validatorName = project + '-validator'
const analyzerName = project + '-analyzer'
try {
  assertOwned()
  const status = spawnSync(process.execPath, ['node_modules/supabase/dist/supabase.js', 'status', '--workdir', resolve(evidence, 'platform'), '-o', 'json'], { cwd: root, encoding: 'utf8', windowsHide: true, env: { ...process.env, DO_NOT_TRACK: '1', SUPABASE_TELEMETRY_DISABLED: 'true' } })
  assert.equal(status.status, 0, 'Task CLI status must succeed')
  const config = JSON.parse(status.stdout)
  assert.equal(config.API_URL, 'http://127.0.0.1:58381')
  const admin = createClient(config.API_URL, config.SERVICE_ROLE_KEY, authOptions)
  const replay = JSON.parse(await sql("SELECT jsonb_build_object('migrations',(SELECT count(*) FROM supabase_migrations.schema_migrations),'profiles',(SELECT count(*) FROM public.profiles));"))
  assert.equal(replay.migrations, 309)
  assert.equal(await sql("SELECT count(*) FROM public.profiles WHERE full_name NOT LIKE 'Synthetic QA %';"), '0', 'Refuse unrelated identities in the task-owned fixture stack')
  const generation = randomUUID()
  async function identity(label, appMetadata = {}) {
    const password = randomBytes(24).toString('base64url') + 'Aa9!'
    const email = `unified-${label}-${randomUUID()}@example.invalid`
    const user = expect(await admin.auth.admin.createUser({ email, password, email_confirm: true, app_metadata: appMetadata, user_metadata: { full_name: 'Synthetic QA ' + label } }), 'create synthetic identity').user
    const client = createClient(config.API_URL, config.ANON_KEY, authOptions)
    const session = expect(await client.auth.signInWithPassword({ email, password }), 'actual password sign-in').session
    return { id: user.id, email, password, client, session }
  }
  const superAdmin = await identity('super')
  const staff = await identity('staff', { swiftpress_staff_invitation_generation: generation })
  // Controlled fixture roles only; no claim of testing an email-invitation delivery.
  await sql(`UPDATE public.profiles SET is_active=false WHERE role='super_admin' AND full_name LIKE 'Synthetic QA %'; INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(${q(superAdmin.id)},'Synthetic QA super','super_admin',true) ON CONFLICT(id) DO UPDATE SET role='super_admin',is_active=true;`)
  const branch = expect(await superAdmin.client.rpc('create_branch_with_invited_admin', { p_branch_name: 'Unified isolated QA ' + generation.slice(0, 8), p_branch_address: 'Synthetic local QA only', p_branch_admin_profile_id: staff.id, p_branch_admin_full_name: 'Synthetic QA staff', p_invitation_generation: generation }), 'protected branch fixture')
  const claims = JSON.parse(Buffer.from(staff.session.access_token.split('.')[1], 'base64url'))
  for (const event of ['accepted', 'setup', 'signout']) expect(await admin.rpc('swiftpress_record_staff_onboarding', { p_profile_id: staff.id, p_branch_id: branch, p_generation: generation, p_session_id: claims.session_id, p_event: event }), 'fixture onboarding ' + event)
  await staff.client.auth.signOut()
  staff.session = expect(await staff.client.auth.signInWithPassword({ email: staff.email, password: staff.password }), 'staff second password sign-in').session
  const nextClaims = JSON.parse(Buffer.from(staff.session.access_token.split('.')[1], 'base64url'))
  expect(await admin.rpc('swiftpress_record_staff_onboarding', { p_profile_id: staff.id, p_branch_id: branch, p_generation: generation, p_session_id: nextClaims.session_id, p_event: 'login' }), 'protected branch activation')
  await sql(`UPDATE public.branches SET operating_hours=(SELECT jsonb_object_agg(day::text,'{"open":"00:00","close":"24:00"}'::jsonb) FROM generate_series(1,7)day) WHERE id=${q(branch)};`)
  record('Actual Auth password sessions and protected role/branch reads', expect(await staff.client.rpc('current_user_role'), 'staff role') === 'branch_admin' && expect(await staff.client.rpc('current_branch_id'), 'staff branch') === branch, 'Onboarding attestation is explicit synthetic fixture setup; email invitation delivery is untested.')
  const validatorSecret = randomBytes(32).toString('hex')
  assert.equal(docker(['ps', '-a', '--filter', `name=^/${validatorName}$`, '--format', '{{.Names}}']), '')
  docker(['run', '-d', '--name', validatorName, '--label', `swiftpress.task=${project}`, '--network', project + '-loopback', '--publish', '127.0.0.1:58391:8000', '--mount', `type=bind,source=${resolve(root, 'services/file-validator/app')},target=/service/app,readonly`, '--env', `SUPABASE_URL=http://supabase_kong_${project}:8000`, '--env', `SUPABASE_SERVICE_ROLE_KEY=${config.SERVICE_ROLE_KEY}`, '--env', `SWIFTPRESS_VALIDATOR_SHARED_SECRET=${validatorSecret}`, '--env', 'LIBREOFFICE_BINARY=libreoffice', 'swiftpress-services-file-validator:latest'])
  validatorStarted = true
  for (let i = 0; i < 60; i++) { try { if ((await fetch('http://127.0.0.1:58391/healthz')).ok) break } catch {} await new Promise(r => setTimeout(r, 500)) }
  record('Current-source local validator health', (await fetch('http://127.0.0.1:58391/healthz')).ok, 'Current validator app mounted read-only; cached dependencies match requirements; no hosted credential or network target.')
  const analyzerSecret = randomBytes(32).toString('hex')
  if (docker(['image', 'ls', '-q', project + '-analyzer'])) {
    assert.equal(docker(['ps', '-a', '--filter', `name=^/${analyzerName}$`, '--format', '{{.Names}}']), '')
    docker(['run', '-d', '--name', analyzerName, '--label', `swiftpress.task=${project}`, '--network', project + '-loopback', '--publish', '127.0.0.1:58392:8000', '--env', `SUPABASE_URL=http://supabase_kong_${project}:8000`, '--env', `SUPABASE_SERVICE_ROLE_KEY=${config.SERVICE_ROLE_KEY}`, '--env', `SWIFTPRESS_AFA_SHARED_SECRET=${analyzerSecret}`, '--env', 'SWIFTPRESS_AFA_ENGINE_VERSION=unified-local-qa-20261115', project + '-analyzer'])
    analyzerStarted = true
    record('Local analyzer transport limitation', false, 'Current pinned source image; no Azure Service Bus credential. Direct invocation of existing claim/processor operations is separately labelled; never a broker-delivery pass.')
  }
  const services = ['bw_print', 'colored_print', 'book_binding', 'photo_print']
  const fixtures = []
  for (const role of artworkProbe ? ['registered'] : ['registered', 'guest', 'manual']) for (const service of artworkProbe ? ['photo_print', 'tarpaulin_printing'] : [...services, ...(role === 'registered' ? ['tarpaulin_printing'] : [])]) {
    let id, user, guest
    if (role === 'registered') {
      user = await identity(service)
      await sql(`INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(${q(user.id)},'Synthetic QA customer','customer',true) ON CONFLICT(id) DO UPDATE SET role='customer',is_active=true;`)
      id = expect(await user.client.rpc('create_registered_customer_submission', { p_branch_id: branch, p_service_code: service }), role + ' ' + service)
    } else if (role === 'guest') {
      guest = expect(await admin.rpc('create_guest_session', { p_branch_id: branch }), 'Guest session')
      if (Array.isArray(guest)) guest = guest[0]
      id = expect(await admin.rpc('create_guest_submission', { p_session_id: guest.session_id, p_access_token: guest.access_token, p_service_code: service }), role + ' ' + service)
    } else id = expect(await staff.client.rpc('create_manual_order_submission', { p_service_code: service, p_creation_request_id: randomUUID() }), role + ' ' + service)
    const entry = { role, service, submissionId: id, authentication: 'PASS', protectedDraftCreation: 'PASS', lifecycle: 'NOT YET TESTED' }
    if (role === 'registered') {
      const read = await user.client.rpc('get_registered_customer_upload_context', { p_submission_id: id })
      entry.protectedHttpRead = read.error ? { code: read.error.code, message: read.error.message } : { passed: read.data?.submission_id === id, fileCount: read.data?.file_count }
    } else if (guest) {
      const args = { p_session_id: guest.session_id, p_access_token: guest.access_token, p_submission_id: id }
      const read = await admin.rpc('get_guest_upload_context', args)
      entry.protectedHttpRead = read.error ? { code: read.error.code, message: read.error.message } : { passed: read.data?.submission_id === id }
      if (service === 'photo_print') {
        const photo = await admin.rpc('get_guest_photo_print_configuration', args)
        entry.protectedPhotoConfiguration = photo.error ? { code: photo.error.code, message: photo.error.message } : { passed: photo.data?.submission_id === id }
      }
    }
    results.journeys.push(entry); fixtures.push({ entry, user: user ?? (role === 'manual' ? staff : null), guest }); save()
  }
  // Run the real app with process-local local-stack credentials. No env file is written.
  log = openSync(resolve(output, 'app.log'), 'w')
  const appEnvironment = { ...process.env, NEXT_PUBLIC_SUPABASE_URL: config.API_URL, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: config.ANON_KEY, SUPABASE_SERVICE_ROLE_KEY: config.SERVICE_ROLE_KEY, NEXT_PUBLIC_SITE_URL: origin, SWIFTPRESS_MANUAL_LINK_KEY: randomBytes(32).toString('hex'), SWIFTPRESS_FILE_VALIDATOR_URL: 'http://127.0.0.1:58391', SWIFTPRESS_VALIDATOR_SHARED_SECRET: validatorSecret, SWIFTPRESS_FILE_ANALYZER_URL: analyzerStarted ? 'http://127.0.0.1:58392' : '', SWIFTPRESS_AFA_SHARED_SECRET: analyzerSecret }
  if (process.argv.includes('--reuse-build')) {
    const proof = JSON.parse(readFileSync(resolve(evidence, 'production-build-proof.json')))
    assert.equal(proof.application, applicationSourceFingerprint(), 'Never reuse a build after application source changes')
    assert.equal(proof.publicConfig, createHash('sha256').update(JSON.stringify([config.API_URL, config.ANON_KEY, origin])).digest('hex'))
    assert.equal(proof.buildId, readFileSync(resolve(root, '.edge/preview-id'), 'utf8').trim())
    assert.equal(proof.exitCode, 0)
    record('Reuse verified unchanged actual-QA production build', true, proof)
  } else {
    const application = applicationSourceFingerprint()
    const build = spawnSync(process.execPath, ['web/build.mjs'], { cwd: root, windowsHide: true, encoding: 'utf8', timeout: 900000, maxBuffer: 16 * 1024 * 1024, env: appEnvironment })
    writeFileSync(resolve(output, 'production-build.log'), (build.stdout ?? '') + (build.stderr ?? ''))
    record('Production build with actual local QA public configuration', build.status === 0, { exitCode: build.status, error: build.error?.message })
    assert.equal(build.status, 0, 'Authenticated QA production build must succeed')
    assert.equal(applicationSourceFingerprint(), application, 'Application changed during production build')
    writeFileSync(resolve(evidence, 'production-build-proof.json'), JSON.stringify({ application, publicConfig: createHash('sha256').update(JSON.stringify([config.API_URL, config.ANON_KEY, origin])).digest('hex'), buildId: readFileSync(resolve(root, '.edge/preview-id'), 'utf8').trim(), exitCode: 0 }, null, 2))
  }
  app = spawn(process.execPath, ['node_modules/deno/bin.cjs', 'run', '--no-config', '--no-lock', '--allow-net', '--allow-read=web/dist,.edge', '--allow-env', 'web/start.mjs'], { cwd: root, windowsHide: true, stdio: ['ignore', log, log], env: appEnvironment })
  for (let i = 0; i < 120; i++) { try { await new Promise((res, rej) => { const s = connect(4173, '127.0.0.1'); s.once('connect', () => { s.end(); res() }); s.once('error', rej) }); break } catch { await new Promise(r => setTimeout(r, 500)) } }
  browser = spawn('C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe', ['--headless', '--disable-gpu', '--no-sandbox', '--no-first-run', '--disable-background-networking', '--disable-extensions', '--hide-scrollbars', '--remote-debugging-port=19474', '--remote-debugging-address=127.0.0.1', `--user-data-dir=${resolve(output, 'chrome-profile')}`, 'about:blank'], { windowsHide: true, stdio: 'ignore' })
  let targets
  for (let i = 0; i < 60; i++) { try { targets = await (await fetch('http://127.0.0.1:19474/json/list')).json(); if (targets.some(t => t.type === 'page')) break } catch {} await new Promise(r => setTimeout(r, 250)) }
  socket = new WebSocket(targets.find(t => t.type === 'page').webSocketDebuggerUrl)
  await new Promise((res, rej) => { socket.addEventListener('open', res, { once: true }); socket.addEventListener('error', rej, { once: true }) })
  let sequence = 0
  let activeEntry
  const pending = new Map()
  socket.addEventListener('message', ev => {
    const m = JSON.parse(String(ev.data)), p = pending.get(m.id)
    if (p) { pending.delete(m.id); clearTimeout(p.timer); if (m.error) p.reject(new Error(JSON.stringify(m.error))); else p.resolve(m.result) }
    if (activeEntry && m.method === 'Network.responseReceived' && m.params.response.status >= 400) { const url = new URL(m.params.response.url); (activeEntry.httpErrors ??= []).push({ origin: url.origin, path: url.pathname, status: m.params.response.status }) }
    if (activeEntry && m.method === 'Network.responseReceived' && m.params.response.url.startsWith(origin + '/order/draft/')) {
      (activeEntry.draftResponses ??= []).push({ status: m.params.response.status, contentType: m.params.response.mimeType })
    }
  })
  const command = (method, params = {}) => new Promise((res, rej) => { const id = ++sequence; pending.set(id, { resolve: res, reject: rej, timer: setTimeout(() => { pending.delete(id); rej(new Error('CDP timeout: ' + method)) }, method === 'Page.navigate' ? 180000 : 90000) }); socket.send(JSON.stringify({ id, method, params })) })
  const evaluate = async expression => { const r = await command('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error('Browser evaluation failed: ' + (r.exceptionDetails.exception?.description ?? r.exceptionDetails.text)); return r.result.value }
  async function waitForPage(path, previousTimeOrigin = null) {
    for (let i = 0; i < 180; i++) {
      try {
        const state = await evaluate('({path:location.pathname,ready:document.readyState,time:performance.timeOrigin,text:document.body?.innerText??""})')
        if (state.path === path && state.ready === 'complete' && state.time !== previousTimeOrigin && /Itemized Cost|Cost Summary/.test(state.text) && /Print Preferences|Photo Print Options|Configuration|Tarpaulin Details/i.test(state.text)) return state.text
        if (state.path === path && state.ready === 'complete' && /Page not found|Application error|Something went wrong|This Guest request could not be completed/.test(state.text)) throw new Error(state.text.slice(0, 1200))
      } catch (error) { if (!/context|innerText|destroyed/i.test(error.message)) throw error }
      await new Promise(r => setTimeout(r, 500))
    }
    throw new Error('Exact target document did not finish rendering; no interaction with stale page permitted')
  }
  async function waitForControl(selector, optional = false) {
    let state
    for (let i = 0; i < 80; i++) {
      state = await evaluate(`(()=>{const e=document.querySelector(${JSON.stringify(selector)});return {exists:!!e,disabled:e?.matches(':disabled'),hydrated:e?Object.keys(e).some(k=>k.startsWith('__reactProps')):false}})()`)
      if ((!state.exists && optional) || (state.exists && !state.disabled && state.hydrated)) return state
      await new Promise(r => setTimeout(r, 250))
    }
    return state
  }
  async function typeValue(selector, value) {
    const state = await waitForControl(selector)
    if (!state.exists || state.disabled || !state.hydrated) return { ...state, typed: false }
    await evaluate(`document.querySelector(${JSON.stringify(selector)}).focus()`)
    await command('Input.dispatchKeyEvent', { type: 'keyDown', key: 'a', code: 'KeyA', windowsVirtualKeyCode: 65, modifiers: 2 })
    await command('Input.dispatchKeyEvent', { type: 'keyUp', key: 'a', code: 'KeyA', windowsVirtualKeyCode: 65, modifiers: 2 })
    await command('Input.insertText', { text: value })
    return { ...state, typed: true, value }
  }
  await command('Page.enable'); await command('Network.enable')
  for (const fixture of fixtures) {
    const { entry, user, guest } = fixture
    activeEntry = entry
    try {
      await command('Network.clearBrowserCookies')
      const role = entry.role === 'manual' ? 'branch_admin' : 'customer'
      const portalOrigin = role === 'branch_admin' ? 'http://127.0.0.1:4174' : origin
      const cookies = [{ name: 'swiftpress-customer-state-swiftpress_selected_branch', value: branch, url: origin, path: '/', httpOnly: true }]
      if (guest) cookies.push({ name: 'swiftpress-customer-state-swiftpress_guest_session', value: guest.session_id, url: origin, path: '/guest', httpOnly: true }, { name: 'swiftpress-customer-state-swiftpress_guest_token', value: guest.access_token, url: origin, path: '/guest', httpOnly: true })
      else {
        const ssr = createServerClient(config.API_URL, config.ANON_KEY, { cookieOptions: { name: 'swiftpress-' + role + '-auth' }, cookies: { getAll: () => [], setAll: values => { for (const c of values) cookies.push({ name: c.name, value: c.value, url: origin, path: c.options.path ?? '/', httpOnly: false }) } }, auth: { autoRefreshToken: false } })
        expect(await ssr.auth.setSession(user.session), 'SSR auth cookies')
      }
      await command('Network.setCookies', { cookies })
      const path = entry.role === 'manual' ? '/staff/orders/create-manual/' : entry.role === 'guest' ? '/guest/order/draft/' : '/order/draft/'
      await command('Emulation.setDeviceMetricsOverride', { width: 1440, height: 1100, deviceScaleFactor: 1, mobile: false })
      const exactPath = path + entry.submissionId
      await command('Page.navigate', { url: portalOrigin + exactPath })
      const body = await waitForPage(exactPath)
      for (let i = 0; i < 60; i++) {
        if (await evaluate('(()=>{const e=document.querySelector("input[type=file]");return !!e&&Object.keys(e).some(k=>k.startsWith("__reactProps"))})()')) break
        await new Promise(r => setTimeout(r, 100))
      }
      entry.url = await evaluate('location.pathname')
      entry.numberedSections = await evaluate('[...document.querySelectorAll("h2,h3")].map(e=>e.textContent)')
      entry.body = body.slice(0, 12000)
      entry.render = entry.url.includes(entry.submissionId) && /Itemized Cost|Cost Summary/.test(body) && /Print Preferences|Photo Print Options|Configuration|Tarpaulin Details/i.test(body) ? 'PASS' : 'FAIL'
      entry.viewports = []
      for (const width of [1440, 390]) {
        await command('Emulation.setDeviceMetricsOverride', { width, height: 1100, deviceScaleFactor: 1, mobile: false })
        await new Promise(r => setTimeout(r, 200))
        const measurements = await evaluate('({viewport:innerWidth,scrollWidth:document.documentElement.scrollWidth,height:document.documentElement.scrollHeight,duplicateIds:[...document.querySelectorAll("[id]")].map(e=>e.id).filter((id,i,a)=>a.indexOf(id)!==i),buttons:[...document.querySelectorAll("button")].map(e=>({text:e.textContent,disabled:e.disabled}))})')
        const file = `${entry.role}-${entry.service}-${width}.png`
        const shot = await command('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x: 0, y: 0, width, height: Math.max(1100, measurements.height), scale: 1 } })
        writeFileSync(resolve(output, file), Buffer.from(shot.data, 'base64'))
        entry.viewports.push({ width, file, ...measurements, horizontalOverflow: measurements.scrollWidth > width })
      }
      entry.keyboardFocus = []
      for (let i = 0; i < 4; i++) {
        await command('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Tab', code: 'Tab', windowsVirtualKeyCode: 9 })
        await command('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Tab', code: 'Tab', windowsVirtualKeyCode: 9 })
        entry.keyboardFocus.push(await evaluate('({tag:document.activeElement.tagName,label:document.activeElement.getAttribute("aria-label")||document.activeElement.textContent?.trim().slice(0,100)})'))
      }
      // Invoke React's actual copy handler; native disclosure toggling alone does not prove hydration.
      entry.stagedCopyGate = await waitForControl('button[aria-label="Increase copies"]', ['photo_print', 'tarpaulin_printing'].includes(entry.service))
      const oldCopies = await evaluate('document.querySelector("#unified-staged-copies")?.value ?? null')
      await evaluate(`document.querySelector('button[aria-label="Increase copies"]')?.click()`)
      for (let i = 0; i < 30; i++) { if (await evaluate('document.querySelector("#unified-staged-copies")?.value ?? null') !== oldCopies) break; await new Promise(r => setTimeout(r, 100)) }
      const newCopies = await evaluate('document.querySelector("#unified-staged-copies")?.value ?? null')
      entry.hydratedReactCopies = { before: oldCopies, after: newCopies, passed: newCopies !== null && newCopies !== oldCopies }
      const doc = await command('DOM.getDocument'), input = await command('DOM.querySelector', { nodeId: doc.root.nodeId, selector: 'input[type=file]' })
      if (input.nodeId) {
        if (entry.role === 'manual') {
          const probe = await staff.client.rpc('issue_manual_draft_upload', { p_submission_id: entry.submissionId, p_original_file_name: entry.service === 'photo_print' ? 'synthetic-artwork.png' : 'synthetic-document.pdf', p_mime_type: entry.service === 'photo_print' ? 'image/png' : 'application/pdf', p_size_bytes: 2048 })
          entry.managedWriterAdmission = probe.error ? { code: probe.error.code, message: probe.error.message } : { admitted: true }
        }
        await command('DOM.setFileInputFiles', { nodeId: input.nodeId, files: [resolve(output, 'invalid-unified.exe')] })
        await new Promise(r => setTimeout(r, 700))
        entry.invalidFileResponse = await evaluate('[...document.querySelectorAll("[role=alert],[role=status]")].map(e=>e.textContent)')
        {
          const file = resolve(output, ['photo_print', 'tarpaulin_printing'].includes(entry.service) ? 'synthetic-artwork.png' : entry.service === 'book_binding' ? 'synthetic-book.pdf' : 'synthetic-document.pdf')
          await command('DOM.setFileInputFiles', { nodeId: input.nodeId, files: [file] })
          await new Promise(r => setTimeout(r, 9000))
          entry.afterValidPdfUpload = await evaluate('document.body.innerText')
          entry.persistedFiles = JSON.parse(await sql(`SELECT coalesce(jsonb_agg(jsonb_build_object('id',f.id,'validation',f.validation_status,'message',f.validation_message,'pages',f.page_count,'analysis_status',a.status)),'[]'::jsonb) FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id WHERE f.submission_id=${q(entry.submissionId)};`))
          if (analyzerStarted && !['photo_print', 'tarpaulin_printing'].includes(entry.service)) for (const f of entry.persistedFiles.filter(f => f.validation === 'valid')) {
            const driver = `import json\nfrom uuid import UUID\nfrom app.settings import Settings\nfrom app.supabase_gateway import SupabaseGateway\nfrom app.dispatch import DispatchEvent\nfrom app.orchestrator import AnalysisOrchestrator\ns=Settings()\ng=SupabaseGateway(s)\nd=g.prepare_dispatch(UUID(${JSON.stringify(f.id)}),s)\nprint('QA_DISPATCH',d.model_dump_json())\nif d.state=='queued' and d.event_id:\n event=DispatchEvent(analysis_id=d.analysis_id,event_id=d.event_id,lane='general')\n state,c=g.claim_event(event,'unified-local-qa-direct-driver',s)\n print('QA_CLAIM',state)\n if c is not None: print('QA_ACTUAL_PROCESSOR',AnalysisOrchestrator(g,s).execute_claimed(c).model_dump_json())\n`
            const processResult = spawnSync('docker', ['exec', '-i', analyzerName, 'python', '-'], { input: driver, encoding: 'utf8', windowsHide: true, timeout: 90000, maxBuffer: 1024 * 1024 })
            ;(entry.localCpuProcessing ??= []).push({ fileId: f.id, exitCode: processResult.status, output: (processResult.stdout ?? '') + (processResult.stderr ?? ''), transport: 'Existing protected claim and actual processors invoked directly; Azure delivery unverified' })
          }
          if (entry.persistedFiles.length) {
            const previousTimeOrigin = await evaluate('performance.timeOrigin')
            await command('Page.reload', { ignoreCache: true })
            entry.afterRefresh = await waitForPage(exactPath, previousTimeOrigin)
            entry.configurationControls = await evaluate('[...document.querySelectorAll("input:not([type=hidden]):not([type=file]),select")].map(e=>({tag:e.tagName,name:e.name,id:e.id,type:e.type,value:e.value,disabled:e.disabled,options:e.options?[...e.options].map(o=>({value:o.value,text:o.textContent})):undefined}))')
            entry.persistedAfterProcessing = JSON.parse(await sql(`SELECT coalesce(jsonb_agg(jsonb_build_object('id',f.id,'validation',f.validation_status,'pages',f.page_count,'analysis_status',a.status)),'[]'::jsonb) FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id WHERE f.submission_id=${q(entry.submissionId)};`))
            const ready = entry.persistedAfterProcessing.every(f => f.validation === 'valid' && (['photo_print', 'tarpaulin_printing'].includes(entry.service) || f.analysis_status === 'completed'))
            if (ready) {
              await command('Page.bringToFront')
              entry.configurationGate = await waitForControl(entry.service === 'photo_print' ? 'input[name=photo_option]' : entry.service === 'tarpaulin_printing' ? 'input[name=quantity]' : 'input[name=paper_size],#bw-copies')
              entry.configurationEdits = await evaluate(`(()=>{
                const changed=[];
                const paper=[...document.querySelectorAll('input[name=paper_size]')].find(e=>e.closest('label')?.textContent.trim()==='A4'||e.value==='a4');if(paper&&!paper.matches(':disabled')){paper.click();changed.push({paper:'a4'})}
                return changed;
              })()`)
              if (entry.service === 'photo_print') {
                const bounds = await evaluate(`(()=>{const e=document.querySelector('input[name="photo_option"][value="package_2x2"]')?.closest('label');if(!e)return null;e.scrollIntoView({block:'center'});const r=e.getBoundingClientRect();return {x:r.x+r.width/2,y:r.y+r.height/2}})()`)
                if (bounds) {
                  await command('Input.dispatchMouseEvent', { type: 'mousePressed', ...bounds, button: 'left', clickCount: 1 })
                  await command('Input.dispatchMouseEvent', { type: 'mouseReleased', ...bounds, button: 'left', clickCount: 1 })
                }
                entry.photoSelectionAfterClick = await evaluate('[...document.querySelectorAll("input[name=photo_option]")].map(e=>({value:e.value,checked:e.checked,disabled:e.matches(":disabled")}))')
                if (!entry.photoSelectionAfterClick.some(e => e.checked)) {
                  // Record the failed pointer attempt separately; activate the actual
                  // hydrated DOM control, without setting React state or backend data.
                  entry.photoDomActivation = await evaluate(`(()=>{const e=document.querySelector('input[name="photo_option"][value="package_2x2"]');e?.click();return {checked:e?.checked}})()`)
                }
              }
              entry.quantityTyping = await typeValue('form input[name=quantity],#bw-copies,#guest-bw-copies,#guest-colored-copies,form input[inputmode=numeric]', '2')
              if (entry.service === 'book_binding') {
                await typeValue('input[name=book_title_line_count]', '1')
                await typeValue('input[name=book_name_count]', '1')
              }
              entry.immediateAfterEdit = await evaluate(`({text:document.body?.innerText??'',proceed:[...document.querySelectorAll('button')].filter(b=>/^(Proceed to Payment|Lock.*Proceed)/i.test(b.textContent.trim())).map(b=>({text:b.textContent,disabled:b.matches(':disabled')}))})`)
              await new Promise(r => setTimeout(r, 7000))
              for (let i = 0; i < 120; i++) {
                if (await evaluate(`[...document.querySelectorAll('button')].some(b=>/^(Proceed to Payment|Lock.*Proceed)/i.test(b.textContent.trim())&&!b.matches(':disabled'))`)) break
                await new Promise(r => setTimeout(r, 500))
              }
              entry.afterConfiguration = await evaluate('document.body?.innerText ?? ""')
              const readArgs = { p_submission_id: entry.submissionId }
              const readRpc = entry.service === 'tarpaulin_printing' ? 'tarpaulin' : entry.service
              const quote = guest ? await admin.rpc(`get_guest_${readRpc}_cost_preview`, { ...readArgs, p_session_id: guest.session_id, p_access_token: guest.access_token }) : entry.role === 'manual' ? await staff.client.rpc('get_manual_cost_summary', { ...readArgs, p_mode: 'preview' }) : await user.client.rpc(`get_registered_customer_${readRpc}_cost_preview`, readArgs)
              entry.authoritativeQuotation = quote.error ? { error: { code: quote.error.code, message: quote.error.message } } : quote.data
              if (quote.error && entry.role === 'registered') {
                const diagnostic = await user.client.rpc(`calculate_registered_customer_${readRpc}_cost`, readArgs)
                entry.calculationDiagnostic = diagnostic.error ? { code: diagnostic.error.code, message: diagnostic.error.message } : { accepted: true, data: diagnostic.data }
              }
              entry.finalProceedControl = await evaluate(`(()=>{const b=[...document.querySelectorAll('button')].find(e=>/^(Proceed to Payment|Lock.*Proceed)/i.test(e.textContent.trim()));return b?{text:b.textContent,disabled:b.matches(':disabled')}:null})()`)
              entry.finalFormState = await evaluate('[...document.querySelectorAll("form")].map(f=>({busy:f.getAttribute("aria-busy"),disabled:f.closest("fieldset")?.matches(":disabled"),controls:[...f.querySelectorAll("input:not([type=file]):not([type=hidden])")].map(e=>({name:e.name,value:e.value,checked:e.checked,disabled:e.matches(":disabled")}))}))')
              for (const width of [1440, 390]) {
                await command('Emulation.setDeviceMetricsOverride', { width, height: 1100, deviceScaleFactor: 1, mobile: false })
                await evaluate('window.scrollTo({top:0,left:0,behavior:"instant"})')
                await new Promise(r => setTimeout(r, 250))
                const height = await evaluate('document.documentElement.scrollHeight')
                const shot = await command('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x: 0, y: 0, width, height: Math.max(1100, height), scale: 1 } })
                writeFileSync(resolve(output, `${entry.role}-${entry.service}-configured-${width}.png`), Buffer.from(shot.data, 'base64'))
              }
            }
          }
          const shot = await command('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true })
          writeFileSync(resolve(output, `${entry.role}-${entry.service}-upload-result.png`), Buffer.from(shot.data, 'base64'))
        }
      }
      entry.lifecycle = 'PARTIAL: inspect recorded render, file validation and actual CPU evidence separately; Azure transport and payment finality unverified'
    } catch (error) {
      entry.render ??= 'FAIL'; entry.error = error.message; entry.lifecycle = 'BLOCKED at recorded operation; no later success inferred'
      try {
        entry.failurePage = await evaluate('({path:location.pathname,text:document.body?.innerText??""})')
        const shot = await command('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true })
        writeFileSync(resolve(output, `${entry.role}-${entry.service}-blocked.png`), Buffer.from(shot.data, 'base64'))
      } catch { /* Preserve the original diagnostic if the navigation itself is unavailable. */ }
    }
    save(); console.log(`${entry.role} ${entry.service}: ${entry.render}`)
  }
  record('No fabricated analysis/payment rows', true, 'Auth/profile/branch fixtures, real upload/validation attempts and existing protected processor invocations; no direct analysis-result or payment inserts.')
  results.completed = true; results.acceptancePassed = false; save()
  await command('Browser.close')
} catch (error) { results.failure = error.message; save(); console.error(error.message); process.exitCode = 1 }
finally {
  socket?.close(); if (browser?.exitCode === null) browser.kill()
  if (app?.exitCode === null) spawnSync('taskkill', ['/PID', String(app.pid), '/T', '/F'], { windowsHide: true, stdio: 'ignore' })
  if (log !== undefined) closeSync(log); closeSql()
  if (validatorStarted) {
    const own = JSON.parse(docker(['inspect', '--format', '{{json .Config.Labels}}', validatorName]))
    assert.equal(own['swiftpress.task'], project)
    docker(['rm', '-f', validatorName])
  }
  if (analyzerStarted) {
    const own = JSON.parse(docker(['inspect', '--format', '{{json .Config.Labels}}', analyzerName]))
    assert.equal(own['swiftpress.task'], project)
    docker(['rm', '-f', analyzerName])
  }
}
