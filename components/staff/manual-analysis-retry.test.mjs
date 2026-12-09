import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import {jsx,jsxs} from 'react/jsx-runtime'

test('validated files auto-admit once; retained completed results and unmounted replies cannot interfere',async()=>{
  let slots=[],cursor=0,cycles=[],requests=0,effects=[]
  const storage=new Map(),sessionStorage={getItem:key=>storage.get(key)??null,setItem:(key,value)=>storage.set(key,value),removeItem:key=>storage.delete(key)}
  const previousWindow=globalThis.window;globalThis.window={sessionStorage}
  try {
  const useState=initial=>{const n=cursor++;if(!(n in slots))slots[n]=initial;return [slots[n],value=>{slots[n]=typeof value==='function'?value(slots[n]):value}]}
  const useRef=initial=>{const n=cursor++;return slots[n]??(slots[n]={current:initial})}
  const file={id:'00000000-0000-4000-8000-000000000102',name:'test.pdf',validationStatus:'valid',analysisStatus:null,totalPages:null,message:null}
  const queued={...file,analysisStatus:'queued'}
  const contract={manualUuid:/^[0-9a-f-]{36}$/}
  const workflow={manualAnalysisComplete:files=>files.every(f=>f.analysisStatus==='completed'),manualFilesValidated:files=>files.length>0&&files.every(f=>f.validationStatus==='valid'),manualFileStateKey:files=>JSON.stringify(files),manualWorkflowSteps:()=>['upload','payment'].map(id=>({id,label:id}))}
  const Intake=()=>null,noop=()=>null
  const deps={'react':{useState,useRef,useLayoutEffect:callback=>callback(),useEffect:callback=>effects.push(callback),startTransition:task=>task(),useId:()=>{cursor++;return 'test-id'}},'react/jsx-runtime':{jsx,jsxs},'next/link':{default:noop},'next/navigation':{useRouter:()=>({push:noop})},
    '../../lib/order/use-document-preferences':{useDocumentPreferences:()=>({ready:true,preferences:{},stage:noop,clear:noop})},
    '../../lib/order/use-analysis-dispatch-recovery':{useAnalysisDispatchRecovery:(id,pending,cycle)=>cycles.push({id,pending,cycle})},
    '../order/document-quote-completion':{DocumentQuoteCompletion:noop},'../order/order-processing-status':{OrderProcessingStatus:noop},'../order/unified-order-section':{UnifiedOrderSection:noop},'../order/pending-document-preferences':{PendingDocumentPreferences:noop},'../order/unified-order-workflow':{UnifiedPendingPreferences:noop},'../../lib/order/unified-order-state':{unifiedFileSetKey:files=>JSON.stringify(files.map(file=>file.id))},'../../lib/order/registered-customer-book-binding-cost':{formatPhp:value=>String(value)},
    './manual-file-intake':{ManualFileIntake:Intake},'./manual-configuration-form':{ManualConfigurationForm:noop},'./manual-configuration-review':{ManualConfigurationReview:noop},'./manual-locked-configuration-review':{ManualLockedConfigurationReview:noop},'./manual-payment-confirmation':{ManualCostSummary:noop,ManualPaymentConfirmation:noop},
    '../../lib/staff/manual-contract':contract,'../../lib/staff/manual-workflow':workflow,
    '../../app/staff/orders/create-manual/operational-actions':{requestManualAnalysisAction:async()=>{requests++;return {ok:true,value:{files:[queued],notice:null}}},recoverManualAnalysisAction:noop}}
  const loaded={exports:{}}
  new Function('exports','require','module',ts.transpileModule(readFileSync(new URL('./manual-operational-workspace.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText)(loaded.exports,key=>deps[key],loaded)
  const props={draft:{id:'00000000-0000-4000-8000-000000000101',initiatingBranchAdminId:'00000000-0000-4000-8000-000000000103',serviceCode:'book_binding',configurationLockedAt:null},files:[file],initialCost:null,initialReview:null}
  const render=()=>{cursor=0;return loaded.exports.ManualOperationalWorkspace(props)}
  render();assert.deepEqual(cycles.at(-1),{id:props.draft.id,pending:true,cycle:0})
  effects[0]();await Promise.resolve();await Promise.resolve();await Promise.resolve()
  assert.equal(requests,1)
  effects=[];render();assert.equal(cycles.at(-1).cycle,1);assert.equal(cycles.at(-1).pending,true)
  effects[0]();assert.equal(requests,1)
  slots=[];props.files=[queued];effects=[];render();effects[0]();assert.equal(requests,1)
  const actionDeps=deps['../../app/staff/orders/create-manual/operational-actions']
  const key=`swiftpress:manual-analysis-pending:${props.draft.initiatingBranchAdminId}:${props.draft.id}:${file.id}`
  const completed={...file,analysisStatus:'completed',totalPages:1}
  let reads=0
  actionDeps.readManualFilesAction=async()=>{reads++;return {ok:true,value:[completed]}}
  slots=[];props.files=[file];effects=[];storage.set(key,file.id)
  render();effects[0]();await new Promise(resolve=>setImmediate(resolve));effects=[];render()
  assert.equal(reads,1,'an uncertain remount reads current protected status before admission')
  assert.equal(requests,1,'a completed saved result never causes re-admission')
  assert.equal(storage.has(key),false)
  assert.equal(cycles.at(-1).pending,false)
  let finish
  actionDeps.requestManualAnalysisAction=()=>{requests++;return new Promise(resolve=>{finish=resolve})}
  slots=[];effects=[];render();const cleanup=effects[0]()
  cleanup()
  const oldState=JSON.stringify(slots)
  finish({ok:true,value:{files:[queued],notice:null}})
  await new Promise(resolve=>setImmediate(resolve))
  assert.equal(JSON.stringify(slots),oldState,'unmounted automatic requests cannot update the current workspace')
  const aKey=key
  props.draft={...props.draft,initiatingBranchAdminId:'00000000-0000-4000-8000-000000000104'}
  actionDeps.requestManualAnalysisAction=async()=>{requests++;return {ok:true,value:{files:[queued],notice:null}}}
  slots=[];effects=[];render();effects[0]();await new Promise(resolve=>setImmediate(resolve))
  assert.equal(reads,1,'another initiator cannot inherit the first account retained marker')
  assert.equal(storage.get(aKey),file.id,'settling another account cannot consume the first account marker')

  } finally {globalThis.window=previousWindow}
})

test('the editable quote is saved before payment and locks only on explicit Proceed to Payment',()=>{
  const code=readFileSync(new URL('./manual-operational-workspace.tsx',import.meta.url),'utf8')
  const save=code.slice(code.indexOf('async function saved('),code.indexOf('function proceedToPayment()'))
  const proceed=code.slice(code.indexOf('function proceedToPayment()'),code.indexOf('function readPayment()'))
  assert.match(save,/setCost\(value\)/)
  assert.doesNotMatch(save,/lockManualQuoteAction/)
  assert.match(proceed,/lockManualQuoteAction/)
  assert.match(code,/Itemized cost and payment next step/)
  assert.match(code,/Lock &amp; Proceed/)
})
