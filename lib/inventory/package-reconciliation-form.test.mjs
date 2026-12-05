import assert from 'node:assert/strict'
import { readFileSync, mkdtempSync, existsSync, writeFileSync, mkdirSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve, dirname, relative } from 'node:path'
import { createRequire } from 'node:module'
import { createServer } from 'node:http'
import { spawn, execFileSync } from 'node:child_process'
import test from 'node:test'
import ts from 'typescript'

// Real installed React/ReactDOM and a real browser; only framework boundaries and
// the protected database transport are mocked. No hosted or local database is used.
const require = createRequire(import.meta.url)
function bundle(baseline = false) {
 const modules = new Map()
 const mocks = {
  '../../app/super-admin/staff/actions': `exports.createStaffAction=exports.activateExistingStaffAction=exports.deactivateStaffAction=async(_state,form)=>{window.staffCalls.push([...form.entries()]);return {status:'success',message:'Synthetic action recorded'}};exports.reconcileStaffOnboardingAction=async(_state,form)=>{window.staffCalls.push([...form.entries()]);return {status:'success',message:'Synthetic recovery',recoveryLink:'https://qa.example.invalid/private-synthetic'}};`,
  'next/font/google': 'exports.Inter=()=>({className:"synthetic-inter"})',
  'next/image': `module.exports={__esModule:true,default:({priority,...props})=>require('react').createElement('img',props)}`,
  './actions': 'exports.loginAction=async()=>{throw Error("No login mutation authorized")}',
  '../../lib/supabase/client': 'exports.createClient=()=>({auth:{signInWithOAuth:async()=>{window.oauthCalls=(window.oauthCalls||0)+1;return {error:null}}}})',
  '../../lib/supabase/config': 'exports.getSiteUrl=()=>location.origin',
  'node:crypto': 'exports.randomUUID=()=>crypto.randomUUID()',
  'next/cache': 'exports.revalidatePath=()=>{}',
  'next/navigation': 'exports.useRouter=()=>({push:()=>{}})',
  'next/link': "module.exports={__esModule:true,default:({children,...props})=>require('react').createElement('a',props,children)}",
  '../../../lib/auth/super-admin': 'exports.requireSuperAdmin=async()=>({supabase:{rpc:(...args)=>window.rpc(...args)}})',
  '../../../lib/super-admin/inventory-administration': 'exports.parseInventorySnapshot=value=>value',
  '../../app/super-admin/inventory/actions': 'exports.restockSuperAdminInventoryAction=exports.adjustSuperAdminInventoryAction=exports.updateSuperAdminInventoryThresholdAction=async()=>{throw Error("Unrelated mutation")}',
 }
 function add(id) {
  if(modules.has(id))return id
  modules.set(id,null)
  let source=id.startsWith('mock:')?mocks[id.slice(5)]:readFileSync(id,'utf8')
  if(baseline && ['components/inventory-on-hand.tsx','components/super-admin/inventory-administration.tsx','components/super-admin/package-reconciliation-form.tsx','components/super-admin/staff-management.tsx','app/staff/inventory/inventory-restock-card.tsx','lib/inventory/stock-presentation.ts','app/login/login-form.tsx'].includes(relative(process.cwd(),id).replaceAll('\\','/'))){const before=process.env.SWIFTPRESS_UI_BEFORE&&join(process.env.SWIFTPRESS_UI_BEFORE,relative(process.cwd(),id));source=before&&existsSync(before)?readFileSync(before,'utf8'):execFileSync('git',['show','HEAD:'+relative(process.cwd(),id).replaceAll('\\','/')],{encoding:'utf8'});}
  if(/\.tsx?$/.test(id))source=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
  if(id.endsWith('package-action.ts'))source+='\nconst actual=exports.reconcileInventoryPackagesAction;exports.reconcileInventoryPackagesAction=(state,form)=>{window.actionSubmissions.push([...form.entries()]);return actual(state,form)};'
  const deps={}
  for(const match of source.matchAll(/require\(["']([^"']+)["']\)/g)) {
   const name=match[1]
   let target
   if(name in mocks)target='mock:'+name
   else if(name.startsWith('@/'))target=resolve(name.slice(2)+'.tsx')
   else if(name.startsWith('.')) {
    const base=resolve(dirname(id),name)
    target=['', '.tsx','.ts','.js'].map(suffix=>base+suffix).find(existsSync)
    if(!target)throw Error('Cannot resolve '+name)
   } else target=require.resolve(name)
   deps[name]=add(target)
  }
  modules.set(id,{source,deps})
  return id
 }
 const entry=add(resolve('components/super-admin/inventory-administration.tsx'))
 const card=add(resolve('app/staff/inventory/inventory-restock-card.tsx'))
 const staff=add(resolve('components/super-admin/staff-management.tsx'))
 const login=add(resolve('app/login/login-form.tsx'))
 const react=add(require.resolve('react')),dom=add(require.resolve('react-dom/client'))
 return `const process={env:{NODE_ENV:'development'}};const modules={${[...modules].map(([id,{source,deps}])=>`${JSON.stringify(id)}:[function(module,exports,require){\n${source}\n},${JSON.stringify(deps)}]`).join(',')}};const cache={};function load(id){if(cache[id])return cache[id].exports;const m=cache[id]={exports:{}};const [fn,deps]=modules[id];fn(m,m.exports,name=>load(deps[name]));return m.exports;}window.React=load(${JSON.stringify(react)});window.createRoot=load(${JSON.stringify(dom)}).createRoot;window.InventoryAdministration=load(${JSON.stringify(entry)}).InventoryAdministration;window.InventoryRestockCard=load(${JSON.stringify(card)}).InventoryRestockCard;window.StaffManagementWorkspace=load(${JSON.stringify(staff)}).StaffManagementWorkspace;window.LoginForm=load(${JSON.stringify(login)}).LoginForm;`
}

