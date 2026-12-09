import assert from 'node:assert/strict'
import test from 'node:test'
import {fixtureLoader,fixture,renderDraft,id} from '../../components/order/unified-order-fixtures.mjs'
const {load}=fixtureLoader(fixture())
const api=load('lib/order/pending-document-preferences.ts')
const availability=['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'].map(code=>({code,is_active:true,quantity_available:10,status:'available'}))
function contract(service){return {submission_id:id(1),branch_id:id(3),service_code:service,revision:'a'.repeat(32),preferences:api.preferenceSelection(service,{paperSize:'a4',copies:'2'}),finishing_availability:service==='book_binding'?null:availability}}
for(const service of ['bw_print','colored_print','book_binding']){
 test(`${service}: strict saved preference identity and canonical values`,()=>{
  const row=contract(service),parse=r=>api.parsePendingDocumentPreferences(r,id(1),service,id(3))
  assert.deepEqual(parse(row),row)
  for(const bad of [{...row,branch_id:id(9)},{...row,submission_id:id(8)},{...row,revision:'x'},{...row,unexpected:true},{...row,preferences:{...row.preferences,extra:'untrusted'}},{...row,preferences:{...row.preferences,copies:'-2'}},{...row,finishing_availability:service==='book_binding'?[]:null}])assert.equal(parse(bad),null)
  assert.equal(api.validPreferenceSelection(service,row.preferences),true)
  assert.equal(api.validPreferenceSelection(service,{...row.preferences,copies:''}),false)
  assert.equal(api.validPreferenceSelection(service,{...row.preferences,paperSize:undefined}),false)
 })
 for(const role of ['registered','guest'])for(const state of ['empty','pending'])test(`${role} ${service}: pending Save is rendered with the installed contract and no quote`,async()=>{
  const data=fixture(service);data.context.files=state==='empty'?[]:data.context.files.map(f=>({...f,validation_status:'pending'}));data.context.file_count=data.context.files.length
  const {html,calls}=await renderDraft(role,data,{pendingPreferences:{data:contract(service),error:null}})
  assert.match(html,/>Save<\/button>/)
  assert.doesNotMatch(html,/Synthetic authoritative line/)
  assert.equal(calls.filter(n=>n===role+'_document_preferences').length,1)
  assert.equal(calls.filter(n=>n.endsWith('_document_finishing_options')).length,0)
  assert.ok(!calls.some(n=>/^(set_|calculate_|lock_)/.test(n)||n.endsWith('_cost_preview')))
 })
}
test('only missing-function codes permit application-first fallback',async()=>{
 const read=api.readPendingDocumentPreferences
 for(const code of ['PGRST202','42883'])assert.equal(await read({rpc:async()=>({data:null,error:{code}})},'fixture',{},id(1),'bw_print',id(3)),null)
 for(const result of [{data:null,error:{code:'42501'}},{data:null,error:{code:'55000'}},{data:{...contract('bw_print'),branch_id:id(7)},error:null}])await assert.rejects(read({rpc:async()=>result},'fixture',{},id(1),'bw_print',id(3)))
})
test('irrelevant finishing quantity does not re-enable Save for None or Staple',()=>{
 for(const finishingCode of ['none','staple'])assert.equal(api.preferenceSelectionKey('bw_print',{paperSize:'a4',copies:'2',finishingCode,finishingQuantity:'1'}),api.preferenceSelectionKey('bw_print',{paperSize:'a4',copies:'2',finishingCode,finishingQuantity:'9'}))
 assert.notEqual(api.preferenceSelectionKey('bw_print',{finishingCode:'folder_long',finishingQuantity:'1'}),api.preferenceSelectionKey('bw_print',{finishingCode:'folder_long',finishingQuantity:'2'}))
})
for(const actor of ['registered','guest','manual'])test(`${actor}: actual save action acknowledges only the submitted selection`,async()=>{
 const row=contract('bw_print')
 const {load}=fixtureLoader(fixture(),{pendingPreferences:{data:row,error:null}})
 const save=load('app/order/document-preferences-actions.ts').savePendingDocumentPreferences
 assert.equal((await save(actor,id(1),'bw_print',id(3),row.revision,row.preferences)).ok,true)
 assert.equal((await save(actor,id(1),'bw_print',id(3),row.revision,{...row.preferences,copies:'3'})).ok,false)
 assert.equal((await save(actor,id(1),'bw_print',id(9),row.revision,row.preferences)).ok,false)
})
