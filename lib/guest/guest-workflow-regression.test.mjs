import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import vm from 'node:vm'

const require = createRequire(import.meta.url)
const ts = require('typescript')
const root = new URL('../../', import.meta.url)
const read = (path) => readFileSync(new URL(path, root), 'utf8')
// Inspect returned JSX without starting Next.js or invoking child services.
const jsx = (type, props) => ({ type, props: props ?? {} })
const jsxRuntime = { jsx, jsxs: jsx, Fragment: 'fragment' }
function nodes(value) {
  if (Array.isArray(value)) return value.flatMap(nodes)
  if (!value || typeof value !== 'object') return []
  return [value, ...nodes(value.props?.children)]
}
function text(value) {
  if (Array.isArray(value)) return value.map(text).join(' ')
  if (value && typeof value === 'object') return text(value.props?.children)
  return typeof value === 'string' || typeof value === 'number' ? String(value) : ''
}
function load(path, mocks = {}, extra = '') {
  const exports = {}
  const source = ts.transpileModule(read(path) + extra, { fileName: path, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText
  vm.runInNewContext(source, { exports, require: (name) => name === 'server-only' ? {} : name === 'react/jsx-runtime' ? jsxRuntime : mocks[name], Set, Map, Error, Response, console,
    process: { env: { SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED: 'false' } } })
  return exports
}
const submission = '00000000-0000-4000-8000-000000000101'
const fileId = '00000000-0000-4000-8000-000000000201'
const credentials = { sessionId: '00000000-0000-4000-8000-000000000301', token: 'test-only-never-output' }
function processing({ service = 'bw_print', status = 'pending', after = status, available = true, own = true, expireAfter = false, canonical = true } = {}) {
  let reads = 0, validations = 0, analyses = 0
  const admin = { rpc: async (name) => {
    if (name === 'get_guest_canonical_preview_artifact') return canonical ? { data: { file_id: fileId }, error: null } : { data: null, error: {} }
    reads++
    if (expireAfter && reads > 1) return { data: null, error: { code: '28000' } }
    return { data: { submission_id: submission, service_code: service, files: own ? [{ id: fileId, validation_status: reads === 1 ? status : after }] : [] }, error: null }
  } }
  const loaded = load('lib/guest/file-processing.ts', {
    '../supabase/admin': { createAdminClient: () => admin },
    '../order/registered-customer-validator-client': { validateRegisteredCustomerFile: async () => { validations++; return { available } } },
    '../order/registered-customer-analyzer-client': { analyzeRegisteredCustomerFile: async () => { analyses++; return { available: true } } },
  })
  return { run: () => loaded.processGuestFile(credentials, submission, fileId), calls: () => ({ validations, analyses }) }
}
// Exercise the actual server page while keeping authorization/RPC dependencies
// controlled. These are mocked page contracts, not native SQL/HTTP acceptance.
function analysisPage({ service = 'bw_print', state = 'completed', rpcError = null,
  detail = { submission_id: submission, service_code: service, files: [] },
  errorCode = null, authorized = true } = {}) {
  const calls = [], diagnostics = []
  const admin = { rpc: async (name, args) => {
    calls.push(name)
    assert.equal(args.p_submission_id, submission)
    assert.equal(args.p_session_id, credentials.sessionId)
    assert.equal(args.p_access_token, credentials.token)
    return { error: rpcError, data: {} }
  } }
  const { default: page } = load('app/guest/order/draft/[submissionId]/analysis/page.tsx', {
    'next/link': { default: 'a' },
    'next/navigation': { redirect: path => { throw new Error(`REDIRECT:${path}`) }, notFound: () => { throw new Error('NOT_FOUND') } },
    '../../../../../../lib/auth/guest-session': { readGuestCredentials: async () => authorized ? credentials : null },
    '../../../../../../lib/guest/guest-analysis-overview': { readGuestAnalysisOverview: async () => ({ errorCode,
      results: { submission_id: submission, service_code: service, state, files: [] } }) },
    '../../../../../../lib/order/registered-customer-bw-print': { parseBwAnalysisResults: () => detail },
    '../../../../../../lib/order/registered-customer-colored-print': { parseColoredAnalysisResults: () => detail, coloredPageContentLabel: () => '' },
    '../../../../../order/draft/[submissionId]/analysis/bw-page-base-analysis-label': {},
    '../../../../../../lib/supabase/admin': { createAdminClient: () => admin },
    '../../../../../../lib/guest/guest-rpc-diagnostic': { logGuestRpcDiagnostic: entry => diagnostics.push(entry) },
    '../../../../../../lib/guest/presentation': load('lib/guest/presentation.ts'),
    '../../../../canonical-preview': { GuestCanonicalPreview: 'preview' },
    '../../../../workflow-progress': { GuestWorkflowProgress: 'progress' },
  })
  return { calls, diagnostics, run: () => page({ params: Promise.resolve({ submissionId: submission }) }) }
}
for (const service of ['bw_print', 'colored_print', 'book_binding']) {
  test(`${service} validation reaches canonical readiness without starting AFA`, async () => {
    const flow = processing({ service, status: 'pending', after: 'valid' })
    assert.equal((await flow.run()).status, 'valid')
    assert.equal(flow.calls().analyses, 0)
  })
}
for (const status of ['pending', 'invalid']) {
  test(`${status} never enters AFA even when validator reports available`, async () => {
    const flow = processing({ status })
    const result = await flow.run()
    assert.equal(result.status, status)
    assert.equal(result.retryable, status === 'pending')
    assert.equal(flow.calls().analyses, 0)
  })
}
test('unavailable validator never enters AFA', async () => {
  const flow = processing({ available: false })
  assert.equal((await flow.run()).status, 'unavailable')
  assert.equal(flow.calls().analyses, 0)
})
test('valid Photo image never invokes analyzer', async () => {
  const flow = processing({ service: 'photo_print', after: 'valid' })
  assert.equal((await flow.run()).status, 'valid')
  assert.equal(flow.calls().analyses, 0)
})
test('missing canonical document remains retryable without AFA', async () => {
  const flow = processing({ after: 'valid', canonical: false })
  assert.equal((await flow.run()).retryable, true)
  assert.equal(flow.calls().analyses, 0)
})
test('ownership and session expiry fail closed before analyzer', async () => {
  const other = processing({ own: false })
  await assert.rejects(other.run())
  assert.equal(other.calls().validations, 0)
  const expired = processing({ after: 'valid', expireAfter: true })
  await assert.rejects(expired.run())
  assert.equal(expired.calls().analyses, 0)
})
test('upload parser rejects HTML and malformed JSON, preserves safe messages', async () => {
  const { readGuestJson, safeGuestMessage } = load('lib/guest/presentation.ts')
  assert.equal(Object.keys(await readGuestJson(new Response('<!DOCTYPE html>', { headers: { 'Content-Type': 'text/html' } }))).length, 0)
  assert.equal(Object.keys(await readGuestJson(new Response('{bad', { headers: { 'Content-Type': 'application/json' } }))).length, 0)
  const body = await readGuestJson(Response.json({ message: 'Walk-in session expired.' }))
  assert.equal(safeGuestMessage(body.message, 'Retry'), 'Walk-in session expired.')
  assert.equal(safeGuestMessage("Unexpected token '<' <!DOCTYPE>", 'Retry safely'), 'Retry safely')
  const client = read('app/guest/order/draft/[submissionId]/guest-file-upload.tsx')
  assert.ok(client.indexOf('if (!authorization.ok') < client.indexOf('uploadToSignedUrl'))
  assert.doesNotMatch(client, /await (authorization|registration)\.json\(\)/)
  assert.match(client, /< 5/)
  assert.match(client, /controller\.abort\(\)/)
})
test('human labels and Guest-only continuation remain coherent', () => {
  const { guestServiceLabel, guestDisplayLabel } = load('lib/guest/presentation.ts')
  for (const [code, label] of Object.entries({ bw_print: 'B&W Print', colored_print: 'Colored Print', book_binding: 'Book Binding', photo_print: 'Photo Print' })) assert.equal(guestServiceLabel(code), label)
  assert.equal(guestServiceLabel('bw_print', 'Catalog B&W'), 'Catalog B&W')
  assert.equal(guestDisplayLabel('formal_attire'), 'Formal Attire')
  const draft = read('app/guest/order/draft/[submissionId]/page.tsx')
  assert.match(draft, /public_service_catalog/)
  assert.match(draft, /import \{ createClient \} from '\.\.\/\.\.\/\.\.\/\.\.\/\.\.\/lib\/supabase\/server'/)
  assert.match(draft, /publicClient\.from\('public_service_catalog'\)/)
  assert.doesNotMatch(draft, /createAdminClient\(\)\.from\('public_service_catalog'\)/)
  assert.match(draft, /guestServiceLabel\(submission\.service_code, catalog\?\.display_name\)/)
  const ast = ts.createSourceFile('page.tsx', draft, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
  const elements = []
  function visit(node) {
    if (ts.isJsxElement(node)) elements.push(node)
    ts.forEachChild(node, visit)
  }
  visit(ast)
  assert.ok(elements.some(node => node.openingElement.tagName.getText(ast) === 'h1' &&
    node.children.some(child => ts.isJsxText(child) && child.text.trim() === 'Upload')))
  assert.ok(elements.some(node => node.openingElement.tagName.getText(ast) === 'p' &&
    node.children.some(child => ts.isJsxExpression(child) && child.expression?.getText(ast) === 'title')))
  let readyExpression
  function findReady(node) {
    if (ts.isVariableDeclaration(node) && node.name.getText(ast) === 'photoReady') readyExpression = node.initializer
    ts.forEachChild(node, findReady)
  }
  findReady(ast)
  assert.ok(readyExpression)
  const ready = (service = 'photo_print', statuses = ['valid'], pending = []) => vm.runInNewContext(
    readyExpression.getText(ast), { submission: { service_code: service }, uploadContext: {
      pending_removals: pending, files: statuses.map(validation_status => ({ validation_status })),
    } })
  assert.equal(ready(), true)
  assert.equal(ready('bw_print'), false)
  for (const statuses of [[], ['pending'], ['invalid'], ['valid', 'valid']]) assert.equal(ready('photo_print', statuses), false)
  assert.equal(ready('photo_print', ['valid'], [{}]), false)
  assert.match(draft, /photoReady=\{photoReady\}/)
  const upload = read('app/guest/order/draft/[submissionId]/guest-file-upload.tsx')
  assert.match(upload, /photoReady\s*\?\s*<Link\s+href=\{`\/guest\/order\/draft\/\$\{context\.submission_id\}\/configuration`\}/)
  const config = read('app/guest/order/draft/[submissionId]/configuration/page.tsx')
  assert.match(config, /photo \? `\/guest\/order\/draft\/\$\{submissionId\}` : `\/guest\/order\/draft\/\$\{submissionId\}\/analysis`/)
  const analysis = read('app/guest/order/draft/[submissionId]/analysis/page.tsx')
  assert.match(analysis, /isBookBinding/)
  for (const path of ['app/guest/order/draft/[submissionId]/page.tsx', 'app/guest/order/draft/[submissionId]/configuration/page.tsx', 'app/guest/order/draft/[submissionId]/review/page.tsx']) assert.doesNotMatch(read(path), /href=[{]?['"`]\/order\//)
})
test('completed document analysis uses trusted service results and never sends Photo to AFA', () => {
  const source = read('app/guest/order/draft/[submissionId]/analysis/page.tsx')
  assert.match(source, /get_guest_bw_print_analysis_results/)
  assert.match(source, /get_guest_colored_print_analysis_results/)
  assert.match(source, /parseBwAnalysisResults/)
  assert.match(source, /parseColoredAnalysisResults/)
  assert.match(source, /hasPrintableContent/)
  assert.match(source, /GuestCanonicalPreview/)
  assert.doesNotMatch(source, /get_registered_customer_.*analysis_results/)
  const { GuestWorkflowProgress } = load('app/guest/workflow-progress.tsx', { 'next/link': { default: 'a' } })
  const steps = photo => nodes(GuestWorkflowProgress({ submissionId: submission, step: 'Upload', photo }))
    .filter(node => node.type === 'span' && node.props['aria-label']).map(node => node.props['aria-label'])
  assert.deepEqual(steps(true), ['Upload', 'Configuration', 'Review', 'Payment'])
  assert.deepEqual(steps(false), ['Upload', 'Analysis', 'Configuration', 'Review', 'Payment'])
})
test('analysis dispatch calls only the authoritative service detail contract', () => {
  const source = read('app/guest/order/draft/[submissionId]/analysis/page.tsx')
  assert.match(source, /if \(complete && isBwPrint\) \{[\s\S]*get_guest_bw_print_analysis_results[\s\S]*\} else if \(complete && isColoredPrint\) \{[\s\S]*get_guest_colored_print_analysis_results/)
  assert.doesNotMatch(source, /Promise\.all[\s\S]*get_guest_(?:bw|colored)_print_analysis_results/)
  assert.match(source, /const isBookBinding = results\.service_code === 'book_binding'/)
  assert.doesNotMatch(source, /results\.service_code === 'book_binding'[\s\S]{0,160}get_guest_(?:bw|colored)_print_analysis_results/)
})
test('expected analysis detail responses fail closed on RPC, parser, identity, or service mismatch', async () => {
  for (const service of ['bw_print', 'colored_print']) {
    const good = { submission_id: submission, service_code: service, files: [] }
    const valid = analysisPage({ service, detail: good })
    await valid.run()
    assert.deepEqual(valid.calls, [`get_guest_${service}_analysis_results`])
    assert.equal(valid.diagnostics.length, 0)
    const rpcFailure = analysisPage({ service, rpcError: { code: '57014' } })
    await assert.rejects(rpcFailure.run(), /could not load the .* analysis/)
    assert.equal(rpcFailure.diagnostics[0].stage, 'rpc_error')
    for (const [detail, stage] of [[null, 'parser_rejection'],
      [{ ...good, submission_id: fileId }, 'identity_mismatch'],
      [{ ...good, service_code: service === 'bw_print' ? 'colored_print' : 'bw_print' }, 'service_mismatch']]) {
      const rejected = analysisPage({ service, detail })
      await assert.rejects(rejected.run(), /rejected an invalid .* analysis response/)
      assert.equal(rejected.diagnostics[0].stage, stage)
    }
    const expired = analysisPage({ service, rpcError: { code: '28000' } })
    await assert.rejects(expired.run(), /REDIRECT:\/guest\/session-ended/)
  }
})
test('upload and analysis retain separate canonical viewer responsibilities', () => {
  const draft = read('app/guest/order/draft/[submissionId]/page.tsx')
  const analysis = read('app/guest/order/draft/[submissionId]/analysis/page.tsx')
  assert.doesNotMatch(draft, /GuestCanonicalPreview|canonical-preview/)
  assert.match(analysis, /GuestCanonicalPreview files=\{previewFiles\}/)
  assert.match(analysis, /file\.analysis\?\.status === 'completed'/)
})
test('validation retry is offered only for pending files and never alongside terminal status', () => {
  const source = read('app/guest/order/draft/[submissionId]/guest-file-upload.tsx')
  assert.match(source, /file\.validation_status === 'pending' \? <button[\s\S]*Retry checking/)
  assert.doesNotMatch(source, /file\.validation_status !== 'invalid' \? <button/)
  assert.match(source, /disabled=\{busy \|\| processingFileId === file\.id\}/)
  assert.doesNotMatch(source, /Files are checked automatically\. Retry checking/)
})
test('Guest navigation is server-session-aware across admission and session failure pages', () => {
  const layout = read('app/guest/layout.tsx')
  const start = read('app/guest/[branchId]/actions.ts')
  assert.match(layout, /await getGuestSession\(\)/)
  assert.match(layout, /session\?\.status === 'open'/)
  assert.match(layout, /canChooseService \? <Link href="\/guest\/order\/new"/)
  assert.match(start, /setGuestCredentials[\s\S]*revalidatePath\('\/guest', 'layout'\)[\s\S]*redirect\('\/guest\/order\/new'\)/)
  assert.doesNotMatch(read('app/guest/not-found.tsx'), /href="\/guest\/order\/new"/)
  assert.match(read('app/guest/order/new/page.tsx'), /if \(!session\) redirect\('\/guest\/session-ended'\)/)
})
test('Guest Proceed is the only AFA start boundary and analysis is results-only', async () => {
  const processingSource = read('lib/guest/file-processing.ts')
  const action = read('app/guest/order/draft/[submissionId]/analysis-actions.ts')
  const analysis = read('app/guest/order/draft/[submissionId]/analysis/page.tsx')
  const upload = read('app/guest/order/draft/[submissionId]/guest-file-upload.tsx')
  assert.doesNotMatch(processingSource, /analyzeRegisteredCustomerFile/)
  assert.match(action, /analyzeRegisteredCustomerFile/)
  assert.match(action, /\['bw_print', 'colored_print', 'book_binding'\]/)
  assert.doesNotMatch(action, /tarpaulin_printing|photo_print/)
  assert.doesNotMatch(analysis, /AnalysisRefresh|router\.refresh|setInterval/)
  for (const state of ['idle', 'queued', 'processing', 'failed']) {
    const incomplete = analysisPage({ state })
    await assert.rejects(incomplete.run(), error => error.message === `REDIRECT:/guest/order/draft/${submission}`)
    assert.equal(incomplete.calls.length, 0)
  }
  const unauthorized = analysisPage({ authorized: false })
  await assert.rejects(unauthorized.run(), /REDIRECT:\/guest\/session-ended/)
  assert.equal(unauthorized.calls.length, 0)
  const expired = analysisPage({ errorCode: '28000' })
  await assert.rejects(expired.run(), /REDIRECT:\/guest\/session-ended/)
  assert.equal(expired.calls.length, 0)
  await analysisPage({ state: 'completed' }).run()
  assert.match(upload, /createGuestAnalysisObserver/)
  assert.match(upload, /router\.replace\(`\/guest\/order\/draft\/\$\{context\.submission_id\}\/analysis`\)/)
  assert.doesNotMatch(upload, /localStorage|sessionStorage|p_access_token|guestTokenCookieName/)
})
test('Guest branch entry uses the public server client and separates query failure from no row', () => {
  const entry = read('app/guest/[branchId]/page.tsx')
  const start = read('app/guest/[branchId]/actions.ts')
  assert.match(entry, /import \{ createClient \} from '\.\.\/\.\.\/\.\.\/lib\/supabase\/server'/)
  assert.doesNotMatch(entry, /createAdminClient|lib\/supabase\/admin/)
  assert.match(entry, /const supabase = await createClient\(\)/)
  assert.match(entry, /const \{ data: branch, error: branchError \} = await supabase[\s\S]*\.from\('public_active_branches'\)[\s\S]*\.select\('id, name, address'\)/)
  const queryError = entry.indexOf('if (branchError)')
  const noBranch = entry.indexOf('if (!branch) notFound()')
  assert.ok(queryError >= 0 && queryError < noBranch)
  assert.match(entry, /if \(branchError\) \{\s*throw new Error\('SwiftPress could not load the Guest branch\.'\)\s*\}/)
  assert.match(start, /import \{ createAdminClient \} from '\.\.\/\.\.\/\.\.\/lib\/supabase\/admin'/)
  assert.match(start, /createAdminClient\(\)\.rpc\('create_guest_session'/)
})
test('Guest service selection uses public-safe reads and separates query failures from branch absence', () => {
  const selection = read('app/guest/order/new/page.tsx')
  assert.match(selection, /import \{ createClient \} from '\.\.\/\.\.\/\.\.\/\.\.\/lib\/supabase\/server'/)
  assert.doesNotMatch(selection, /createAdminClient|lib\/supabase\/admin/)
  assert.match(selection, /const supabase = await createClient\(\)/)
  assert.match(selection, /data: branch, error: branchError/)
  assert.match(selection, /data: services, error: serviceError/)
  assert.match(selection, /supabase\.from\('public_active_branches'\)\.select\('id, name, address'\)/)
  assert.match(selection, /supabase\.from\('public_service_catalog'\)\.select\('code, display_name, sort_order'\)\.eq\('allows_walk_in_orders', true\)\.order\('sort_order'\)/)

  const branchError = selection.indexOf('if (branchError)')
  const serviceError = selection.indexOf('if (serviceError)')
  const noBranch = selection.indexOf("if (!branch) redirect('/guest/session-ended')")
  assert.ok(branchError >= 0 && serviceError > branchError && noBranch > serviceError)
  assert.match(selection, /if \(branchError\) \{\s*throw new Error\('SwiftPress could not load the Guest branch\.'\)\s*\}/)
  assert.match(selection, /if \(serviceError\) \{\s*throw new Error\('SwiftPress could not load Guest services\.'\)\s*\}/)

  assert.match(selection, /\['bw_print', 'colored_print', 'book_binding', 'photo_print'\]\.includes\(service\.code\)/)
  assert.doesNotMatch(selection, /'tarpaulin_printing'/)

  const start = read('app/guest/[branchId]/actions.ts')
  assert.match(start, /import \{ createAdminClient \} from '\.\.\/\.\.\/\.\.\/lib\/supabase\/admin'/)
  assert.match(start, /createAdminClient\(\)\.rpc\('create_guest_session'/)
})
test('Guest branch entry distinguishes no session, same-branch OPEN, and same-branch ANCHORED', () => {
  const entry = read('app/guest/[branchId]/page.tsx')
  assert.match(entry, /const session = await getGuestSession\(\)/)
  assert.match(entry, /session\?\.branchId === branchId/)
  assert.match(entry, /session\.status === 'open'\) redirect\('\/guest\/order\/new'\)/)
  assert.match(entry, /recoverAnchoredGuestOrder\(session\)[\s\S]*redirect\(`\/guest\/order\/\$\{recovery\.orderId\}`\)/)
  assert.match(entry, /session \? <p role="alert"[\s\S]*: <StartGuestForm branchId=\{branchId\} \/>/)
})
test('same-branch start action resumes OPEN service flow and ANCHORED tracking without a new session', () => {
  const start = read('app/guest/[branchId]/actions.ts')
  assert.match(start, /if \(existing\) \{[\s\S]*existing\.branchId !== branchId[\s\S]*existing\.status === 'anchored'/)
  assert.match(start, /existing\.status === 'anchored'[\s\S]*recoverAnchoredGuestOrder\(existing\)[\s\S]*redirect\(`\/guest\/order\/\$\{recovery\.orderId\}`\)[\s\S]*redirect\('\/guest\/session-ended'\)/)
  assert.match(start, /if \(existing\) \{[\s\S]*redirect\('\/guest\/order\/new'\)[\s\S]*\}[\s\S]*create_guest_session/)
})
test('anchored order selection recovers tracking and never renders new-order selection', () => {
  const selection = read('app/guest/order/new/page.tsx')
  const anchored = selection.indexOf("if (session.status === 'anchored')")
  const catalog = selection.indexOf("from('public_service_catalog')")
  assert.ok(anchored >= 0 && anchored < catalog)
  assert.match(selection, /recoverAnchoredGuestOrder\(session\)[\s\S]*redirect\(`\/guest\/order\/\$\{recovery\.orderId\}`\)[\s\S]*redirect\('\/guest\/session-ended'\)/)
})
test('createGuestDraftAction blocks ANCHORED sessions before submission creation', () => {
  const action = read('app/guest/order/new/actions.ts')
  const anchored = action.indexOf("if (session.status === 'anchored')")
  const create = action.indexOf("rpc('create_guest_submission'")
  assert.ok(anchored >= 0 && anchored < create)
  assert.match(action, /recoverAnchoredGuestOrder\(session\)[\s\S]*redirect\(`\/guest\/order\/\$\{recovery\.orderId\}`\)[\s\S]*redirect\('\/guest\/session-ended'\)/)
})
test('session-ended recovers valid OPEN and ANCHORED sessions but still renders true unavailability', async () => {
  async function run(session, recovery = null) {
    let recoveries = 0
    const { default: page } = load('app/guest/session-ended/page.tsx', {
      'next/link': { default: 'a' },
      'next/navigation': { redirect: path => { throw new Error(`REDIRECT:${path}`) } },
      '../../../lib/auth/guest-session': { getGuestSession: async () => session },
      '../../../lib/guest/anchored-order-recovery': { recoverAnchoredGuestOrder: async value => {
        assert.equal(value, session); recoveries++; return recovery
      } },
    })
    const result = await page()
    return { result, recoveries }
  }
  await assert.rejects(run({ status: 'open' }), error => error.message === 'REDIRECT:/guest/order/new')
  await assert.rejects(run({ status: 'anchored' }, { orderId: fileId }),
    error => error.message === `REDIRECT:/guest/order/${fileId}`)
  for (const session of [null, { status: 'anchored' }]) {
    const unavailable = await run(session)
    assert.equal(unavailable.recoveries, session ? 1 : 0)
    assert.match(text(unavailable.result), /Walk-in session unavailable/)
    assert.match(text(unavailable.result), /session is no longer available.*order cannot be continued/)
    assert.ok(nodes(unavailable.result).some(node => node.type === 'a' && node.props.href === '/'))
    assert.ok(!nodes(unavailable.result).some(node => node.props?.href === '/guest/order/new'))
  }
})
test('anchored layout exposes Track order instead of Choose service and keeps tokens server-only', () => {
  const layout = read('app/guest/layout.tsx')
  assert.match(layout, /canChooseService \? <Link href="\/guest\/order\/new"[\s\S]*: recovery \? <Link href=\{`\/guest\/order\/\$\{recovery\.orderId\}`\}/)
  assert.match(layout, />Track order<\/Link>/)
  assert.doesNotMatch(layout, /session\.token|p_access_token|localStorage|sessionStorage/)
  const recovery = read('lib/guest/anchored-order-recovery.ts')
  assert.match(recovery, /import 'server-only'/)
  assert.match(recovery, /await readGuestOrderAnchor\(\)/)
  assert.match(recovery, /rpc\('get_guest_order_tracking'/)
  assert.match(recovery, /p_access_token: session\.token/)
  assert.match(recovery, /p_order_id: orderId/)
  assert.doesNotMatch(recovery, /get_guest_anchored_order_recovery/)
  for (const path of ['app/guest/[branchId]/page.tsx', 'app/guest/order/new/page.tsx', 'app/guest/session-ended/page.tsx', 'app/guest/layout.tsx']) assert.doesNotMatch(read(path), /session\.token|p_access_token|localStorage|sessionStorage/)
})
test('upload picker and dropzone share the same protected upload flow', () => {
  const source = read('app/guest/order/draft/[submissionId]/guest-file-upload.tsx')
  assert.match(source, /onDrop=[\s\S]*choose\(event\.dataTransfer\.files\[0\]\)/)
  assert.match(source, /onChange=[\s\S]*choose\(event\.target\.files\?\.\[0\]\)/)
  assert.match(source, /\/guest\/api\/uploads\/authorize/)
  assert.match(source, /\/guest\/api\/uploads\/register/)
  assert.match(source, /Current Files/)
  assert.match(source, /break-words/)
  assert.doesNotMatch(source, /localStorage|sessionStorage|p_access_token/)
})
test('registration failure claims a durable staged cleanup barrier before deleting Storage', async () => {
  const validPath = `walk-in/${credentials.sessionId}/${submission}/1`
  const context = (path = validPath) => ({
    submission_id: submission,
    next_file_sequence: 1,
    next_storage_object_name: path,
    can_upload_more: true,
  })
  async function run({
    path = validPath,
    precheck = { data: context(), error: null },
    registration = { data: fileId, error: null },
    cleanup = 'removed',
  } = {}) {
    const calls = []
    const claims = []
    const processed = []
    const admin = {
      rpc: async (name, parameters) => {
        calls.push([name, parameters])
        return name === 'get_guest_upload_context' ? precheck : registration
      },
    }
    const { POST } = load('app/guest/api/uploads/register/route.ts', {
      'next/server': { NextResponse: { json: (body, init = {}) => Response.json(body, init) } },
      '../../../../../lib/auth/guest-session': { readGuestCredentials: async () => credentials },
      '../../../../../lib/guest/file-processing': {
        processGuestFile: async (...arguments_) => {
          processed.push(arguments_)
          return { status: 'valid', retryable: false, message: 'Validated.' }
        },
      },
      '../../../../../lib/order/customer-draft-file-removal': {
        cleanupGuestStagedUpload: async (...arguments_) => {
          claims.push(arguments_)
          return cleanup
        },
      },
      '../../../../../lib/supabase/admin': { createAdminClient: () => admin },
    })
    const response = await POST(new Request('http://localhost/guest/api/uploads/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ path, originalFileName: 'document.pdf' }),
    }))
    return { calls, claims, processed, response }
  }

  const malformed = await run({ path: 'registered/private.pdf' })
  assert.equal(malformed.response.status, 400)
  assert.equal(malformed.claims.length, 0)

  const crossSession = await run({
    path: `walk-in/00000000-0000-4000-8000-000000000999/${submission}/1`,
  })
  assert.equal(crossSession.response.status, 400)
  assert.equal(crossSession.claims.length, 0)

  const mismatch = await run({ precheck: { data: context(`walk-in/${credentials.sessionId}/${submission}/2`), error: null } })
  assert.equal(mismatch.response.status, 409)
  assert.equal(mismatch.claims.length, 0)

  const rejected = await run({ registration: { data: null, error: { code: '23514' } } })
  assert.deepEqual(rejected.calls.map(([name]) => name), [
    'get_guest_upload_context', 'register_guest_staged_file',
  ])
  assert.deepEqual(rejected.claims[0], [credentials, submission, validPath, false])

  const registrationWon = await run({
    registration: { data: null, error: { code: '23505' } },
    cleanup: 'registered',
  })
  assert.equal(registrationWon.response.status, 200)
  assert.equal(registrationWon.claims.length, 1)
  assert.match((await registrationWon.response.json()).message, /File added/)

  const retryable = await run({
    registration: { data: null, error: { code: '23514' } },
    cleanup: 'retryable',
  })
  assert.equal(retryable.response.status, 503)

  const success = await run()
  assert.equal(success.response.status, 200)
  assert.equal(success.claims.length, 0)
  assert.equal(success.processed[0][1], submission)

  const route = read('app/guest/api/uploads/register/route.ts')
  assert.match(route, /cleanupGuestStagedUpload/)
  assert.doesNotMatch(route, /\.remove\(/)
  assert.doesNotMatch(route, /postFailure/)
})
test('canonical preview uses the Guest boundary and shared DOCX warning, not Registered auth', () => {
  const source = read('app/guest/canonical-preview.tsx')
  assert.match(source, /sourceUrl=\{`\/guest\/api\/files\/\$\{file\.id\}\/canonical`\}/)
  assert.match(source, /DOCX_CANONICAL_WARNING/)
  assert.doesNotMatch(source, /getSecurePdfViewerContext|CanonicalPdfPreview|requireRegisteredCustomer/)
  assert.match(read('app/guest/order/draft/[submissionId]/review/page.tsx'), /GuestCanonicalPreview files=\{files\}/)
})
test('cleanup parser accepts only the shared private deterministic preview identity', () => {
  const { parseClaim } = load('lib/guest/abandoned-resource-cleanup.ts', {
    '../supabase/admin': { createAdminClient: () => { throw new Error('Parsing must not access Supabase') } },
    '../files/draft-object-identity': load('lib/files/draft-object-identity.ts'),
    '../files/draft-write-safety': { retainDraftFileForUnresolvedWrites: () => { throw new Error('Parsing cannot authorize cleanup') } },
  }, '\nexport { parseClaim }\n')
  const claim = { file_id: fileId, cleanup_claim_id: '00000000-0000-4000-8000-000000000401', guest_session_id: credentials.sessionId, submission_id: submission, file_sequence: 1, original_bucket: 'order-files', original_object_path: `walk-in/${credentials.sessionId}/${submission}/1`, preview_bucket: 'order-files', preview_object_path: `validation-previews/registered/${submission}/${fileId}.pdf` }
  assert.ok(parseClaim(claim))
  assert.equal(parseClaim({ ...claim, preview_bucket: 'order-previews' }), null)
  assert.equal(parseClaim({ ...claim, preview_object_path: 'validation-previews/wrong.pdf' }), null)
  assert.equal(parseClaim({ ...claim, original_object_path: 'registered/private.pdf' }), null)
  const attemptId = '00000000-0000-4000-8000-000000000501'
  assert.ok(parseClaim({ ...claim, original_object_path: `${claim.original_object_path}/${attemptId}`,
    preview_object_path: `validation-previews/registered/${submission}/${fileId}/${attemptId}.pdf` }))
  assert.equal(parseClaim({ ...claim, original_object_path: `${claim.original_object_path}/${attemptId}/extra` }), null)
  assert.equal(parseClaim({ ...claim, preview_object_path: `validation-previews/registered/${fileId}/${submission}.pdf` }), null)
  assert.equal(parseClaim({ ...claim, original_object_path: `walk-in/${fileId}/${submission}/1` }), null)
  assert.equal(parseClaim({ ...claim, preview_bucket: null }), null)
})
test('payment refresh is bounded and cannot self-confirm payment', () => {
  const source = read('app/guest/order/draft/[submissionId]/payment/payment-refresh.tsx')
  assert.match(source, /> 40/)
  assert.match(source, /router\.refresh\(\)/)
  assert.doesNotMatch(source, /selectGuestPayment|rpc\(|fetch\(/)
})
test('payment selection records only the authoritative DB order UUID as recovery discovery input', () => {
  const source = read('app/guest/order/draft/[submissionId]/payment/actions.ts')
  const selected = source.indexOf("rpc('select_guest_payment'")
  const validated = source.indexOf("typeof data.order_id === 'string'")
  const anchored = source.indexOf('await setGuestOrderAnchor(orderId)')
  assert.ok(selected >= 0 && validated > selected && anchored > validated)
  assert.doesNotMatch(source, /localStorage|sessionStorage/)
})
test('application regression is independent of obsolete historical Guest SQL', () => {
  const recovery = read('lib/guest/anchored-order-recovery.ts')
  const cleanup = read('lib/guest/abandoned-resource-cleanup.ts')
  assert.doesNotMatch(recovery, /get_guest_anchored_order_recovery/)
  assert.match(cleanup, /claim_guest_abandoned_file_cleanup/)
  assert.match(cleanup, /release_guest_abandoned_file_cleanup/)
  assert.match(cleanup, /finalize_guest_abandoned_file_cleanup/)
})