const setupBrowser = `
window.showLogin=()=>{if(root)root.unmount();document.getElementById('root').replaceChildren();root=createRoot(document.getElementById('root'));root.render(React.createElement(LoginForm,{shopName:'SwiftPress QA'}))};
window.staffCalls=[];
window.showStaff=(classification=null,active=true,branchActive=true)=>{
 const staff={profile_id:'synthetic-admin',full_name:'Synthetic Administrator',email:'qa@example.invalid',branch_id:'synthetic-branch',branch_name:'Synthetic Branch',branch_is_active:branchActive,is_active:active,operational_status:!active?'inactive':classification?.startsWith('pending_')?classification:'active',onboarding_classification:classification,onboarding_record:null};
 if(root)root.unmount();document.getElementById('root').replaceChildren();root=createRoot(document.getElementById('root'));
 root.render(React.createElement(StaffManagementWorkspace,{shopName:'SwiftPress QA',management:{staff:[staff],branches:[{id:staff.branch_id,name:staff.branch_name,is_active:branchActive,current_branch_admin_profile_id:active?staff.profile_id:null}],counts:{total:1,active:active?1:0,inactive:active?0:1,pending:0}}}));
};
window.showStaffRows=()=>{
 const staff=['legacy_unresolved','completed','legacy_confirmed'].map((classification,index)=>({profile_id:'synthetic-'+index,full_name:'Synthetic Administrator '+(index+1),email:'qa'+index+'@example.invalid',branch_id:'synthetic-branch-'+index,branch_name:'Synthetic Branch '+(index+1),branch_is_active:index!==1,is_active:true,operational_status:'active',onboarding_classification:classification,onboarding_record:null}));
 if(root)root.unmount();document.getElementById('root').replaceChildren();root=createRoot(document.getElementById('root'));
 root.render(React.createElement(StaffManagementWorkspace,{shopName:'SwiftPress QA',management:{staff,branches:staff.map(s=>({id:s.branch_id,name:s.branch_name,is_active:s.branch_is_active,current_branch_admin_profile_id:s.profile_id})),counts:{total:3,active:3,inactive:0,pending:0}}}));
};
window.showPhoto=()=>{start();live={...live,code:'a4_matte_photo_paper',display_name:'A4 Matte Photo Paper',category:'photo_paper',base_unit:'sheet',reporting_unit:null,units_per_reporting_unit:1,quantity_on_hand:99.8332,logical_packages:null,logical_photo_paper:{contract_version:1,count_contract_version:1,status:'unresolved',version:0,groups:null,whole_sheets:null,partial_sheets:null,verified_at:null}};rendered=copy(live);renderInventory()};

const branch='00000000-0000-4000-8000-000000250001',itemId='00000000-0000-4000-8000-000000250002',key='00000000-0000-4000-8000-000000250003';
const copy=v=>JSON.parse(JSON.stringify(v));
const canonical=v=>JSON.stringify(v,(_k,value)=>value&&typeof value==='object'&&!Array.isArray(value)?Object.fromEntries(Object.entries(value).sort()):value);
const unresolved=version=>({contract_version:1,status:'unresolved',version,unopened:null,unopened_base:null,opened_count:null,opened_base:null,package_units:null});
const verified=params=>params.p_expected_balance===0?{contract_version:1,status:'verified',version:params.p_expected_version+1,unopened:0,unopened_base:'0.0000',opened_count:0,opened_base:'0.0000',package_units:[]}:{contract_version:1,status:'verified',version:params.p_expected_version+1,unopened:1,unopened_base:'1000.0000',opened_count:1,opened_base:'250.0000',package_units:[{unit:params.p_packages[0].unit,unopened:1,unopened_base:'1000.0000',opened_count:1,opened_base:'250.0000'}]};
window.errors=[];window.addEventListener('error',event=>errors.push(event.message));window.addEventListener('unhandledrejection',event=>errors.push(String(event.reason)));
window.nativeResets=0;const reset=HTMLFormElement.prototype.reset;HTMLFormElement.prototype.reset=function(){nativeResets++;return reset.call(this)};
window.root=null;
window.renderInventory=(selected=true)=>root.render(React.createElement(InventoryAdministration,{workspace:{inventory:{selected_branch_id:selected?branch:null,branches:[{id:branch,name:'Synthetic branch',is_active:true}],items:[copy(rendered)],summary:{balance_row_count:1,low_stock_count:0,out_of_stock_count:0}},transactions:{items:[],total_count:0},reconciliation:{items:[],summary:{total_checked:1,consistent_count:1,discrepancy_count:0}}},requestKeys:{[itemId]:{restock:key,adjustment:crypto.randomUUID()}}}));
window.start=()=>{if(root)root.unmount();document.getElementById('root').replaceChildren();root=createRoot(document.getElementById('root'));window.live={branch_id:branch,branch_name:'Synthetic branch',branch_is_active:true,inventory_item_id:itemId,code:'tarpaulin_black_ink',display_name:'Synthetic ink',category:'ink',item_is_active:true,item_is_provisional:false,base_unit:'milliliter',reporting_unit:'pack',units_per_reporting_unit:800,quantity_on_hand:1250,minimum_threshold:1,stock_status:'in_stock',logical_packages:unresolved(0)};window.rendered=copy(live);window.calls=[];window.actionSubmissions=[];window.records={};window.mode='normal';window.hold=null;window.reads=0;renderInventory();};
window.rpc=async(name,params)=>{
 if(name==='get_super_admin_inventory'){reads++;if(mode==='readFail'){mode='normal';throw Error('Connection failed before inventory response')}return {data:{items:[copy(live)]},error:null}}
 if(name==='record_photo_paper_count'){
  calls.push(copy(params));const old=records[params.p_request];
  if(old){if(canonical(old)!==canonical(params))return {data:null,error:{code:'23505'}};return {data:{already_applied:true},error:null}}
  if(params.p_expected_balance!==live.quantity_on_hand||params.p_expected_version!==live.logical_photo_paper.version)return {data:null,error:{code:'PT409'}};
  const counts=copy(params.p_counts),whole=counts.reduce((n,g)=>n+g.whole*(g.unopened?g.count:1),0),partial=counts.reduce((n,g)=>n+g.partial_count,0),exact=partial===0&&whole===live.quantity_on_hand;
  records[params.p_request]=copy(params);live.logical_photo_paper={contract_version:1,count_contract_version:1,status:exact?'verified':'unresolved',version:params.p_expected_version+1,whole_sheets:exact?whole:null,partial_sheets:exact?0:null,groups:exact?counts.map(g=>({...g,remaining:g.unopened?g.capacity:g.whole})):null,verified_at:exact?'2026-10-31T00:00:00Z':null,observation:{request_id:params.p_request,version:params.p_expected_version+1,groups:counts,whole_sheets:whole,partial_sheets:partial,recorded_balance:params.p_expected_balance,recorded_at:'2026-10-31T00:00:00Z'}};
  if(mode==='uncertain')return {data:null,error:{code:'XX000'}};
  return {data:{already_applied:false,version:live.logical_photo_paper.version},error:null};
 }
 if(name!=='reconcile_inventory_packages')throw Error('Unexpected RPC '+name);
 calls.push(copy(params));
 const old=records[params.p_request];
 if(old){if(canonical(old)!==canonical(params))return {data:null,error:{code:'23505'}};return {data:{already_applied:true},error:null}}
 if(live.logical_photo_paper){
  if(params.p_expected_balance!==live.quantity_on_hand||params.p_expected_version!==live.logical_photo_paper.version)return {data:null,error:{code:'PT409'}};
  if(params.p_packages.reduce((sum,g)=>sum+(g.unopened?g.count*g.remaining:g.remaining),0)!==live.quantity_on_hand)return {data:null,error:{code:'22023'}};
  records[params.p_request]=copy(params);live.logical_photo_paper={contract_version:1,status:'verified',version:params.p_expected_version+1,groups:copy(params.p_packages),whole_sheets:params.p_packages.reduce((sum,g)=>sum+g.whole*(g.unopened?g.count:1),0),partial_sheets:params.p_packages.reduce((sum,g)=>sum+g.partial_count,0),verified_at:'2026-10-30T00:00:00Z'};
  if(mode==='uncertain')return {data:null,error:{code:'XX000'}};
  return {data:{already_applied:false,version:live.logical_photo_paper.version},error:null};
 }
 if(params.p_packages.some(group=>group.unit!==live.reporting_unit))return {data:null,error:{code:'22023'}};
 if(params.p_expected_balance!==live.quantity_on_hand||params.p_expected_version!==live.logical_packages.version)return {data:null,error:{code:'PT409'}};
 if(params.p_packages.reduce((sum,g)=>sum+g.count*g.remaining,0)!==live.quantity_on_hand)return {data:null,error:{code:'22023'}};
 records[params.p_request]=copy(params);live.logical_packages=verified(params);
 if(mode==='hold'){await new Promise(resolve=>window.hold=resolve);return {data:null,error:{code:'XX000'}}}
 if(mode==='throw'){throw Error('Transport failed before response')}
 if(mode==='uncertain')return {data:null,error:{code:'XX000'}};
 return {data:{already_applied:false,version:live.logical_packages.version},error:null};
};
window.visible=e=>!!e.getClientRects().length&&getComputedStyle(e).visibility!=='hidden';
window.button=text=>[...document.querySelectorAll('button')].find(e=>visible(e)&&e.textContent===text);
window.click=text=>{const b=button(text);if(!b)throw Error('Missing visible button: '+text);b.click()};
window.editor=()=>[...document.querySelectorAll('form')].find(visible);
window.fill=(submit=true)=>{
 const form=editor();if(!form)throw Error('No editor');
 const set=(name,value)=>{const e=form.elements.namedItem(name);const setter=Object.getOwnPropertyDescriptor(e instanceof HTMLTextAreaElement?HTMLTextAreaElement.prototype:HTMLInputElement.prototype,'value').set;setter.call(e,value);e.dispatchEvent(new Event('input',{bubbles:true}))};
 set('group_0_capacity','1000');set('group_0_count','1');set('group_1_capacity','1000');set('group_1_remaining','250');set('notes','Count 29 October: original 1000 mL labels, 250 mL measured remainder.');form.elements.namedItem('physically_verified').checked=true;
 if(!form.checkValidity())throw Error('Invalid synthetic form');window.firstForm=form;window.originalControls=[...new FormData(form).entries()];if(submit)form.requestSubmit();
};
window.change=()=>{live.reporting_unit='bottle';live.units_per_reporting_unit=800;live.quantity_on_hand=900;live.logical_packages=unresolved(2);rendered=copy(live);renderInventory()};
`

