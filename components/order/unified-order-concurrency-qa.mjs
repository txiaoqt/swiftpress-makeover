// Real local HTTP/DB operations. No result, price or payment is manufactured.
import assert from 'node:assert/strict'
import { randomBytes, randomUUID } from 'node:crypto'
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { spawn, spawnSync } from 'node:child_process'
import { createClient } from '@supabase/supabase-js'
import { root, evidence, project, assertOwned, docker, sql, closeSql } from './unified-order-qa.mjs'

const result = { environment: project, evidenceType: 'Actual isolated Auth, HTTP, storage and database operations; direct processor invocation excludes Azure delivery', checks: [] }
const recovering = process.argv.includes('--recover')
const save = () => writeFileSync(resolve(evidence, 'real-concurrency.json'), JSON.stringify(result, null, 2))
const check = (name, passed, detail) => { result.checks.push({ name, passed, detail }); save() }
const q = s => "'" + s.replaceAll("'", "''") + "'"
const expect = (r, stage) => { assert.ok(!r.error, stage + ': ' + (r.error?.message ?? '')); return r.data }
const python = (input, suffix) => new Promise((res, rej) => {
  const p = spawn('docker', ['exec', '-i', project + '-analyzer', 'python', '-', suffix], { windowsHide: true, stdio: ['pipe', 'pipe', 'pipe'] })
  let output = ''; const timer = setTimeout(() => { p.kill(); rej(new Error('Local processor timeout')) }, 90000)
  p.stdout.on('data', b => { output += b }); p.stderr.on('data', b => { output += b }); p.on('error', rej)
  p.on('exit', code => { clearTimeout(timer); res({ exitCode: code, output }) }); p.stdin.end(input)
})
try {
  assertOwned()
  assert.equal(JSON.parse(readFileSync(resolve(evidence, 'dependency-replay.json'))).passed, true)
  const cli = spawnSync(process.execPath, ['node_modules/supabase/dist/supabase.js', 'status', '--workdir', resolve(evidence, 'platform'), '-o', 'json'], { cwd: root, encoding: 'utf8', windowsHide: true, env: { ...process.env, DO_NOT_TRACK: '1', SUPABASE_TELEMETRY_DISABLED: 'true' } })
  assert.equal(cli.status, 0)
  const config = JSON.parse(cli.stdout)
  assert.equal(config.API_URL, 'http://127.0.0.1:58381')
  const options = { auth: { persistSession: false, autoRefreshToken: false } }, admin = createClient(config.API_URL, config.SERVICE_ROLE_KEY, options)
  const password = randomBytes(24).toString('base64url') + 'Aa9!'
  let email = `unified-concurrency-${randomUUID()}@example.invalid`, user, previous
  if (recovering) {
    previous = JSON.parse(readFileSync(resolve(evidence, 'real-concurrency-initial.json')))
    assert.equal(previous.environment, project)
    const owner = JSON.parse(await sql(`SELECT json_build_object('id',p.id,'name',p.full_name) FROM public.order_submissions s JOIN public.profiles p ON p.id=s.customer_id WHERE s.id=${q(previous.submission)};`))
    assert.equal(owner.name, 'Synthetic QA concurrency')
    user = expect(await admin.auth.admin.getUserById(owner.id), 'synthetic fixture identity').user; email = user.email
    expect(await admin.auth.admin.updateUserById(user.id, { password }), 'task-only fixture password')
    result.priorEvidence = 'real-concurrency-initial.json; explicit-analysis-recovery.log'
    result.workerConcurrency = 'Initial claim timed out; explicit sequential recovery completed. Not a concurrent-worker pass.'
  } else {
    user = expect(await admin.auth.admin.createUser({ email, password, email_confirm: true }), 'synthetic Auth identity').user
    await sql(`INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(${q(user.id)},'Synthetic QA concurrency','customer',true);`)
  }
  const client = createClient(config.API_URL, config.ANON_KEY, options)
  expect(await client.auth.signInWithPassword({ email, password }), 'actual password sign-in')
  const branch = await sql("SELECT id FROM public.branches WHERE name LIKE 'Unified isolated QA%' AND is_active ORDER BY created_at LIMIT 1;")
  assert.match(branch, /^[a-f0-9-]{36}$/)
  const submission = recovering ? previous.submission : expect(await client.rpc('create_registered_customer_submission', { p_branch_id: branch, p_service_code: 'bw_print' }), 'protected draft creation')
  result.submission = submission
  const args = { p_submission_id: submission }
  if (!recovering) {
    const denied = await Promise.all([client.rpc('proceed_registered_customer_bw_print_submission', args), client.rpc('proceed_registered_customer_bw_print_submission', args)])
    check('Two real concurrent Proceed requests reject an empty draft', denied.every(x => !!x.error), denied.map(x => ({ code: x.error?.code, message: x.error?.message })))
  }
  const context = expect(await client.rpc('get_registered_customer_upload_context', args), 'protected upload read')
  const bytes = readFileSync(resolve(evidence, 'authenticated-production/synthetic-document.pdf'))
  let file = previous?.file
  if (!recovering) {
    expect(await client.storage.from('order-files').upload(context.next_storage_object_name, bytes, { contentType: 'application/pdf', upsert: false }), 'existing customer storage upload')
    file = expect(await client.rpc('register_registered_customer_staged_file', { p_object_name: context.next_storage_object_name, p_original_file_name: 'synthetic-concurrency.pdf' }), 'existing customer registration')
  } else assert.ok(context.files.some(f => f.id === file), 'Recover only the exact owned and verified file')
  result.file = file; save()
  const secret = (name, key) => {
    const x = JSON.parse(docker(['inspect', '--format', '{{json .}}', project + '-' + name]))
    assert.equal(x.Config.Labels['swiftpress.task'], project)
    return x.Config.Env.find(v => v.startsWith(key + '='))?.slice(key.length + 1)
  }
  const request = async (port, path, key) => {
    const r = await fetch(`http://127.0.0.1:${port}${path}`, { method: 'POST', headers: { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' }, body: JSON.stringify({ file_id: file }), signal: AbortSignal.timeout(45000) })
    return { status: r.status, body: await r.json() }
  }
  const validated = await request(58391, '/v1/validate', secret('validator', 'SWIFTPRESS_VALIDATOR_SHARED_SECRET'))
  check('Actual current validator processes uploaded PDF', validated.body.status === 'valid', validated)
  if (validated.body.status !== 'valid') throw Error('Actual validation unavailable; do not synthesize a result')
  const admitted = await Promise.all([request(58392, '/v1/analyze', secret('analyzer', 'SWIFTPRESS_AFA_SHARED_SECRET')), request(58392, '/v1/analyze', secret('analyzer', 'SWIFTPRESS_AFA_SHARED_SECRET'))])
  result.concurrentDispatchResponses = admitted
  const analyses = JSON.parse(await sql(`SELECT coalesce(jsonb_agg(to_jsonb(a)),'[]'::jsonb) FROM public.file_analyses a WHERE file_id=${q(file)};`))
  check('Concurrent analyzer admission creates one database analysis', analyses.length === 1, analyses)
  assert.equal(analyses.length, 1)
  const driver = `import sys\nfrom uuid import UUID\nfrom app.settings import Settings\nfrom app.supabase_gateway import SupabaseGateway\nfrom app.dispatch import DispatchEvent\nfrom app.orchestrator import AnalysisOrchestrator\ns=Settings();g=SupabaseGateway(s)\nd=g.prepare_dispatch(UUID(${JSON.stringify(file)}),s)\nprint('DISPATCH',d.model_dump_json())\nif d.state=='queued' and d.event_id:\n state,c=g.claim_event(DispatchEvent(analysis_id=d.analysis_id,event_id=d.event_id,lane='general'),'unified-concurrent-'+sys.argv[1],s)\n print('CLAIM',state)\n if c: print('ACTUAL_PROCESSOR',AnalysisOrchestrator(g,s).execute_claimed(c).model_dump_json())\n`
  if (!recovering) {
    const claims = await Promise.all([python(driver, 'A'), python(driver, 'B')])
    result.directConcurrentClaims = claims
    check('Only one concurrent worker owns the actual processing attempt', claims.filter(c => c.output.includes('CLAIM claimed')).length === 1, claims)
  }
  const finished = JSON.parse(await sql(`SELECT to_jsonb(a) FROM public.file_analyses a WHERE file_id=${q(file)};`))
  check('Actual CPU analyzer completes via existing protected operation', finished.status === 'completed', finished)
  if (finished.status !== 'completed') throw Error('Actual CPU completion unavailable; no replacement result inserted')
  const setArgs = { ...args, p_paper_size: 'a4', p_quantity: 2, p_finishing_code: 'none', p_folder_quantity: null, p_lamination_targets: [] }
  expect(await client.rpc('set_registered_customer_bw_print_configuration', setArgs), 'existing configuration action RPC')
  const quote = expect(await client.rpc('calculate_registered_customer_bw_print_cost', args), 'authoritative cost RPC')
  result.authoritativeQuote = quote; save()
  const locks = await Promise.all([client.rpc('proceed_registered_customer_bw_print_submission', args), client.rpc('proceed_registered_customer_bw_print_submission', args)])
  result.concurrentLocks = locks.map(x => ({ code: x.error?.code, message: x.error?.message, data: x.data }))
  const beforeRepeat = await sql(`SELECT configuration_locked_at::text FROM public.order_submissions WHERE id=${q(submission)};`)
  const repeated = await client.rpc('proceed_registered_customer_bw_print_submission', args)
  const afterRepeat = await sql(`SELECT configuration_locked_at::text FROM public.order_submissions WHERE id=${q(submission)};`)
  check('Concurrent and repeated Proceed retain one stable database lock', !!beforeRepeat && beforeRepeat === afterRepeat, { beforeRepeat, afterRepeat, repeatedCode: repeated.error?.code, locks: result.concurrentLocks })
  const edited = await client.rpc('set_registered_customer_bw_print_configuration', { ...setArgs, p_quantity: 3 })
  check('Real locked draft rejects edits', !!edited.error, { code: edited.error?.code, message: edited.error?.message })
  result.paymentFinality = 'UNVERIFIED: no provider checkout, payment, queue admission or inventory consumption fabricated'
} catch (e) { result.blocker = e.message; save(); console.error(e.message); process.exitCode = 1 }
finally { closeSql(); save() }
