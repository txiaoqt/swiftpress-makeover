import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import {spawnSync} from 'node:child_process'
import ts from 'typescript'
import {fixture,fixtureLoader,renderDraft,id} from './unified-order-fixtures.mjs'

const names={bw_print:'BwPrint',colored_print:'ColoredPrint',book_binding:'BookBinding'}
for(const role of ['registered','guest'])for(const service of Object.keys(names)) {
 test(`${role} ${service}: preferences save while analysis is processing, without treating other failures as success`,async()=>{
  for(const combined of role==='registered'?[true,false]:[false])for(const pending of [true,false]){
   const data=fixture(service,'processing'),{load,calls}=fixtureLoader(data,{rpc:name=>{
    if(name==='save_and_quote_customer_document'){
     if(!combined)return {data:null,error:{code:'PGRST202'}}
     return {data:{configuration:data.configuration,pending,quote:null,pricing_error:pending?null:'57014'},error:null}
    }
    return name.startsWith('set_')?{data:data.configuration,error:null}:name.startsWith('calculate_')?{data:null,error:{code:pending?'55000':'57014',message:pending?`SwiftPress ${service==='bw_print'?'B&W':service==='colored_print'?'Colored':'Book Binding'} analysis is incomplete`:'Temporary failure'}}:undefined}})
   const path=role==='registered'?'app/order/draft/[submissionId]/configuration/actions.ts':'app/guest/order/draft/[submissionId]/configuration/actions.ts'
   const actions=load(path)
   let result
   if(role==='registered')result=await actions[`saveRegisteredCustomer${names[service]}Configuration`](id(1),{paper_size:'a4',paper_stock:null,quantity:'2',book_title_line_count:'1',book_name_count:'1',finishing_code:'none',folder_quantity:null,lamination_targets:[]})
   else{const input=new FormData();for(const[k,v]of Object.entries({paper_size:'a4',paper_stock:'',quantity:'2',book_title_line_count:'1',book_name_count:'1',finishing_code:'none'}))input.set(k,v);result=await actions[`saveGuest${names[service]}ConfigurationInline`](id(1),input)}
   assert.equal(result.status,pending?(role==='registered'?'success':'accepted'):(role==='registered'&&service==='book_binding'?'unavailable':'error'))
   assert.equal(calls.filter(x=>x.startsWith('set_')).length,combined?0:1)
   assert.equal(calls.filter(x=>x==='save_and_quote_customer_document').length,role==='registered'?1:0)
  }
 })
 test(`${role} ${service}: pending analysis renders saved preferences, no Lamination, no amount and no payment`,async()=>{
  const data=fixture(service,'processing'),{html,calls}=await renderDraft(role,data)
  if(role==='registered'){
    assert.match(html,/Print Preferences/)
    assert.match(html,/Increase copies/)
    assert.doesNotMatch(html,/>Save<\/button>/)
  }else assert.match(html,/>Save<\/button>/)
  assert.doesNotMatch(html,/<option[^>]*value="lamination"|Pages to laminate|Printable pages for Lamination/)
  assert.doesNotMatch(html,/Synthetic authoritative line/)
  assert.ok(calls.some(x=>x.endsWith('_preferences')));assert.ok(!calls.some(x=>x.includes('_cost_')))
 })
}

test('recorded instants always display Philippine date/time with seconds independent of server/browser timezone',()=>{
 const source=readFileSync(new URL('../../lib/presentation/order-date.ts',import.meta.url),'utf8')
 const js=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText
 const code=js+`;console.log(exports.formatOrderDate('2026-12-01T19:00:43Z'));console.log(exports.formatOrderDate('2026-12-02T03:00:43'));`
 const outputs=['UTC','America/New_York','Asia/Manila'].map(TZ=>{const r=spawnSync(process.execPath,['-e',code],{encoding:'utf8',env:{...process.env,TZ}});assert.equal(r.status,0,r.stderr);return r.stdout})
 assert.equal(new Set(outputs).size,1);assert.match(outputs[0],/Dec 2, 2026/);assert.match(outputs[0],/3:00:43/);assert.match(outputs[0],/Not available/)
})

