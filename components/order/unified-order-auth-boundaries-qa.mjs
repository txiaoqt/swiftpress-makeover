// Actual HTTP authorization/expiry checks against the labelled disposable stack.
import assert from 'node:assert/strict'
import { randomUUID, randomBytes } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { spawnSync } from 'node:child_process'
import { createClient } from '@supabase/supabase-js'
import { root, evidence, project, assertOwned, sql, closeSql } from './unified-order-qa.mjs'
const out = { environment: project, fixture: 'Synthetic Auth identities; expired Guest fixture follows permanent Test 205, no live deadline changed', checks: [] }
const save = () => writeFileSync(resolve(evidence, 'auth-boundaries.json'), JSON.stringify(out, null, 2))
const q = s => "'" + s.replaceAll("'", "''") + "'"
const good = (r, s) => { assert.ok(!r.error, s + ': ' + r.error?.message); return r.data }
const check = (name, passed, response) => { out.checks.push({ name, passed, response }); save(); assert.ok(passed, name) }
try {
  assertOwned()
  const status = spawnSync(process.execPath, ['node_modules/supabase/dist/supabase.js', 'status', '--workdir', resolve(evidence, 'platform'), '-o', 'json'], { cwd: root, encoding: 'utf8', windowsHide: true, env: { ...process.env, DO_NOT_TRACK: '1', SUPABASE_TELEMETRY_DISABLED: 'true' } })
  assert.equal(status.status, 0)
  const cfg = JSON.parse(status.stdout); assert.equal(cfg.API_URL, 'http://127.0.0.1:58381')
  const opts = { auth: { persistSession: false, autoRefreshToken: false } }, admin = createClient(cfg.API_URL, cfg.SERVICE_ROLE_KEY, opts), anon = createClient(cfg.API_URL, cfg.ANON_KEY, opts)
  const branches = JSON.parse(await sql("SELECT json_agg(id) FROM public.branches WHERE name LIKE 'Unified isolated QA%' AND is_active;"))
  assert.ok(branches.length > 1)
  const token = randomBytes(32).toString('hex'), expired = randomUUID()
  await sql(`INSERT INTO public.guest_sessions(id,branch_id,access_token_hash,status,created_at,submission_expires_at,updated_at) VALUES(${q(expired)},${q(branches[0])},extensions.crypt(${q(token)},extensions.gen_salt('bf',4)),'open',clock_timestamp()-interval '10 minutes',clock_timestamp()-interval '5 minutes',clock_timestamp());`)
  const prior = JSON.parse(readFileSync(resolve(evidence, 'real-concurrency-initial.json')))
  const expiredArgs = { p_session_id: expired, p_access_token: token, p_submission_id: prior.submission }
  for (const [stage, rpc, more] of [
    ['save', 'set_guest_bw_print_configuration', { p_paper_size: 'a4', p_quantity: 2, p_finishing_code: 'none', p_folder_quantity: null, p_lamination_targets: [] }],
    ['pricing', 'calculate_guest_bw_print_cost', {}], ['Proceed', 'proceed_guest_bw_print_submission', {}],
  ]) {
    const r = await admin.rpc(rpc, { ...expiredArgs, ...more })
    check('Expired Guest credentials rejected at ' + stage, r.error?.code === '28000', { code: r.error?.code, message: r.error?.message })
  }
  const a = good(await admin.rpc('create_guest_session', { p_branch_id: branches[0] }), 'Guest A')[0]
  const b = good(await admin.rpc('create_guest_session', { p_branch_id: branches[1] }), 'Guest B')[0]
  const draft = good(await admin.rpc('create_guest_submission', { p_session_id: a.session_id, p_access_token: a.access_token, p_service_code: 'bw_print' }), 'Guest draft')
  const wrong = await admin.rpc('get_guest_upload_context', { p_session_id: b.session_id, p_access_token: b.access_token, p_submission_id: draft })
  check('Guest fixed branch/session ownership rejects another branch session', wrong.error?.code === 'P0002', { code: wrong.error?.code })
  const bad = await admin.rpc('get_guest_upload_context', { p_session_id: a.session_id, p_access_token: randomBytes(32).toString('hex'), p_submission_id: draft })
  check('Incorrect Guest token fails authentication', bad.error?.code === '28000', { code: bad.error?.code })
  const tarp = await admin.rpc('create_guest_submission', { p_session_id: a.session_id, p_access_token: a.access_token, p_service_code: 'tarpaulin_printing' })
  check('Tarpaulin remains unavailable to Guest', tarp.error?.code === '55000', { code: tarp.error?.code, message: tarp.error?.message })
  const hidden = await anon.rpc('get_guest_upload_context', { p_session_id: a.session_id, p_access_token: a.access_token, p_submission_id: draft })
  check('Anonymous browser cannot call service-only Guest mutation/read facade', hidden.error?.code === '42501', { code: hidden.error?.code })
  const password = randomBytes(24).toString('base64url') + 'Aa9!', email = `unified-boundaries-${randomUUID()}@example.invalid`
  const user = good(await admin.auth.admin.createUser({ email, password, email_confirm: true }), 'Auth identity').user
  await sql(`INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(${q(user.id)},'Synthetic QA boundaries','customer',true);`)
  const client = createClient(cfg.API_URL, cfg.ANON_KEY, opts); good(await client.auth.signInWithPassword({ email, password }), 'Actual customer password login')
  const foreign = await client.rpc('get_registered_customer_upload_context', { p_submission_id: prior.submission })
  check('A different authenticated Registered customer cannot read the draft', foreign.error?.code === 'P0002', { code: foreign.error?.code })
  const manual = await sql("SELECT id FROM public.order_submissions WHERE origin='staff_initiated' ORDER BY created_at DESC LIMIT 1;")
  const staffOnly = await client.rpc('get_manual_order_submission', { p_submission_id: manual })
  check('Authenticated customer cannot read staff Manual draft', staffOnly.error?.code === '42501', { code: staffOnly.error?.code, message: staffOnly.error?.message })
  out.passed = true
} catch (e) { out.error = e.message; out.passed = false; console.error(e.message); process.exitCode = 1 }
finally { closeSql(); save(); console.log(JSON.stringify({ passed: out.passed, checks: out.checks.length })) }
