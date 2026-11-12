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
    '../../lib/order/use-analysis-dispatch-recovery':{useAnalysisDispatchRecovery:(id,pending,cycle)=>cycles.push({id,pending,cycle})},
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

test('one Proceed action locks only after authoritative cost and failed lock remains in Step 1',async()=>{
  let slots=[],cursor=0,effects=[],locks=0,reads=0,failLock=false,paymentReads=0
  const useState=initial=>{const n=cursor++;if(!(n in slots))slots[n]=initial;return [slots[n],value=>{slots[n]=typeof value==='function'?value(slots[n]):value}]}
  const useRef=initial=>{const n=cursor++;return slots[n]??(slots[n]={current:initial})}
  const file={id:'00000000-0000-4000-8000-000000000102',name:'test.pdf',validationStatus:'valid',analysisStatus:'completed',totalPages:2,message:null}
  const configuration={service_code:'bw_print',submission_id:'00000000-0000-4000-8000-000000000101'}
  const Form=()=>null,noop=()=>null
  const deps={'react':{useState,useRef,useEffect:callback=>effects.push(callback),startTransition:task=>task(),useId:()=>{cursor++;return 'test-id'}},'react/jsx-runtime':{jsx,jsxs},'next/link':{default:noop},'next/navigation':{useRouter:()=>({push:noop})},
    '../../lib/order/use-analysis-dispatch-recovery':{useAnalysisDispatchRecovery:noop},
    './manual-file-intake':{ManualFileIntake:noop},'./manual-configuration-form':{ManualConfigurationForm:Form},'./manual-configuration-review':{ManualConfigurationReview:noop},'./manual-locked-configuration-review':{ManualLockedConfigurationReview:noop},'./manual-payment-confirmation':{ManualCostSummary:noop,ManualPaymentConfirmation:noop},
    '../../lib/staff/manual-contract':{manualUuid:/^[0-9a-f-]{36}$/},
    '../../lib/staff/manual-workflow':{manualAnalysisComplete:()=>true,manualFilesValidated:()=>true,manualFileStateKey:files=>JSON.stringify(files),manualWorkflowSteps:()=>['upload','payment'].map(id=>({id,label:id}))},
    '../../app/staff/orders/create-manual/operational-actions':{
      readManualConfigurationAction:async()=>{reads++;return {ok:true,value:{configuration,pages:[]}}},
      lockManualQuoteAction:async()=>{locks++;return failLock?{ok:false,message:'Quote changed'}:{ok:true,value:{locked:true,total:13,items:[]}}},
      readManualPaymentAction:async()=>{paymentReads++;return {ok:true,value:{state:'awaiting_payment',amount:'13.00'}}},
      readManualLockedConfigurationAction:async()=>({ok:true,value:null}),
    }}
  const loaded={exports:{}}
  new Function('exports','require','module',ts.transpileModule(readFileSync(new URL('./manual-operational-workspace.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText)(loaded.exports,key=>deps[key],loaded)
  const props={draft:{id:configuration.submission_id,serviceCode:'bw_print',configurationLockedAt:null},files:[file],initialCost:null,initialReview:null}
  const render=()=>{cursor=0;effects=[];return loaded.exports.ManualOperationalWorkspace(props)}
  const find=(node,predicate)=>{if(!node||typeof node!=='object')return null;if(predicate(node))return node;for(const child of [node.props?.children].flat(Infinity)){const found=find(child,predicate);if(found)return found}return null}
  render();effects[1]();await Promise.resolve();await Promise.resolve()
  let tree=render(),form=find(tree,node=>node.type===Form)
  assert.ok(form);assert.equal(reads,1);assert.equal(locks,0)
  await form.props.onSaved({locked:false,total:13,items:[]})
  assert.equal(locks,1)
  tree=render();assert.equal(find(tree,node=>node.type===Form),null)
  assert.equal(find(tree,node=>node.type==='button'&&node.props?.children==='Lock & Continue'),null)
  assert.equal(paymentReads,1)
  slots=[];failLock=true
  render();effects[1]();await Promise.resolve();await Promise.resolve()
  tree=render();form=find(tree,node=>node.type===Form);assert.ok(form)
  await assert.rejects(form.props.onSaved({locked:false,total:13,items:[]}),/Quote changed/)
  tree=render();assert.ok(find(tree,node=>node.type===Form));assert.equal(paymentReads,1)
})
