import {readFileSync} from 'node:fs'
import ts from 'typescript'
import assert from 'node:assert/strict'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { fixture, fixtureLoader, renderDraft, id } from './unified-order-fixtures.mjs'

const availability = ['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'].map(code => ({code,is_active:true,quantity_available:10,status:'available'}))
for (const role of ['registered','guest']) for (const service of ['bw_print','colored_print']) for (const state of ['empty','pending']) {
  test(`${role} ${service}: finishing selectable with ${state} files, no early quote or save`,async()=>{
    const data=fixture(service)
    if(state==='empty') { data.context.files=[]; data.context.file_count=0; data.context.branch_locked=false }
    else data.context.files[0].validation_status='pending'
    const {html,calls}=await renderDraft(role,data)
    assert.match(html,/<option value="expanding_envelope">Expanding Envelope/)
    assert.doesNotMatch(html,/Options available after file check|value="lamination"|Synthetic authoritative line/)
    assert.equal(calls.filter(name=>name.endsWith('_document_finishing_options')).length,1)
    assert.ok(!calls.some(name=>/^(set_|calculate_|lock_)/.test(name)||name.endsWith('_cost_preview')))
  })
}
for (const service of ['bw_print','colored_print']) {
 test(`${service}: early finishing intent and quantity survive hydration/storage; other drafts remain isolated`,()=>{
  const {load}=fixtureLoader(fixture(service)),prefs=load('lib/order/document-preferences.ts')
  const values=new Map(),storage=()=>({getItem:key=>values.get(key)??null,setItem:(key,value)=>values.set(key,value),removeItem:key=>values.delete(key)})
  const scope={role:'registered',service,submissionId:id(1)}
  prefs.writeDocumentPreferences(scope,{finishingCode:'expanding_envelope_long',finishingQuantity:'3'},storage)
  assert.deepEqual(prefs.readDocumentPreferences(scope,storage),{finishingCode:'expanding_envelope_long',finishingQuantity:'3'})
  assert.deepEqual(prefs.readDocumentPreferences({...scope,submissionId:id(2)},storage),{})
  assert.deepEqual(prefs.normalizeDocumentPreferences(service,{finishingCode:'lamination',finishingQuantity:'-2'}),{finishingQuantity:''})
  assert.deepEqual(prefs.normalizeDocumentPreferences('book_binding',{finishingCode:'folder_long',finishingQuantity:'3'}),{})
 })
 test(`${service}: pending selector retains stock restrictions and stages changes`,()=>{
  const staged=[],workflow={preferences:{finishingCode:'folder_short',finishingQuantity:'2'},preferencesReady:true,stage:value=>staged.push(value),invalidate(){}}
  const {load}=fixtureLoader(fixture(service),{react:{...React,useContext:()=>workflow}})
  const element=load('components/order/unified-order-workflow.tsx').UnifiedPendingPreferences({service,finishingAvailability:availability})
  const find=node=>{if(!node||typeof node!=='object')return null;if(node.type?.name==='FinishingSelection')return node;for(const child of React.Children.toArray(node.props?.children)){const result=find(child);if(result)return result}return null}
  const selection=find(element)
  assert.equal(selection.props.value,'folder_short');assert.equal(selection.props.quantity,'2')
  selection.props.onChange('brown_envelope_long');selection.props.onQuantityChange('4')
  assert.deepEqual(staged,[{finishingCode:'brown_envelope_long'},{finishingQuantity:'4'}])
  const stock=availability.map(row=>({...row,quantity_available:0,status:'out_of_stock'}))
  const html=renderToStaticMarkup(React.createElement(load('components/order/unified-order-workflow.tsx').UnifiedPendingPreferences,{service,finishingAvailability:stock}))
  assert.match(html,/OUT OF STOCK/);assert.match(html,/<button[^>]+disabled/)
 })
 for(const role of ['registered','guest'])test(`${role} ${service}: validated form adopts the staged finishing instead of resetting it`,()=>{
  const data=fixture(service),workflow={preferences:{finishingCode:'brown_envelope_long',finishingQuantity:'4'},start(){},finish(){},saved(){},invalidate(){},stage(){}}
  const path=role==='registered'?'app/order/draft/[submissionId]/configuration/bw-print-configuration-form.tsx':`app/guest/order/draft/[submissionId]/configuration/${service==='bw_print'?'bw-print':'colored-print'}-form.tsx`
  const modules={}
  const {load}=fixtureLoader(data,{react:{...React,useContext:()=>workflow},reactFile:'unified-order-workflow.tsx',modules})
  const exports=load(path),Form=role==='registered'?exports.BwPrintConfigurationForm:service==='bw_print'?exports.GuestBwPrintForm:exports.GuestColoredPrintForm
  const html=renderToStaticMarkup(React.createElement(Form,{initialConfiguration:data.configuration,configuration:data.configuration,blankPageKeys:[],printablePageKeys:[]}))
  assert.match(html,/name="finishing_code" value="brown_envelope_long"/);assert.match(html,/name="folder_quantity"[^>]*value="4"/)
 })
}
test('finishing lookup accepts only the matching draft, branch, service and complete availability',async()=>{
 const {load}=fixtureLoader(fixture('bw_print')),read=load('lib/order/document-finishing-options.ts').readDocumentFinishingOptions
 const row={submission_id:id(1),branch_id:id(3),service_code:'bw_print',finishing_availability:availability}
 const run=result=>read({rpc:async()=>result},'fixture',{},id(1),'bw_print',id(3))
 assert.deepEqual(await run({data:row,error:null}),availability)
 for(const code of ['PGRST202','42883'])assert.equal(await run({data:null,error:{code}}),null)
 for(const data of [{...row,branch_id:id(8)},{...row,submission_id:id(9)},{...row,service_code:'colored_print'},{...row,finishing_availability:[]},null])await assert.rejects(run({data,error:null}))
 await assert.rejects(run({data:null,error:{code:'42501'}}))
})
test('missing early-read contract keeps the pending form safe during application-first deployment',async()=>{
 const data=fixture('bw_print');data.context.files=[];data.context.file_count=0;data.context.branch_locked=false
 const {html}=await renderDraft('registered',data,{rpc:name=>name.endsWith('_document_finishing_options')?{data:null,error:{code:'PGRST202'}}:undefined})
 assert.match(html,/Finishing options are temporarily unavailable/)
 assert.doesNotMatch(html,/value="folder"|Synthetic authoritative line/)
})

