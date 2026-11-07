import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import {jsx,jsxs} from 'react/jsx-runtime'

test('two actual Manual Proceed actions advance the mounted workspace request cycle',async()=>{
  let slots=[],cursor=0,cycles=[],requests=0
  const useState=initial=>{const n=cursor++;if(!(n in slots))slots[n]=initial;return [slots[n],value=>{slots[n]=typeof value==='function'?value(slots[n]):value}]}
  const useRef=initial=>{const n=cursor++;return slots[n]??(slots[n]={current:initial})}
  const file={id:'00000000-0000-4000-8000-000000000102',name:'test.pdf',validationStatus:'valid',analysisStatus:null,totalPages:null,message:null}
  const queued={...file,analysisStatus:'queued'}
  const contract={manualUuid:/^[0-9a-f-]{36}$/}
  const workflow={manualAnalysisComplete:files=>files.every(f=>f.analysisStatus==='completed'),manualFilesValidated:files=>files.length>0&&files.every(f=>f.validationStatus==='valid'),manualFileStateKey:files=>JSON.stringify(files),manualWorkflowSteps:()=>['files','analysis','configuration','summary','payment'].map(id=>({id,label:id}))}
  const Intake=()=>null,noop=()=>null
  const deps={'react':{useState,useRef,useId:()=>{cursor++;return 'test-id'}},'react/jsx-runtime':{jsx,jsxs},'next/link':{default:noop},'next/navigation':{useRouter:()=>({push:noop})},
    '../../lib/order/use-analysis-dispatch-recovery':{useAnalysisDispatchRecovery:(id,pending,cycle)=>cycles.push({id,pending,cycle})},
    './manual-file-intake':{ManualFileIntake:Intake},'./manual-configuration-form':{ManualConfigurationForm:noop},'./manual-configuration-review':{ManualConfigurationReview:noop},'./manual-payment-confirmation':{ManualCostSummary:noop,ManualPaymentConfirmation:noop},
    '../../lib/staff/manual-contract':contract,'../../lib/staff/manual-workflow':workflow,
    '../../app/staff/orders/create-manual/operational-actions':{requestManualAnalysisAction:async()=>{requests++;return {ok:true,value:{files:[queued],notice:null}}},recoverManualAnalysisAction:noop}}
  const module={exports:{}}
  new Function('exports','require',ts.transpileModule(readFileSync(new URL('./manual-operational-workspace.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText)(module.exports,key=>deps[key])
  const props={draft:{id:'00000000-0000-4000-8000-000000000101',serviceCode:'book_binding',configurationLockedAt:null},files:[file],initialCost:null,initialReview:null}
  const render=()=>{cursor=0;return module.exports.ManualOperationalWorkspace(props)}
  function find(node,predicate){if(!node||typeof node!=='object')return; if(predicate(node))return node;for(const child of [node.props?.children].flat(Infinity)){const found=find(child,predicate);if(found)return found}}
  let tree=render();assert.deepEqual(cycles.at(-1),{id:props.draft.id,pending:false,cycle:0})
  find(tree,node=>node.type===Intake).props.onProceed();await Promise.resolve();await Promise.resolve();await Promise.resolve()
  tree=render();assert.equal(requests,1);assert.equal(cycles.at(-1).cycle,1);assert.equal(cycles.at(-1).pending,true)
  find(tree,node=>node.type==='button'&&node.props.children==='Back').props.onClick()
  tree=render();find(tree,node=>node.type===Intake).props.onProceed();await Promise.resolve();await Promise.resolve();await Promise.resolve()
  render();assert.equal(requests,2);assert.equal(cycles.at(-1).cycle,2)
})