test('Manual protected draft parsing preserves actual creator name and accepts the prior read contract',async()=>{
 for(const name of ['Original staff',undefined,42]){
  const row={id:id(1),service_code:'book_binding',status:'draft',created_at:'2026-12-01T19:00:43Z',initiating_branch_admin_id:id(90),configuration_locked_at:null,...(name===undefined?{}:{initiating_staff_name:name})}
  const {load}=fixtureLoader(fixture(),{rpc:n=>n==='get_manual_order_submission'?{data:row,error:null}:undefined})
  const read=load('lib/staff/manual-drafts.ts').getManualDraft
  if(typeof name==='number')await assert.rejects(read(id(1)),/Invalid Manual draft contract/)
  else{const result=await read(id(1));assert.equal(result.draft.initiatingStaffName,name??null);assert.equal(result.draft.initiatingBranchAdminId,id(90))}
 }
})

for(const role of ['registered','guest']) {
 test(`${role}: missing additive preferences RPC falls back to the installed contract`,async()=>{
  const {html,calls}=await renderDraft(role,fixture(),{rpc:n=>n.endsWith('_preferences')?{data:null,error:{code:'PGRST202',message:'Function missing'}}:undefined})
  assert.match(html,/Paper Size/);assert.ok(calls.some(n=>n.endsWith('_configuration')))
 })
 test(`${role}: a newly admitted unvalidated file defers preferences without a page crash`,async()=>{
  const {html}=await renderDraft(role,fixture(),{rpc:n=>n.endsWith('_preferences')?{data:null,error:{code:'55000',message:'Validated document files are required'}}:undefined})
  assert.match(html,/Order Setup/);assert.doesNotMatch(html,/Synthetic authoritative line/)
 })
}

test('Guest legacy document configuration joins the canonical workspace after its protected submission read',async()=>{
 const data=fixture(),{load,calls}=fixtureLoader(data,{rpc:n=>n==='get_guest_submission'?{data:{service_code:'bw_print'},error:null}:undefined})
 await assert.rejects(load('app/guest/order/draft/[submissionId]/configuration/page.tsx').default({params:Promise.resolve({submissionId:id(1)})}),new RegExp('REDIRECT:/guest/order/draft/'+id(1)))
 assert.deepEqual(calls,['get_guest_submission'])
})

test('the actual Manual quote callback ignores results superseded by an edit or file replacement',async()=>{
 const source=readFileSync(new URL('../staff/manual-operational-workspace.tsx',import.meta.url),'utf8')
 const ast=ts.createSourceFile('workspace.tsx',source,ts.ScriptTarget.Latest,true,ts.ScriptKind.TSX)
 let expression
 function visit(node){if(ts.isJsxSelfClosingElement(node)&&node.tagName.getText(ast)==='DocumentQuoteCompletion'){expression=node.attributes.properties.find(p=>p.name?.getText(ast)==='complete').initializer.expression.getText(ast);return}ts.forEachChild(node,visit)}visit(ast);assert.ok(expression)
 const compiled=ts.transpileModule('const callback='+expression+'; export {callback}',{compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS}}).outputText
 for(const change of ['none','edit','file','denied']){
  let release,saves=0;const generation={current:0},files={current:'A'},exports={}
  const action=()=>new Promise(resolve=>{release=resolve})
  new Function('exports','preferenceGeneration','calculateManualCostAction','draft','currentFileSet','fileSet','saved',compiled)(exports,generation,action,{id:id(1)},files,'A',async()=>{saves++})
  const pending=exports.callback();if(change==='edit')generation.current++;if(change==='file')files.current='B'
  release({ok:change!=='denied',value:{locked:false,total:10,items:[]}})
  assert.equal(await pending,change==='none');assert.equal(saves,change==='none'?1:0)
 }
})