test('Manual early edits invalidate pending quotes; hydration and retained selections block automatic costing',()=>{
 const source=readFileSync(new URL('../staff/manual-operational-workspace.tsx',import.meta.url),'utf8')
 const ast=ts.createSourceFile('manual.tsx',source,ts.ScriptTarget.Latest,true,ts.ScriptKind.TSX)
 let stage,condition
 function visit(node){
  if(ts.isFunctionDeclaration(node)&&node.name?.text==='stagePreferences')stage=node.getText(ast)
  if(ts.isConditionalExpression(node)&&ts.isJsxSelfClosingElement(node.whenTrue)&&node.whenTrue.tagName.getText(ast)==='DocumentQuoteCompletion')condition=node.condition.getText(ast)
  ts.forEachChild(node,visit)
 }
 visit(ast);assert.ok(stage);assert.ok(condition)
 const code=ts.transpileModule(stage+';export {stagePreferences}',{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText
 const generation={current:7},edits=[],costs=[],staged=[],exports={}
 new Function('exports','preferenceGeneration','setConfigurationDirty','setCostRead','initialCost','stateKey','retained',code)(exports,generation,x=>edits.push(x),x=>costs.push(x),null,'files-A',{stage:x=>staged.push(x)})
 exports.stagePreferences({finishingCode:'folder_long',finishingQuantity:'3'})
 assert.equal(generation.current,8);assert.deepEqual(edits,[true]);assert.deepEqual(costs,[{source:null,value:null,fileKey:'files-A'}]);assert.equal(staged[0].finishingCode,'folder_long')
 const evaluate=new Function('retained','preferences',`const leaving=false,photo=false,analyzed=true,ready=true,config={configuration:{paper_size:'a4'}},locked=false,cost=null,configurationDirty=false,savedFileSet='A',fileSet='A';return Boolean(${condition})`)
 assert.equal(evaluate({ready:false},{}),false)
 assert.equal(evaluate({ready:true},{finishingCode:'folder_long'}),false)
 assert.equal(evaluate({ready:true},{}),true)
})
