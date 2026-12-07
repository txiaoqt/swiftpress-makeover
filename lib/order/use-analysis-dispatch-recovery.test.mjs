import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import * as jsxRuntime from 'react/jsx-runtime'
import { resolve } from 'node:path'
import { fixture, fixtureLoader, root } from '../../components/order/unified-order-fixtures.mjs'

const runtimeSource = file => readFileSync(process.env.SRPC_RECOVERY_FROZEN && [
  'lib/order/use-analysis-dispatch-recovery.ts',
  'app/order/draft/[submissionId]/analysis-actions.ts',
  'app/order/draft/[submissionId]/registered-customer-file-upload.tsx',
].includes(file) ? resolve(process.env.SRPC_RECOVERY_FROZEN, file) : resolve(root, file), 'utf8')

function executable(file, dependencies, window) {
  const module = { exports: {} }
  new Function('exports', 'require', 'module', 'window', ts.transpileModule(runtimeSource(file), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX, esModuleInterop: true },
  }).outputText)(module.exports, dependencies, module, window)
  return module.exports
}

function harness() {
  let slots=[],cursor=0,pendingEffects=[],timers=new Map(),serial=0,calls=[]
  const react={...React,startTransition:callback=>callback(),useCallback:(callback,deps)=>{const n=cursor++,old=slots[n];if(!old||deps.some((x,i)=>x!==old.deps[i]))slots[n]={deps,callback};return slots[n].callback},useState:initial=>{const n=cursor++;if(!(n in slots))slots[n]={value:typeof initial==='function'?initial():initial};return [slots[n].value,value=>{slots[n].value=typeof value==='function'?value(slots[n].value):value}]},useRef:initial=>{const n=cursor++;return slots[n]??(slots[n]={current:initial})},
    useEffect:(callback,deps)=>{const n=cursor++,old=slots[n];if(!old||deps.some((x,i)=>x!==old.deps[i]))pendingEffects.push(()=>{old?.cleanup?.();slots[n]={deps,cleanup:callback()}})}}
  const window={setTimeout:(callback,delay)=>{const id=++serial;timers.set(id,{callback,delay});return id},clearTimeout:id=>timers.delete(id)}
  const load=(name,deps)=>{const module={exports:{}};new Function('exports','require','window',ts.transpileModule(readFileSync(new URL(name,import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(module.exports,key=>deps[key],window);return module.exports}
  const scheduler=load('./analysis-dispatch-recovery.ts',{})
  const hook=executable('lib/order/use-analysis-dispatch-recovery.ts',key=>({'react':react,'./analysis-dispatch-recovery':scheduler})[key],window).useAnalysisDispatchRecovery
  let outcome,admissions=0
  const recover=async(id,queuedOnly,reconcileCompleted)=>{calls.push({id,queuedOnly,reconcileCompleted});return outcome}
  const onAdmitted=()=>{admissions++}
  return {react,window,hook,calls,timers,setOutcome:value=>{outcome=value},admissions:()=>admissions,renderComponent:callback=>{cursor=0;const tree=callback();pendingEffects.splice(0).forEach(run=>run());return tree},render:(pending,cycle,fileSet='',enabled=true,reconciliation)=>{cursor=0;const exhausted=hook('submission-a',pending,cycle,recover,onAdmitted,fileSet,enabled,reconciliation);pendingEffects.splice(0).forEach(run=>run());return exhausted},
    fire:async()=>{const entries=[...timers.entries()];timers.clear();for(const [,entry] of entries){entry.callback()}await new Promise(resolve=>setImmediate(resolve))},
    unmount:()=>{slots.forEach(slot=>slot?.cleanup?.());slots=[]}}
}

test('active request checks queued delivery and expired processing with a finite budget',async()=>{
  const h=harness();h.render(false,0);await new Promise(resolve=>setImmediate(resolve))
  assert.equal(h.calls.length,1);assert.equal(h.timers.size,0)
  h.render(true,1)
  for(const delay of [30000,120000,150000,150000]){
    assert.equal(h.timers.size,1);assert.equal([...h.timers.values()][0].delay,delay);await h.fire()
  }
  assert.deepEqual(h.calls.slice(1).map(x=>x.queuedOnly),[true,false,false,false])
  assert.equal(h.render(true,1),true);assert.equal(h.timers.size,0)
  assert.equal(h.render(false,1),false)
  assert.equal(h.render(true,2),false);assert.equal(h.timers.size,1);h.render(false,2);assert.equal(h.timers.size,0)
  h.render(true,3);h.unmount();assert.equal(h.timers.size,0)
})

test('Registered Colored A obsolete / B independently completed recovers uncertain reconciliation after every status completes', async () => {
  const h = harness(), data = fixture('colored_print'), storage = new Map()
  const window = { ...h.window, requestAnimationFrame: callback => callback(), sessionStorage: { getItem: key => storage.get(key) ?? null, setItem: (key, value) => storage.set(key, value), removeItem: key => storage.delete(key) } }
  const a = data.context.files[0].id, b = '00000000-0000-4000-8000-000000000099'
  data.context.files.push({ ...data.context.files[0], id: b, file_sequence: 2, original_file_name: 'synthetic-b.pdf' })
  data.context.file_count = 2
  const completed = () => ({ status: 'completed', total_pages: 1, pages: [] })
  const payload = { submission_id: data.context.submission_id, service_code: 'colored_print', files: data.context.files.map((file, i) => ({
    file_id: file.id, file_sequence: i + 1, original_file_name: file.original_file_name, validation_status: 'valid', analysis: i === 0 ? completed() : null,
  })) }
  let stale = true, failReconciliation = true, reconciliationCalls = 0, admissions = 0, refreshes = 0, observer
  const dispatched = [], calls = []
  const supabase = { rpc: async name => {
    calls.push(name)
    if (name === 'get_registered_customer_upload_context') return { data: data.context, error: null }
    if (name === 'get_registered_customer_file_analysis_results') return { data: structuredClone(payload), error: null }
    if (name === 'requeue_registered_customer_stale_colored_analyses') {
      reconciliationCalls++
      if (failReconciliation) return { data: null, error: { code: '57014' } }
      if (!stale) return { data: 0, error: null }
      stale = false
      payload.files[0].analysis = { status: 'queued', total_pages: null, pages: [] }
      return { data: 1, error: null }
    }
    throw new Error(`Unexpected RPC ${name}`)
  } }
  const parser = executable('lib/order/registered-customer-analysis-results.ts', () => { throw new Error('Unexpected parser dependency') }, window)
  const actions = executable('app/order/draft/[submissionId]/analysis-actions.ts', name => {
    if (name.endsWith('/registered-customer')) return { requireRegisteredCustomer: async () => ({ supabase }) }
    if (name.endsWith('/registered-customer-analyzer-client')) return {
      checkRegisteredCustomerAnalyzerReadiness: async () => 'ready', analyzeRegisteredCustomerFile: async id => { dispatched.push(id); return { available: true } },
    }
    if (name.endsWith('/analysis-admission')) return { admitAnalysisFiles: async (_role, ids) => {
      admissions += ids.length
      for (const id of ids) payload.files.find(file => file.file_id === id).analysis = { status: 'queued', total_pages: null, pages: [] }
      return true
    } }
    if (name.endsWith('/read-recovery')) return { readWithRecovery: async (_name, read) => read() }
    if (name.endsWith('/registered-customer-analysis-results')) return parser
    if (name.endsWith('/registered-customer-submission')) return { normalizeRegisteredCustomerSubmissionId: id => id === payload.submission_id ? id : null }
    if (name.endsWith('/registered-customer-upload-context')) return { parseRegisteredCustomerUploadContext: value => value }
    throw new Error(`Unexpected action dependency ${name}`)
  }, window)
  const dependencies = fixtureLoader(data)
  const Component = executable('app/order/draft/[submissionId]/registered-customer-file-upload.tsx', name => {
    if (name === 'react') return h.react
    if (name === 'react/jsx-runtime') return jsxRuntime
    if (name === 'next/navigation') return { useRouter: () => router }
    if (name.endsWith('/use-analysis-dispatch-recovery')) return { useAnalysisDispatchRecovery: h.hook }
    if (name.endsWith('/registered-draft-participation')) return { useRegisteredDraftLifecycle() {}, useRegisteredDraftWriteTracking: () => false, useRegisteredDraftExclusiveWrites: () => false }
    if (name.endsWith('/registered-customer-analysis-status')) return { observeRegisteredCustomerAnalysis: options => { observer = options.onStatus; return () => {} }, parseRegisteredCustomerAnalysisStatus: value => value }
    if (name.endsWith('/registered-customer-analysis-cycle')) return executable('lib/order/registered-customer-analysis-cycle.ts', () => { throw new Error('Unexpected cycle dependency') }, window)
    if (name.endsWith('/supabase/client')) return { createClient: () => supabase }
    if (name === './analysis-actions') return actions
    if (name.endsWith('-actions')) return {}
    return dependencies.load(resolve(root, 'app/order/draft/[submissionId]', name))
  }, window).RegisteredCustomerFileUpload
  const router = { refresh: () => { refreshes++ }, push() {}, replace() {} }
  let initialState = 'idle'
  const render = () => h.renderComponent(() => Component({ context: data.context, unified: true, initialAnalysisState: initialState, analysisFiles: [], cardHeader: null, cardFooter: null, cancelAction: null }))
  const flush = () => new Promise(resolve => setImmediate(resolve))
  const projection = () => ({ submission_id: payload.submission_id, files: payload.files.map(file => ({ file_id: file.file_id, analysis: file.analysis && { status: file.analysis.status } })) })
  render(); observer(projection()); await flush(); render(); await flush()
  assert.equal(admissions, 1, 'B is durably admitted before stale reconciliation times out')
  assert.equal(reconciliationCalls, 1)
  assert.deepEqual(dispatched, [])
  payload.files[1].analysis = completed() // Authorized independent worker completes the admitted sibling.
  observer(projection()); render(); await flush()
  assert.equal(h.timers.size, 1, 'automatic reconciliation remains scheduled when every analysis status is completed')
  h.unmount(); initialState = 'completed'
  render(); await flush(); render(); await flush()
  observer(projection()); render(); await flush()
  assert.equal(h.timers.size, 1, 'the outstanding attempt survives a full remount without scanning ordinary completed orders')
  assert.equal(reconciliationCalls, 1, 'restoring the marker does not add a new immediate reconciliation request')
  failReconciliation = false
  await h.fire(); render(); await flush()
  assert.equal(reconciliationCalls, 2, 'one bounded retry reconciles A')
  assert.equal(admissions, 1, 'queued-only recovery does not admit any extra identity')
  assert.deepEqual(dispatched, [a], 'only the newly requeued stale A is dispatched; completed B is untouched')
  assert.equal(payload.files[1].analysis.status, 'completed')
  payload.files[0].analysis = completed()
  observer(projection()); render(); await flush()
  assert.equal(h.timers.size, 0, 'settled ordinary completed work schedules no further check')
  assert.equal(storage.size, 0, 'the existing attempt marker is consumed only after successful reconciliation')
  assert.equal(calls.filter(name => name === 'requeue_registered_customer_stale_colored_analyses').length, 2)
  assert.ok(refreshes > 0)
  h.unmount()
})

test('outstanding reconciliation shares the finite budget and does not refresh on an unchanged acknowledgement', async () => {
  const h = harness(), updates = []
  const reconciliation = { pending: true, onResult: pending => updates.push(pending) }
  h.setOutcome({ reconciliationPending: true })
  h.render(false, 0, 'completed-a-b', true, reconciliation)
  await new Promise(resolve => setImmediate(resolve))
  for (let i = 0; i < 4; i++) await h.fire()
  assert.equal(h.calls.length, 5, 'one return-time check plus the existing four scheduled attempts')
  assert.ok(h.calls.every(call => call.reconcileCompleted === true))
  assert.equal(h.render(false, 0, 'completed-a-b', true, reconciliation), true)
  assert.equal(h.timers.size, 0)
  assert.equal(h.admissions(), 0)
  h.setOutcome({ reconciliationPending: false, changed: false })
  h.render(false, 1, 'completed-a-b', true, reconciliation)
  await h.fire()
  assert.equal(updates.at(-1), false)
  assert.equal(h.admissions(), 0, 'a zero-requeue acknowledgement does not amplify refresh requests')
  h.render(false, 1, 'completed-a-b', true, { ...reconciliation, pending: false })
  assert.equal(h.timers.size, 0)
  h.unmount()
})

test('a response from a replaced file set cannot arm reconciliation for the new file set', async () => {
  const h = harness(), updates = []
  let resolveOld
  h.setOutcome(new Promise(resolve => { resolveOld = resolve }))
  h.render(false, 0, 'old-file', true, { pending: false, onResult: value => updates.push(value) })
  await new Promise(resolve => setImmediate(resolve))
  h.render(false, 0, 'replacement', true, { pending: false, onResult: value => updates.push(value) })
  resolveOld({ reconciliationPending: true })
  await new Promise(resolve => setImmediate(resolve))
  assert.deepEqual(updates, [])
  assert.equal(h.timers.size, 0)
  h.unmount()
})

test('interrupted admission uses a finite budget, refreshes only on admitted state, and scopes budget by file identity',async()=>{
  const h=harness();h.render(true,0,'old-file');await new Promise(resolve=>setImmediate(resolve))
  assert.equal(h.calls[0].queuedOnly,true)
  await h.fire();assert.equal(h.admissions(),0)
  h.setOutcome(true);await h.fire();assert.equal(h.admissions(),1)
  assert.equal(h.calls.at(-1).queuedOnly,false)
  await h.fire();await h.fire();assert.equal(h.render(true,0,'old-file'),true)
  assert.equal(h.timers.size,0)
  assert.equal(h.render(true,0,'replacement-file'),false)
  assert.equal(h.timers.size,1)
  h.unmount();assert.equal(h.timers.size,0)
})

test('services outside AFA perform zero recovery calls and schedule zero timers',async()=>{
  const h=harness();h.render(false,0,'photo-file',false);await new Promise(resolve=>setImmediate(resolve))
  assert.equal(h.calls.length,0);assert.equal(h.timers.size,0)
  h.render(true,0,'document-file',true);await new Promise(resolve=>setImmediate(resolve))
  assert.equal(h.calls.length,1);assert.equal(h.timers.size,1)
  h.render(true,0,'document-file',false)
  assert.equal(h.timers.size,0)
})
