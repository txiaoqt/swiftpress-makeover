import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import {jsx,jsxs} from 'react/jsx-runtime'

test('validated files auto-admit once and remount reads queued state without re-admission',async()=>{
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
  const deps={'react':{useState,useRef,useEffect:callback=>effects.push(callback),startTransition:task=>task(),useId:()=>{cursor++;return 'test-id'}},'react/jsx-runtime':{jsx,jsxs},'next/link':{default:noop},'next/navigation':{useRouter:()=>({push:noop})},
    '../../lib/order/use-document-preferences':{useDocumentPreferences:()=>({ready:true,preferences:{},stage:noop,clear:noop})},
    '../../lib/order/use-analysis-dispatch-recovery':{useAnalysisDispatchRecovery:(id,pending,cycle)=>cycles.push({id,pending,cycle})},
    '../order/order-processing-status':{OrderProcessingStatus:noop},'../order/unified-order-section':{UnifiedOrderSection:noop},'../order/unified-order-workflow':{UnifiedPendingPreferences:noop},'../../lib/order/unified-order-state':{unifiedFileSetKey:files=>JSON.stringify(files.map(file=>file.id))},'../../lib/order/registered-customer-book-binding-cost':{formatPhp:value=>String(value)},
    './manual-file-intake':{ManualFileIntake:Intake},'./manual-configuration-form':{ManualConfigurationForm:noop},'./manual-configuration-review':{ManualConfigurationReview:noop},'./manual-locked-configuration-review':{ManualLockedConfigurationReview:noop},'./manual-payment-confirmation':{ManualCostSummary:noop,ManualPaymentConfirmation:noop},
    '../../lib/staff/manual-contract':contract,'../../lib/staff/manual-workflow':workflow,
    '../../app/staff/orders/create-manual/operational-actions':{requestManualAnalysisAction:async()=>{requests++;return {ok:true,value:{files:[queued],notice:null}}},recoverManualAnalysisAction:noop}}
  const loaded={exports:{}}
  new Function('exports','require','module',ts.transpileModule(readFileSync(new URL('./manual-operational-workspace.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText)(loaded.exports,key=>deps[key],loaded)
  const props={draft:{id:'00000000-0000-4000-8000-000000000101',serviceCode:'book_binding',configurationLockedAt:null},files:[file],initialCost:null,initialReview:null}
  const render=()=>{cursor=0;return loaded.exports.ManualOperationalWorkspace(props)}
  render();assert.deepEqual(cycles.at(-1),{id:props.draft.id,pending:false,cycle:0})
  effects[0]();await Promise.resolve();await Promise.resolve();await Promise.resolve()
  assert.equal(requests,1)
  effects=[];render();assert.equal(cycles.at(-1).cycle,1);assert.equal(cycles.at(-1).pending,true)
  effects[0]();assert.equal(requests,1)
  slots=[];props.files=[queued];effects=[];render();effects[0]();assert.equal(requests,1)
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