test('actual React submission preserves immutable package requests across reset, refresh and responsive panels', {timeout:180000}, async t=>{
 const browserPath=[process.env.SWIFTPRESS_TEST_BROWSER,'/usr/bin/google-chrome','/usr/bin/chromium','/usr/bin/chromium-browser','C:/Program Files/Google/Chrome/Application/chrome.exe','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'].find(path=>path&&existsSync(path))
 assert.ok(browserPath,'A local Chromium browser is required; do not replace this with synthetic FormData-only coverage')
 const source=bundle()+setupBrowser
 const baselineSource=process.env.SWIFTPRESS_UI_EVIDENCE ? bundle(true)+setupBrowser : null
 const css=(await require('postcss')([require('@tailwindcss/postcss')({base:process.cwd()})]).process('@import "tailwindcss";',{from:resolve('app/globals.css')})).css
 const server=createServer((req,res)=>{if(req.url==='/branding/swiftpress-logo.png'){res.setHeader('Content-Type','image/png');res.end(readFileSync('public/branding/swiftpress-logo.png'));return}res.setHeader('Content-Type','text/html; charset=utf-8');res.end(`<!doctype html><style>${css}</style><div id="root"></div><script>${(req.url==='/baseline'?baselineSource:source).replaceAll('</script','<\\/script')}</script>`)})
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
 const profile=mkdtempSync(join(tmpdir(),'swiftpress-package-react-'))
 // This browser runs only the synthetic loopback fixture. Hosted Linux CI's
 // container/user-namespace restrictions require its isolated test sandbox flag.
 const ciBrowserFlags=process.platform==='linux'&&process.env.CI==='true'?['--no-sandbox']:[]
 const browser=spawn(browserPath,['--headless=new',...ciBrowserFlags,'--no-first-run','--no-default-browser-check','--remote-debugging-port=0','--user-data-dir='+profile,'about:blank'],{stdio:['ignore','ignore','pipe'],windowsHide:true})
 let startupDiagnostics=''
 browser.stderr.on('data',chunk=>{if(startupDiagnostics.length<4096)startupDiagnostics+=chunk.toString().slice(0,4096-startupDiagnostics.length)})
 let socket
 try {
  browser.on('error',error=>{throw error})
  const portFile=join(profile,'DevToolsActivePort')
  for(let n=0;n<150&&!existsSync(portFile);n++)await new Promise(resolve=>setTimeout(resolve,100))
  assert.ok(existsSync(portFile),'Browser did not expose its isolated debugging endpoint: '+startupDiagnostics)
  const port=readFileSync(portFile,'utf8').split(/\r?\n/)[0]
  const page=await fetch(`http://127.0.0.1:${port}/json/new?http://127.0.0.1:${server.address().port}`,{method:'PUT'}).then(r=>r.json())
  socket=new WebSocket(page.webSocketDebuggerUrl)
  await new Promise((resolve,reject)=>{socket.addEventListener('open',resolve,{once:true});socket.addEventListener('error',reject,{once:true})})
  let id=0;const pending=new Map()
  socket.addEventListener('message',event=>{const m=JSON.parse(event.data);if(m.id){const p=pending.get(m.id);pending.delete(m.id);if(m.error)p.reject(Error(JSON.stringify(m.error)));else p.resolve(m.result)}})
  const call=(method,params={})=>new Promise((resolve,reject)=>{const n=++id;pending.set(n,{resolve,reject});socket.send(JSON.stringify({id:n,method,params}))})
  const evaluate=async expression=>{const result=await call('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true});if(result.exceptionDetails)throw Error(JSON.stringify(result.exceptionDetails));return result.result.value}
  const until=async expression=>{for(let n=0;n<150;n++){if(await evaluate(expression))return;await new Promise(resolve=>setTimeout(resolve,20))}throw Error('Timed out: '+expression+'; '+await evaluate('JSON.stringify({errors,text:document.body.innerText})'))}
  const width=async value=>call('Emulation.setDeviceMetricsOverride',{width:value,height:1000,deviceScaleFactor:1,mobile:false})
  await until('typeof window.start==="function"')
  const open=async()=>{await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!editor()');await evaluate('click("Add package group")');await until('!!editor().elements.namedItem("group_1_kind")');await evaluate(`(()=>{const e=editor().elements.namedItem('group_1_kind');e.value='opened';e.dispatchEvent(new Event('change',{bubbles:true}))})()`);await until('!!editor().elements.namedItem("group_1_remaining")')}
  const fresh=async(size=1440)=>{await width(size);await evaluate('start()');await open()}
  const submit=async(mode='uncertain')=>{await evaluate(`mode=${JSON.stringify(mode)};fill()`);await until('calls.length===1');await until('!!button("Retry saved request")||!!button("Start a separate physical count")')}

  await t.test('A/B/C/D: reset, new props, panel remount and desktop-to-mobile retain complete original payload',async()=>{
   await fresh();await submit()
   await evaluate('firstForm.reset()')
   assert.ok(await evaluate('nativeResets>0'),'Exercise native reset on the actual submitted React form')
   assert.equal(await evaluate('firstForm.elements.namedItem("notes").value'),'')
   assert.equal(await evaluate('firstForm.elements.namedItem("group_0_capacity").value'),'800')
   const first=await evaluate('calls[0]')
   assert.deepEqual(first.p_packages,[{unit:'pack',capacity:1000,count:1,remaining:1000,unopened:true},{unit:'pack',capacity:1000,count:1,remaining:250,unopened:false}])
   await evaluate('firstForm.reset();change()');await until('document.body.textContent.includes("Saved physical count")')
   assert.match(await evaluate('document.body.textContent'),/Leaving this page or reloading clears the saved submission/)
   assert.equal(await evaluate('window.dispatchEvent(new Event("beforeunload",{cancelable:true}))'),false)
   assert.equal(await evaluate('!!button("Start a separate physical count")'),false)
   await evaluate('click("Close")');await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")')
   await width(375);await until('!!button("Retry saved request")');await evaluate('click("Retry saved request")');await until('calls.length===2&&!!button("Start a separate physical count")')
   assert.deepEqual(await evaluate('calls[1]'),first)
   assert.deepEqual(await evaluate('actionSubmissions[1]'),await evaluate('originalControls'))
   assert.match(await evaluate('document.body.textContent'),/already recorded, but it does not confirm the current stock/)
   assert.equal(await evaluate('Object.keys(records).length'),1)
  })
  await t.test('D/E/I: mobile-to-desktop acknowledgment, explicit cleanup and a fresh UUID',async()=>{
   await fresh(375);await submit();const first=await evaluate('calls[0]')
   await evaluate('live.reporting_unit="bottle";rendered=copy(live);renderInventory()');await width(1440)
   await until('!!button("Retry saved request")');await evaluate('click("Retry saved request")');await until('calls.length===2&&!!button("Manage")')
   assert.deepEqual(await evaluate('calls[1]'),first)
   assert.deepEqual(await evaluate('actionSubmissions[1]'),await evaluate('originalControls'))
   await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!button("Start a separate physical count")')
   assert.match(await evaluate('document.body.textContent'),/already recorded. Current package count verified/)
   await evaluate('click("Start a separate physical count")');await until('!!editor()')
   assert.notEqual(await evaluate('editor().elements.namedItem("idempotency_key").value'),first.p_request)
   assert.equal(await evaluate('editor().elements.namedItem("group_0_unit").value'),'bottle')
   assert.equal(await evaluate('editor().elements.namedItem("notes").value'),'')
  })
  await t.test('F/G: protected 22023 and 23505 are definitive, retain identity and do not create evidence',async()=>{
   for(const conflict of [false,true]) {
    await fresh()
    await evaluate(conflict?`records[key]={p_branch:branch,p_item:itemId,p_expected_balance:1250,p_expected_version:0,p_packages:[],p_evidence:'Different immutable evidence',p_request:key}`:'live.reporting_unit="bottle"')
    const records=await evaluate('copy(records)');await submit('normal')
    assert.equal(await evaluate('calls.length'),1);assert.deepEqual(await evaluate('records'),records)
    assert.match(await evaluate('document.body.textContent'),conflict?/already used for a different count/:/current configured package unit/)
    assert.equal(await evaluate('!!button("Retry saved request")'),false)
    await evaluate('click("Start a separate physical count")');await until('!!editor()')
    assert.notEqual(await evaluate('editor().elements.namedItem("idempotency_key").value'),await evaluate('key'))
   }
  })
  await t.test('H/J: response loss and concurrent submissions preserve one captured attempt without automatic retry',async()=>{
   await fresh();await evaluate('mode="hold";fill()');await until('calls.length===1&&typeof hold==="function"')
   await evaluate('firstForm.reset();firstForm.requestSubmit();change();hold()');await until('!!button("Retry saved request")')
   assert.equal(await evaluate('calls.length'),1)
   const first=await evaluate('calls[0]');await evaluate('click("Retry saved request");click("Retry saved request")');await until('calls.length===2&&!!button("Start a separate physical count")')
   assert.deepEqual(await evaluate('calls[1]'),first);assert.equal(await evaluate('calls.length'),2)
   await fresh();await submit('throw');const thrown=await evaluate('calls[0]')
   assert.equal(await evaluate('!!button("Start a separate physical count")'),false)
   await evaluate('click("Retry saved request")');await until('calls.length===2&&!!button("Manage")')
   assert.deepEqual(await evaluate('calls[1]'),thrown)
   await fresh();await evaluate('mode="readFail";fill()');await until('!!button("Retry saved request")')
   assert.equal(await evaluate('calls.length'),0)
   await evaluate('firstForm.reset();click("Retry saved request")');await until('calls.length===1&&!!button("Manage")')
   assert.deepEqual(await evaluate('actionSubmissions[1]'),await evaluate('originalControls'))
  })
  await t.test('F-01/F-02/F-03: contextual verification, optional notes and exact physical preview',async()=>{
   await fresh(375)
   assert.equal(await evaluate('button("Verify package count").disabled'),true)
   assert.equal(await evaluate('editor().elements.namedItem("notes").required'),false)
   assert.equal(await evaluate('editor().elements.namedItem("evidence")'),null)
   assert.equal(await evaluate('document.querySelector("[aria-label=\\"Inventory operation\\"]").textContent.includes("Verify Existing Packages")'),false)
   await evaluate('fill(false);editor().elements.namedItem("notes").value=""')
   await until('document.body.textContent.includes("Physical total: 1250 mL. Matches recorded balance.")')
   await evaluate(`(()=>{const e=editor().elements.namedItem('group_1_remaining');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,'200');e.dispatchEvent(new Event('input',{bubbles:true}))})()`)
   await until('document.body.textContent.includes("Does not match recorded balance.")')
   assert.equal(await evaluate('button("Verify package count").disabled'),true)
   await evaluate(`(()=>{const e=editor().elements.namedItem('group_1_remaining');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,'250');e.dispatchEvent(new Event('input',{bubbles:true}));editor().requestSubmit()})()`)
   await until('calls.length===1&&!!button("Manage")')
   assert.equal(await evaluate('calls[0].p_evidence'),'Administrator confirmed a physical count of these packages and contents.')
   assert.equal(await evaluate('calls[0].p_packages[0].capacity'),1000)
  })
  await t.test('a valid total is invalidated by every group edit and malformed physical quantity',async()=>{
   await fresh();await evaluate('fill(false)');await until('!button("Verify package count").disabled')
   await evaluate('click("Add package group")');await until('button("Verify package count").disabled')
   assert.match(await evaluate('editor().querySelector("output").textContent'),/Enter your physical count/)
   await evaluate('click("Remove group 3")');await until('button("Verify package count").disabled')
   await evaluate(`(()=>{const e=editor().elements.namedItem('group_1_remaining');e.dispatchEvent(new Event('input',{bubbles:true}))})()`)
   await until('!button("Verify package count").disabled')
   for(const value of ['', '1001', '-1', '250.00001']) {
    await evaluate(`(()=>{const e=editor().elements.namedItem('group_1_remaining');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,${JSON.stringify(value)});e.dispatchEvent(new Event('input',{bubbles:true}))})()`)
    await until('button("Verify package count").disabled')
   }
   assert.equal(await evaluate('calls.length'),0)
   await evaluate('click("Remove group 2");click("Remove group 1")');await until('button("Verify package count").disabled')
  })
  await t.test('zero unopened and opened rows submit no fabricated physical packages',async()=>{
   await fresh()
   await evaluate('live.quantity_on_hand=0;live.logical_packages=verified({p_expected_balance:0,p_expected_version:-1});rendered=copy(live);renderInventory()')
   await until('editor().elements.namedItem("expected_balance").value==="0"')
   await evaluate(`(()=>{for(const name of ['group_0_count','group_1_remaining']){const e=editor().elements.namedItem(name);Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,'0');e.dispatchEvent(new Event('input',{bubbles:true}))}editor().elements.namedItem('physically_verified').checked=true;})()`)
   await until('document.body.textContent.includes("Physical total: 0 mL. Matches recorded balance.")')
   await evaluate('editor().requestSubmit()')
   await until('calls.length===1&&!!button("Manage")')
   assert.deepEqual(await evaluate('calls[0].p_packages'),[])
   assert.equal(await evaluate('calls[0].p_expected_balance'),0)
  })
  await t.test('photo physical submission survives native reset, new balances, capacities and responsive panel remount',async()=>{
   await width(1440);await evaluate(`start();live={...live,code:'a4_matte_photo_paper',display_name:'Synthetic photo paper',base_unit:'sheet',reporting_unit:null,units_per_reporting_unit:1,quantity_on_hand:99.8332,logical_packages:null,logical_photo_paper:{contract_version:1,count_contract_version:1,status:'unresolved',version:0,groups:null,whole_sheets:null,partial_sheets:null,verified_at:null}};rendered=copy(live);renderInventory()`)
   await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!editor()?.elements.namedItem("photo_0_count")')
   assert.equal(await evaluate('button("Save physical count").disabled'),true)
   await evaluate('click("Add Packs")');await until('!!editor().querySelector("select")');await evaluate(`(()=>{const e=editor().querySelector('select');e.value='opened_pack';e.dispatchEvent(new Event('change',{bubbles:true}))})()`)
   await until('!!editor().elements.namedItem("photo_1_partial_count")')
   await evaluate(`(()=>{const form=editor();for(const [name,value]of Object.entries({photo_0_count:'0',photo_1_capacity:'150',photo_1_whole:'99',photo_1_partial_count:'2'})){const e=form.elements.namedItem(name);Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,value);e.dispatchEvent(new Event('input',{bubbles:true}))}form.elements.namedItem('physically_verified').checked=true;window.firstForm=form;mode='uncertain'})()`)
   await until('!button("Save physical count").disabled');assert.equal(await evaluate('editor().querySelector("output").textContent'),'Physical count: 99 whole sheets + 2 partial sheets');await evaluate('firstForm.requestSubmit()');await until('calls.length===1&&!!button("Retry saved request")')
   assert.ok(!(await evaluate('document.getElementById("root").textContent')).includes('Physical count recorded \u00b7 Stock balance unchanged'));
   const first=await evaluate('calls[0]');assert.deepEqual(first.p_counts,[{unit:'pack',capacity:150,count:1,unopened:false,whole:99,partial_count:2}])
   await evaluate(`firstForm.reset();live.quantity_on_hand=97.5954;live.logical_photo_paper={contract_version:1,count_contract_version:1,status:'unresolved',version:2,groups:null,whole_sheets:null,partial_sheets:null,verified_at:null};rendered=copy(live);renderInventory();click('Close')`)
   await width(375);await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!button("Retry saved request")');await evaluate('click("Retry saved request")');await until('calls.length===2&&!!button("Start a separate physical count")')
   assert.deepEqual(await evaluate('calls[1]'),first);assert.deepEqual(await evaluate('actionSubmissions[1]'),await evaluate('actionSubmissions[0]'))
   assert.match(await evaluate('document.body.textContent'),/recorded, but its current evidence could not be confirmed/)
   assert.equal(await evaluate('Object.keys(records).length'),1)
  })
  await t.test('photo editor starts with actual blank Sheet counts and adds only necessary partial/pack evidence',async()=>{
   await width(1440);await evaluate('showPhoto()');await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!editor()?.elements.namedItem("photo_0_count")');
   assert.match(await evaluate('editor().textContent'),/Recorded stock: 99\.8332 sheets . Base Unit: sheet/i);
   assert.equal(await evaluate('editor().elements.namedItem("photo_0_count").value'),'');
   assert.equal(await evaluate('!!editor().querySelector("input[name$=partial_contents]")'),false);
   assert.equal(await evaluate('editor().elements.namedItem("photo_0_count").closest("label").textContent'),'Whole Sheets');
   assert.equal(await evaluate('!!editor().elements.namedItem("photo_0_count").closest("fieldset")'),false);
   assert.equal(await evaluate('!!button("Remove whole sheets")'),false);
   assert.equal(await evaluate('[...editor().querySelectorAll("label,legend")].filter(e=>e.textContent.trim().toLowerCase()==="whole sheets").length'),1);

   assert.equal(await evaluate('!!editor().querySelector("select")'),false);
   assert.equal(await evaluate('!!editor().elements.namedItem("photo_0_capacity")'),false);
   assert.equal(await evaluate('button("Save physical count").disabled'),true);
   assert.doesNotMatch(await evaluate('editor().textContent'),/Physical group|Reporting Package|tracking version/);
   await evaluate('click("Add Partial Sheets");click("Add Packs")');await until('!!editor().elements.namedItem("photo_2_capacity")');
   assert.equal(await evaluate('editor().elements.namedItem("photo_2_capacity").value'),'');
   await evaluate(`(()=>{for(const [name,value]of Object.entries({photo_0_count:'49',photo_1_count:'2',photo_2_capacity:'50',photo_2_count:'1'})){const e=editor().elements.namedItem(name);Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,value);e.dispatchEvent(new Event('input',{bubbles:true}))}})()`);
   await until('!button("Save physical count").disabled');
   assert.equal(await evaluate('calls.length'),0);
   assert.equal(await evaluate('editor().querySelector("output").textContent'),'Physical count: 99 whole sheets + 2 partial sheets');
   assert.equal(await evaluate('editor().elements.namedItem("photo_1_count").closest("label").textContent'),'Partial Sheets');
   assert.equal(await evaluate('!!editor().elements.namedItem("photo_1_count").closest("fieldset")'),false);
   assert.equal(await evaluate('[...editor().querySelectorAll("label,legend")].filter(e=>e.textContent.trim()==="Partial Sheets").length'),1);
   // Invalid physical count and mismatched contents must disable verification.
   for(const value of ['1.5','', '3']) {
    await evaluate(`(()=>{const e=editor().elements.namedItem('photo_1_count');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,${JSON.stringify(value)});e.dispatchEvent(new Event('input',{bubbles:true}))})()`);
    if(value!=='3')await until('button("Save physical count").disabled');
   }
   await evaluate(`(()=>{const e=editor().elements.namedItem('photo_0_count');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,'48');e.dispatchEvent(new Event('input',{bubbles:true}))})()`);
   await until('!button("Save physical count").disabled');
   assert.equal(await evaluate('editor().querySelector("output").textContent'),'Physical count: 98 whole sheets + 3 partial sheets');
   assert.equal(await evaluate('calls.length'),0);
   await evaluate(`(()=>{const e=editor().elements.namedItem('photo_0_count');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,'49');e.dispatchEvent(new Event('input',{bubbles:true}))})()`);
   await evaluate(`(()=>{const e=editor().elements.namedItem('photo_1_count');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,'2');e.dispatchEvent(new Event('input',{bubbles:true}));editor().elements.namedItem('physically_verified').checked=true;editor().requestSubmit()})()`);
   await until('calls.length===1&&!!button("Manage")');
   assert.deepEqual(await evaluate('calls[0].p_counts'),[{unit:'sheet',capacity:1,count:49,unopened:true,whole:1,partial_count:0},{unit:'sheet',capacity:1,count:2,unopened:false,whole:0,partial_count:2},{unit:'pack',capacity:50,count:1,unopened:true,whole:50,partial_count:0}]);
  });
  await t.test('QA-01 concise preview grammar and optional Partial Sheets controls',async()=>{
   await width(375);await evaluate('showPhoto()');await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!button("Add Partial Sheets")');
   await evaluate('click("Add Partial Sheets")');await until('!!editor().elements.namedItem("photo_1_count")');
   for(const [whole,partial] of [[0,0],[1,0],[0,1],[1,1],[2,3],[99,1]]) {
    await evaluate(`(()=>{for(const [name,value]of Object.entries({photo_0_count:${JSON.stringify(String(whole))},photo_1_count:${JSON.stringify(String(partial))}})){const e=editor().elements.namedItem(name);Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,value);e.dispatchEvent(new Event('input',{bubbles:true}))}})()`);
    assert.equal(await evaluate('editor().querySelector("output").textContent'),`Physical count: ${whole} whole ${whole===1?'sheet':'sheets'} + ${partial} partial ${partial===1?'sheet':'sheets'}`);
    assert.doesNotMatch(await evaluate('editor().querySelector("output").textContent'),/Unverified|recorded|saved|match/i);
   }
   assert.equal(await evaluate('calls.length'),0);
   await evaluate('button("Remove partial sheets").focus()');assert.equal(await evaluate('document.activeElement===button("Remove partial sheets")'),true);
   await evaluate('click("Remove partial sheets")');await until('!!button("Add Partial Sheets")');assert.equal(await evaluate('!!editor().elements.namedItem("photo_1_count")'),false);
   await evaluate('click("Add Partial Sheets")');await until('!!editor().elements.namedItem("photo_1_count")');
   await evaluate('click("Add Packs")');await until('!!editor().elements.namedItem("photo_2_capacity")');assert.ok(await evaluate('!!editor().elements.namedItem("photo_2_capacity").closest("fieldset")'));
  });
  await t.test('QA-01 practical partial counts, exact whole counts and pre-migration unavailability',async()=>{
   for(const partial of [1,3]) {
    await width(768);await evaluate('showPhoto()');await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!button("Save physical count")');await evaluate('click("Add Partial Sheets")');
    await until('!!editor().elements.namedItem("photo_1_count")');
    assert.equal(await evaluate('[...editor().querySelectorAll("input[type=number]")].every(e=>e.step==="1")'),true);
    await evaluate(`(()=>{for(const [name,value]of Object.entries({photo_0_count:'99',photo_1_count:${JSON.stringify(String(partial))}})){const e=editor().elements.namedItem(name);Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,value);e.dispatchEvent(new Event('input',{bubbles:true}))}editor().elements.namedItem('physically_verified').checked=true;editor().requestSubmit()})()`);
    await until('calls.length===1&&!!button("Manage")');
    assert.ok((await evaluate('document.getElementById("root").textContent')).includes('Physical count recorded \u00b7 Stock balance unchanged'));
    assert.equal(await evaluate('live.quantity_on_hand'),99.8332);assert.equal(await evaluate('live.logical_photo_paper.status'),'unresolved');
    assert.equal(await evaluate('live.logical_photo_paper.observation.partial_sheets'),partial);
    assert.ok(await evaluate('calls[0].p_counts.every(g=>!("remaining" in g))'));
    await evaluate('rendered=copy(live);renderInventory();click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!button("Start a separate physical count")');
    assert.equal(await evaluate('!!button("Retry saved request")'),false);
    await evaluate('click("Start a separate physical count")');await until('!!button("Save physical count")');
    assert.match(await evaluate('editor().textContent'),/Last saved physical count: 99 whole sheets/);
   }
   await evaluate('showPhoto();live.quantity_on_hand=100;rendered=copy(live);renderInventory()');await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!button("Save physical count")');
   await evaluate(`(()=>{const e=editor().elements.namedItem('photo_0_count');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,'100');e.dispatchEvent(new Event('input',{bubbles:true}));editor().elements.namedItem('physically_verified').checked=true;editor().requestSubmit()})()`);
   await until('calls.length===1&&!!button("Manage")');assert.equal(await evaluate('live.logical_photo_paper.status'),'verified');
   await evaluate('showPhoto();delete live.logical_photo_paper.count_contract_version;rendered=copy(live);renderInventory()');await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('document.body.textContent.includes("Counts have not been saved")');
   assert.equal(await evaluate('!!button("Save physical count")'),false);assert.equal(await evaluate('calls.length'),0);
  });
  await t.test('shared disclosure uses keyboard controls and full parent width at 375, 768 and 1440 pixels',async()=>{
   for(const size of [375,768,1440]) {
    await width(size);await evaluate(`start();live.logical_packages=verified({p_expected_balance:1250,p_expected_version:0,p_packages:[{unit:'pack'}]});rendered=copy(live);renderInventory()`);
    await until('!!button("View details")');
    await call('Page.bringToFront');await evaluate('button("View details").focus()');
    assert.equal(await evaluate('document.activeElement===button("View details")'),true);
    await call('Input.dispatchKeyEvent',{type:'keyDown',key:'Enter',code:'Enter',text:'\r',unmodifiedText:'\r',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13});await call('Input.dispatchKeyEvent',{type:'keyUp',key:'Enter',code:'Enter',windowsVirtualKeyCode:13,nativeVirtualKeyCode:13});
    await until('!!button("Hide details")');
    const detail='document.getElementById(button("Hide details").getAttribute("aria-controls"))';
    assert.equal(await evaluate('button("Hide details").getAttribute("aria-expanded")'),'true');
    assert.match(await evaluate(`${detail}.textContent`),/Contents of Full package1,000 mL/);
    assert.doesNotMatch(await evaluate(`${detail}.textContent`),/Recorded Base stock|capacity|Verification|tracking version|Estimation notice/);
    assert.ok(await evaluate(`(()=>{const d=${detail},r=d.getBoundingClientRect(),parent=d.closest('table')||d.parentElement;return r.width>=parent.getBoundingClientRect().width-42&&r.right<=innerWidth+1})()`),'SA detail spans its parent width');
    if(size===1440)assert.equal(await evaluate(`${detail}.querySelector('td').colSpan`),5);
    await evaluate('click("Hide details")');await until('!!button("View details")');
    assert.equal(await evaluate('button("View details").getAttribute("aria-expanded")'),'false');
    await evaluate(`root.render(React.createElement(InventoryRestockCard,{item:{inventoryItemId:itemId,code:'a4_glossy_photo_paper',displayName:'Glossy Photo Paper',category:'photo_paper',baseUnit:'sheet',reportingUnit:null,unitsPerReportingUnit:1,quantityOnHand:99.8332,minimumThreshold:100,logicalPhotoPaper:{contract_version:1,status:'verified',version:1,whole_sheets:99,partial_sheets:2,groups:[{unit:'pack',capacity:150,count:1,remaining:99.8332,unopened:false,whole:99,partial_count:2}],verified_at:'2026-10-30T00:00:00Z'}}}))`);
    await until('!!button("View details")');assert.match(await evaluate('document.body.textContent'),/2 partial sheets in use/);
    await evaluate('click("View details")');await until('!!button("Hide details")');
    assert.match(await evaluate(`${detail}.textContent`),/Estimated remaining paper area≈ 520 cm²/);
    assert.doesNotMatch(await evaluate(`${detail}.textContent`),/0.8332|Original capacity|Estimation notice|tracking version/);
    assert.ok(await evaluate(`(()=>{const d=${detail};return Math.abs(d.getBoundingClientRect().width-document.querySelector('article dl').getBoundingClientRect().width)<2})()`),'BA detail spans full card content');
    assert.ok(await evaluate('document.documentElement.scrollWidth<=innerWidth+1'));
    assert.ok(await evaluate('getComputedStyle(document.querySelector("dd span")).fontSize')!=='16px');
   }
  });
  await t.test('09: five desktop columns preserve grouping and full-width details/management panels',async()=>{
   await width(1440);await evaluate(`start();live.logical_packages=verified({p_expected_balance:1250,p_expected_version:0,p_packages:[{unit:'pack'}]});rendered=copy(live);renderInventory()`);
   const table='document.querySelector("section[aria-labelledby=balances-heading] table")';
   await until('!!button("View details")');
   assert.deepEqual(await evaluate(`[...${table}.querySelectorAll('thead th')].map(e=>e.textContent)`),['Item','On Hand','Minimum','Status','Action']);
   assert.equal(await evaluate(`${table}.querySelector('tbody tr').cells.length`),5);
   await evaluate('click("View details")');await until('!!button("Hide details")');
   assert.equal(await evaluate(`${table}.querySelector('tr[id] td').colSpan`),5);
   await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');
   assert.equal(await evaluate(`${table}.querySelector('td.p-0').colSpan`),5);
   assert.ok(await evaluate(`(()=>{const t=${table},r=t.querySelector('td.p-0').getBoundingClientRect();return Math.abs(r.width-t.getBoundingClientRect().width)<2})()`));
   const group='document.querySelector("section[aria-labelledby=balances-heading] details")';
   await evaluate(`${group}.querySelector('summary').click()`);await until(`!${group}.open`);
   assert.equal(await evaluate(`${group}.querySelector('summary').textContent`),'Ink');
   await evaluate(`${group}.querySelector('summary').click()`);await until(`${group}.open`);
   assert.equal(await evaluate('calls.length'),0);
   await evaluate('renderInventory(false)');await until(`!!${table}.querySelector('thead th')&&${table}.querySelector('thead th').textContent==='Branch'`);
   assert.deepEqual(await evaluate(`[...${table}.querySelectorAll('thead th')].map(e=>e.textContent)`),['Branch','Item','On Hand','Minimum','Status']);
   assert.equal(await evaluate(`${table}.querySelector('tbody tr').cells.length`),5);
   assert.equal(await evaluate(`${table}.querySelector('tr[id] td').colSpan`),5);
   assert.equal(await evaluate('!!button("Manage")'),false);
  });
  await t.test('staff actions respect authoritative onboarding classification and the active-branch deactivation guard',async()=>{
   await width(1440);
   for(const classification of ['completed','legacy_confirmed','legacy_unresolved','pending_invitation','pending_setup',undefined]) {
    await evaluate(`showStaff(${JSON.stringify(classification)})`);await until('!!button("Deactivate")');
    const applicable=['legacy_unresolved','pending_invitation','pending_setup'].includes(classification);
    assert.equal(await evaluate('!!button("Review / recover onboarding")'),applicable);
    assert.equal(await evaluate('!!document.querySelector("textarea[name=evidence]")'),false);
    assert.equal(await evaluate('!!button("Pending Invitation")||!!button("Pending Setup")'),false);
    assert.doesNotMatch(await evaluate('document.querySelector("tbody td:last-child").innerText'),/Replace this administrator|historical evidence|Legacy access/);
    await evaluate('click("Deactivate")');await until('!!document.querySelector("dialog[open]")');
    assert.match(await evaluate('document.querySelector("dialog[open]").textContent'),/Branch Management first/);
    assert.equal(await evaluate('!!button("Deactivate admin")'),false);
    await evaluate('click("Cancel")');await until('!document.querySelector("dialog[open]")');
   }
   assert.equal(await evaluate('staffCalls.length'),0);
   await evaluate('showStaff("completed",true,false)');await until('!!button("Deactivate")');await evaluate('click("Deactivate")');await until('!!button("Deactivate admin")');
   assert.equal(await evaluate('document.querySelector("dialog[open] input[name=confirmation]").value'),'deactivate');
   await evaluate('click("Cancel")');await until('!document.querySelector("dialog[open]")');
   await evaluate('showStaff("completed",false)');await until('!!button("Activate / Assign")');assert.equal(await evaluate('!!button("Deactivate")'),false);
   await evaluate('showStaff("legacy_unresolved")');await until('!!button("Review / recover onboarding")');await evaluate('click("Review / recover onboarding")');await until('!!document.querySelector("textarea[name=evidence]")');
   assert.equal(await evaluate('document.querySelector("dialog[open] form").checkValidity()'),false);
   assert.deepEqual(await evaluate('[...document.querySelector("dialog[open] select").options].map(o=>o.value)'),['recover','confirm_legacy']);
   await evaluate(`(()=>{const form=document.querySelector('dialog[open] form');form.elements.namedItem('evidence').value='Synthetic authorized recovery';form.elements.namedItem('confirmation').checked=true;form.requestSubmit()})()`);
   await until('!!document.querySelector("dialog[open] textarea[readonly]")');
   assert.equal(await evaluate('staffCalls.length'),1);
   assert.equal(await evaluate('document.querySelector("dialog[open] textarea[readonly]").readOnly'),true);
   await evaluate('click("Close")');await until('!document.querySelector("dialog[open]")');
   assert.equal(await evaluate('!!document.querySelector("dialog[open] textarea[readonly]")'),false);
  });
  await t.test('QA-02 aligns existing staff actions without tall unresolved rows on desktop or narrow screens',async()=>{
   for(const size of [1440,375]) {
    await width(size);await evaluate('showStaffRows()');await until('document.querySelectorAll("tbody tr").length===3');
    assert.deepEqual(await evaluate('[...document.querySelectorAll("tbody tr")].map(row=>[...row.querySelectorAll("td:last-child button")].filter(visible).map(b=>b.textContent))'),[['Deactivate','Review / recover onboarding'],['Deactivate'],['Deactivate']]);
    assert.ok(await evaluate('(()=>{const r=[...document.querySelectorAll("tbody tr")].map(e=>e.getBoundingClientRect().height);return r[0]<=Math.max(r[1],r[2])+2})()'),'unresolved actions do not stretch the first row');
    assert.ok(await evaluate('(()=>{const cells=[...document.querySelectorAll("tbody td:last-child")];return cells.every(c=>Math.abs(c.querySelector("button").closest("td").getBoundingClientRect().right-c.lastElementChild.getBoundingClientRect().right-20)<2)})()'),'action groups align to right cell padding');
    if(size===1440)assert.ok(await evaluate('(()=>{const b=[...document.querySelectorAll("tbody tr:first-child td:last-child button")].filter(visible);return Math.abs(b[0].getBoundingClientRect().top-b[1].getBoundingClientRect().top)<2})()'),'both actions align on one desktop line');
   }
  });
  await t.test('QA-03 removes only the unwanted paragraph and preserves actual login controls',async()=>{
   await width(768);await evaluate('showLogin()');await until('!!button("Continue with Google")');
   assert.doesNotMatch(await evaluate('document.body.textContent'),/Google sign-in is for Registered Customers only/);
   assert.deepEqual(await evaluate('[...document.querySelectorAll("input")].map(e=>({name:e.name,type:e.type,required:e.required,autocomplete:e.autocomplete}))'),[{name:'email',type:'email',required:true,autocomplete:'email'},{name:'password',type:'password',required:true,autocomplete:'current-password'}]);
   assert.equal(await evaluate('!!document.querySelector("a[href$=forgot-password]")'),true);
   assert.equal(await evaluate('!!document.querySelector("a[href$=register]")'),true);
   await evaluate('document.querySelector("button[aria-pressed=false]").click()');await until('document.querySelector("input[name=password]").type==="text"');
   await evaluate('document.querySelector("button[aria-pressed=true]").click()');await until('document.querySelector("input[name=password]").type==="password"');
   assert.equal(await evaluate('!!button("Sign in")'),true);assert.equal(await evaluate('window.oauthCalls||0'),0);
  });
  assert.deepEqual(await evaluate('errors'),[]);
  if(process.env.SWIFTPRESS_UI_EVIDENCE) {
   mkdirSync(process.env.SWIFTPRESS_UI_EVIDENCE,{recursive:true});
   const shot=async name=>{const result=await call('Page.captureScreenshot',{captureBeyondViewport:true});writeFileSync(join(process.env.SWIFTPRESS_UI_EVIDENCE,name+'.png'),Buffer.from(result.data,'base64'))};
   for(const version of ['before','after']) {
    await call('Page.navigate',{url:`http://127.0.0.1:${server.address().port}${version==='before'?'/baseline':''}`});await until('typeof window.showPhoto==="function"');await width(1440);
    await evaluate('showPhoto()');await until('!!button("Manage")');await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await evaluate('click("Verify Existing Packages")');await until('!!editor()');await shot(version+'-photo-count');
    await evaluate('click("Add Partial Sheets")');await until('!!editor().elements.namedItem("photo_1_count")');await evaluate(`(()=>{for(const [name,value]of Object.entries({photo_0_count:'99',photo_1_count:'1'})){const e=editor().elements.namedItem(name);Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(e,value);e.dispatchEvent(new Event('input',{bubbles:true}))}})()`);await until('editor().querySelector("output").textContent.includes("99 whole sheets")');await shot(version+'-photo-partial-count');
    if(version==='after') {
     await width(375);await shot('after-photo-partial-count-narrow');await width(1440);
     await evaluate('editor().elements.namedItem("physically_verified").checked=true;editor().requestSubmit()');await until('!!button("Manage")');
     assert.ok((await evaluate('document.getElementById("root").textContent')).includes('Physical count recorded \u00b7 Stock balance unchanged'));await shot('after-photo-count-confirmed');
    }
    await evaluate(`start();live.logical_packages=verified({p_expected_balance:1250,p_expected_version:0,p_packages:[{unit:'pack'}]});rendered=copy(live);renderInventory()`);
    if(version==='before' && !await evaluate('!!button("View details")')){await until('!![...document.querySelectorAll("summary")].find(e=>visible(e)&&e.textContent.includes("View details"))');await evaluate('[...document.querySelectorAll("summary")].find(e=>visible(e)&&e.textContent.includes("View details")).click()')}
    else{await until('!!button("View details")');await evaluate('click("View details")')}
    await shot(version+'-inventory-details');
    await evaluate('click("Manage")');await until('!!button("Verify Existing Packages")');await shot(version+'-management-panel');
    await evaluate('showLogin()');await until('!!button("Continue with Google")');await shot(version+'-login');
    await evaluate('showStaff("legacy_unresolved")');await until('!!button("Deactivate")');await shot(version+'-staff-actions');
    await evaluate('showStaff("completed")');await until('!!document.querySelector("tbody")');await shot(version+'-staff-completed');
    await evaluate('showStaff("legacy_unresolved")');await until('!!document.querySelector("tbody")');
    if(version==='before' && await evaluate('!!document.querySelector("tbody details")'))await evaluate('document.querySelector("tbody details").open=true');else{await evaluate('click("Review / recover onboarding")');await until('!!document.querySelector("textarea[name=evidence]")')}
    await shot(version+'-staff-recovery');
    await evaluate('showStaffRows()');await until('document.querySelectorAll("tbody tr").length===3');await shot(version+'-staff-action-rows');
    await width(375);await evaluate('document.querySelector("table").parentElement.scrollLeft=9999');await shot(version+'-staff-action-rows-narrow');
   }
  }
  assert.deepEqual(await evaluate('errors'),[])
 } finally {
  socket?.close();browser.kill();await new Promise(resolve=>server.close(resolve))
 }
})
