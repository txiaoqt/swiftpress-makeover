import assert from 'node:assert/strict'
import {readFileSync,existsSync,mkdtempSync} from 'node:fs'
import {createRequire} from 'node:module'
import {resolve,dirname,extname,join} from 'node:path'
import {tmpdir} from 'node:os'
import {createServer} from 'node:http'
import {spawn} from 'node:child_process'
import ts from 'typescript'
const require=createRequire(import.meta.url),modules=new Map(),root=process.cwd()
const workflow=`const React=require('react');exports.Context=React.createContext(null);exports.useUnifiedOrder=()=>React.useContext(exports.Context);exports.UnifiedPendingPreferences=props=>React.createElement('section',null,'Pending preferences',props.footer)`;
const mocks={
 'mock:workflow':workflow,
 'mock:actions':`module.exports=new Proxy({__esModule:true},{get:(target,name)=>name==='__esModule'?true:(...args)=>window.qa.action(name,args)})`,
 'mock:router':`const router={push:p=>window.qa.navigation.push(p),replace:p=>window.qa.navigation.push(p),refresh:()=>window.qa.refreshes++};exports.useRouter=()=>router;exports.rethrowNavigation=()=>{}`,
 'mock:client':`exports.createClient=()=>({})`,
 'mock:link':`exports.default=props=>require('react').createElement('a',props)`,
 'mock:image':`exports.default=({unoptimized,...props})=>require('react').createElement('img',props)`,
 'mock:qrcode':`exports.toDataURL=async()=>''`,
};
function add(file){
 if(modules.has(file))return file
 modules.set(file,{source:'',deps:{}})
 let source=mocks[file]??readFileSync(file,'utf8')
 if(/\.tsx?$/.test(file))source=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
 const deps={}
 for(const [,name] of source.matchAll(/\brequire\(['"]([^'"]+)['"]\)/g)){
  let target
  if(name==='@/web/nav')target='mock:router'
  else if(name.endsWith('/unified-order-workflow'))target='mock:workflow'
  else if(/(^|\/)[^/]*actions$/.test(name))target='mock:actions'
  else if(name.endsWith('/supabase/client'))target='mock:client'
  else if(name==='@/web/link')target='mock:link'
  else if(name==='@/web/image')target='mock:image'
  else if(name==='qrcode')target='mock:qrcode'
  else if(name.startsWith('.')||name.startsWith('@/')){target=name.startsWith('@/')?resolve(root,name.slice(2)):resolve(dirname(file),name);if(!extname(target))target=['.ts','.tsx','.js'].map(x=>target+x).find(existsSync)}
  else target=require.resolve(name,{paths:[file.startsWith('mock:')?root:dirname(file)]})
  assert.ok(target,name);deps[name]=add(target)
 }
 modules.set(file,{source,deps});return file
}
const entries={"Registered": "app/order/draft/[submissionId]/photo-print-setup.tsx", "Guest": "app/guest/order/draft/[submissionId]/configuration/photo-print-form.tsx", "Manual": "components/staff/manual-photo-preferences.tsx", "Upload": "app/guest/order/draft/[submissionId]/guest-file-upload.tsx", "Workspace": "components/staff/manual-operational-workspace.tsx"};const ids=Object.fromEntries(Object.entries(entries).map(([k,p])=>[k,add(resolve(root,p))]));const ReactId=add(require.resolve('react')),dom=add(require.resolve('react-dom/client'));add('mock:workflow');
const bundle=`const process={env:{NODE_ENV:'development'}};const modules={${[...modules].map(([id,m])=>`${JSON.stringify(id)}:[function(module,exports,require){\n${m.source}\n},${JSON.stringify(m.deps)}]`).join(',')}};const cache={};function load(id){if(cache[id])return cache[id].exports;const m=cache[id]={exports:{}};const [fn,deps]=modules[id];fn(m,m.exports,name=>load(deps[name]));return m.exports};window.React=load(${JSON.stringify(ReactId)});window.createRoot=load(${JSON.stringify(dom)}).createRoot;window.views=Object.fromEntries(Object.entries(${JSON.stringify(ids)}).map(([k,id])=>[k,load(id)]));window.Context=load('mock:workflow').Context;`
const setup=`
const id='00000000-0000-4000-8000-000000000001',fid='00000000-0000-4000-8000-000000000002';let root;
window.qa={navigation:[],refreshes:0,calls:[],admissions:0};
const option={code:'package_2x2',category:'package',display_name:'2?2 Photo Package',description:'4 pieces',included_quantity:4,default_material:'matte',configuration:{dimensions:'2?2',components:[],add_ons:{with_name:{display_name:'With Name',amount:10,etc_seconds:1},formal_attire:{display_name:'Formal Attire',amount:20,etc_seconds:1},toga:{display_name:'Toga',amount:70,etc_seconds:1}}},rates:[{material:null,amount:50}]};
window.photo=state=>({submission_id:id,service_code:'photo_print',selected_option_code:null,selected_material:null,quantity:1,selected_add_ons:[],name_to_display:null,file:state?{id:fid,original_file_name:'photo.png',mime_type:'image/png',validation_status:state}:null,options:[option,{...option,code:'loose',category:'loose_print',display_name:'4R',included_quantity:null,rates:[{material:'matte',amount:12},{material:'glossy',amount:14}]}],photo_preferences_version:1,preferences_revision:'0'.repeat(32)});
const formNames={Registered:'PhotoPrintSetup',Guest:'GuestPhotoPrintForm',Manual:'ManualPhotoPreferences'};
function Photo({actor,state}){const [c,setC]=React.useState(photo(state));qa.foreign=()=>setC({...c,quantity:9,preferences_revision:'f'.repeat(32)});qa.action=async(name,args)=>{qa.calls.push({name,args});const input=args[1];qa.stored={...c,selected_option_code:input.optionCode??input.option_code,selected_material:input.material,quantity:input.quantity,selected_add_ons:input.addOns??input.add_ons,name_to_display:input.nameToDisplay??input.name_to_display??null,preferences_revision:String(qa.calls.length).padStart(32,'0')};return name==='saveManualConfigurationAction'?{ok:true,value:null}:{status:'success',reviewPath:'/review'}};const saved=()=>setC(qa.stored);const element=React.createElement(views[actor][formNames[actor]],{configuration:c,showPricing:true,onSaved:async()=>saved(),onPendingChange:()=>{},onDirty:()=>{}});return React.createElement(Context.Provider,{value:actor==='Manual'?null:{preferences:{},current:false,frozen:false,revision:'fixture',start:()=>true,finish:()=>{},saved,stage:()=>{},invalidate:()=>{},photoChanged:()=>{},selectionChanged:()=>{}}},element)};
function GuestAnalysis({service}){qa.action=async(name)=>{if(name==='checkGuestAnalysisServiceReadiness')return {status:'ready'};if(name==='proceedToGuestAnalysis'){qa.admissions++;return {status:'ready'}};if(name==='recoverGuestAnalysis')return false;throw Error(name)};return React.createElement(views.Upload.GuestFileUpload,{context:{submission_id:id,maximum_file_size_bytes:52428800,allowed_extensions:['pdf'],allowed_mime_types:['application/pdf'],can_upload_more:true,files:[{id:fid,original_file_name:'document.pdf',validation_status:'valid'}],pending_removals:[]},unified:true,exclusiveUploads:true,serviceCode:service,canProceedToAnalysis:true,photoReady:false,cancelAction:null})};
const originalFetch=window.fetch;
window.fetch=async(url,args)=>{if(String(url).includes('/guest/api/uploads/register')){qa.recoveryStarted=true;await new Promise(resolve=>setTimeout(resolve,250));qa.recoveryFinished=true;return new Response(JSON.stringify({recovered:false}),{headers:{'content-type':'application/json'}})}if(String(url).includes('/analysis-status')){qa.statusReads=(qa.statusReads||0)+1;return new Response(JSON.stringify({state:qa.admissions?'completed':'idle',fileSet:JSON.stringify([fid])}),{headers:{'content-type':'application/json'}})}return originalFetch(url,args)};
function ManualWorkspace(){qa.action=async(name,args)=>{qa.calls.push({name,args});if(name==='readManualLinkAction')return {ok:true,value:null};if(name==='readManualConfigurationAction')return new Promise(resolve=>qa.configurationReply=resolve);if(name==='recoverManualAnalysisAction')return false;if(name==='closeManualDraftAction')return new Promise(resolve=>qa.closeReply=resolve);throw Error('Unexpected Manual action '+name)};return React.createElement(views.Workspace.ManualOperationalWorkspace,{draft:{id,serviceCode:'book_binding',status:'draft',configurationLockedAt:null,initiatingBranchAdminId:'00000000-0000-4000-8000-000000000003'},files:[{id:fid,name:'book.pdf',validationStatus:'valid',analysisStatus:'completed',totalPages:4,message:null}],initialCost:null,initialReview:null})};
window.mount=(kind,state)=>{root?.unmount();window.qa={navigation:[],refreshes:0,calls:[],admissions:0};sessionStorage.clear();localStorage.clear();root=createRoot(document.getElementById('root'));root.render(kind==='Analysis'?React.createElement(GuestAnalysis,{service:state}):kind==='Workspace'?React.createElement(ManualWorkspace):React.createElement(Photo,{actor:kind,state}))};
window.saveButton=()=>Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Save');
`;
const source=bundle+setup;
const styles=readFileSync((await import('node:fs')).readdirSync('web/dist/customer/assets').filter(x=>x.endsWith('.css')).map(x=>'web/dist/customer/assets/'+x)[0],'utf8')
const server=createServer((_q,r)=>{r.setHeader('Content-Type','text/html');r.end('<meta name="viewport" content="width=device-width,initial-scale=1"><style>'+styles+'</style><main style="padding:14px"><section id="root" style="padding:20px;border:1px solid #ccc;max-width:1080px;margin:auto"></section></main><script>'+source+'</script>')});await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
const browserPath=[process.env.SWIFTPRESS_TEST_BROWSER,'/usr/bin/google-chrome','/usr/bin/chromium','C:/Program Files/Google/Chrome/Application/chrome.exe','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'].find(x=>x&&existsSync(x));assert.ok(browserPath)
const browser=spawn(browserPath,['--headless=new','--no-first-run','--no-default-browser-check','--remote-debugging-port=0','--user-data-dir='+mkdtempSync(join(tmpdir(),'swiftpress-config-')),'about:blank'],{stdio:['ignore','ignore','pipe'],windowsHide:true});let socket;const pending=new Map();let seq=0
try{
 let diagnostic='';const port=await new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(Error(diagnostic)),20000);browser.stderr.on('data',chunk=>{diagnostic+=chunk;const m=diagnostic.match(/DevTools listening on ws:\/\/127\.0\.0\.1:(\d+)/);if(m){clearTimeout(timer);resolve(Number(m[1]))}});browser.on('error',reject)})
 const page=await fetch(`http://127.0.0.1:${port}/json/new?http://127.0.0.1:${server.address().port}`,{method:'PUT'}).then(r=>r.json());socket=new WebSocket(page.webSocketDebuggerUrl);await new Promise(resolve=>socket.addEventListener('open',resolve,{once:true}));socket.addEventListener('message',event=>{const m=JSON.parse(event.data);if(m.id&&pending.has(m.id)){pending.get(m.id)(m);pending.delete(m.id)}})
 const call=(method,params={})=>new Promise(resolve=>{const id=++seq;pending.set(id,resolve);socket.send(JSON.stringify({id,method,params}))})
 const evaluate=async expression=>{const r=await call('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});if(r.result?.exceptionDetails)throw Error(JSON.stringify(r.result.exceptionDetails));return r.result?.result?.value}
 const until=async expression=>{for(let i=0;i<150;i++){if(await evaluate(expression))return;await new Promise(resolve=>setTimeout(resolve,40))}throw Error('Timed out: '+expression)}
 await until('typeof mount==="function"');
 const results=[];
 for(const service of ['bw_print','colored_print','book_binding']){
  await evaluate(`mount('Analysis',${JSON.stringify(service)})`);
  await until('qa.recoveryStarted&&qa.statusReads>0');
  assert.equal(await evaluate('qa.admissions'),0,'busy upload recovery must precede admission');
  await until('qa.recoveryFinished&&qa.admissions===1');
  await until('qa.refreshes>=1');
  assert.equal(await evaluate('qa.admissions'),1);results.push({scenario:'Guest automatic analysis',service,admissions:1});
 }
 for(const actor of ['Registered','Guest','Manual'])for(const state of [null,'pending']){
  await evaluate(`mount(${JSON.stringify(actor)},${JSON.stringify(state)})`);await until('!!saveButton()');
  assert.equal(await evaluate('qa.calls.length'),0,'no automatic invalid save');
  await evaluate(`document.querySelector('input[name=photo_option]').click()`);
  await until('!!saveButton()&&!saveButton().matches(":disabled")');await evaluate('saveButton().click()');
  await until('qa.calls.length===1&&saveButton()?.matches(":disabled")');
  await evaluate(`Array.from(document.querySelectorAll('label')).find(x=>x.textContent.includes('Formal Attire')).querySelector('input').click()`);
  await until('!!saveButton()&&!saveButton().matches(":disabled")');
  await evaluate(`Array.from(document.querySelectorAll('label')).find(x=>x.textContent.includes('Toga')).querySelector('input').click()`);
  assert.equal(await evaluate(`Array.from(document.querySelectorAll('label')).find(x=>x.textContent.includes('Formal Attire')).querySelector('input').checked`),false);
  assert.equal(await evaluate('document.querySelectorAll("[role=alert]").length'),0);
  await evaluate('saveButton().click()');await until('qa.calls.length===2&&saveButton()?.matches(":disabled")');
  for(const fontSize of [16,20,24])for(const width of [320,360,390,768]){
   await evaluate(`document.documentElement.style.fontSize='${fontSize}px'`);
   await call('Emulation.setDeviceMetricsOverride',{width,height:900,deviceScaleFactor:1,mobile:true});
   await evaluate('new Promise(done=>requestAnimationFrame(done))');
   assert.ok(await evaluate('document.documentElement.scrollWidth<=innerWidth'),actor+' mobile overflow');
  }
  await evaluate(`Array.from(document.querySelectorAll('label')).find(x=>x.textContent.includes('Formal Attire')).querySelector('input').click()`);
  await evaluate('qa.foreign()');await until('!!saveButton()&&!saveButton().matches(":disabled")');
  await evaluate('saveButton().click()');await until('qa.calls.length===3');
  assert.equal(await evaluate('qa.calls[2].args[1].expectedRevision'),'2'.padStart(32,'0'),'foreign props cannot adopt a new revision for unsaved edits');
  results.push({scenario:'Photo pre-validation Save, add-ons, and conflict revision',actor,state,saves:3});
 }
 await evaluate("mount('Workspace')");await until('typeof qa.configurationReply==="function"');
 await evaluate(`qa.configurationReply({ok:false,message:'Synthetic configuration unavailable'})`);
 await until(`document.body.textContent.includes('Synthetic configuration unavailable')`);
 await evaluate(`Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Leave Draft').click()`);
 await until('document.querySelector("dialog").open');
 assert.equal(await evaluate('document.querySelector("dialog").textContent.includes("Synthetic configuration unavailable")'),false);
 await evaluate(`Array.from(document.querySelector('dialog').querySelectorAll('button')).find(x=>x.textContent==='Leave Draft').click()`);
 await until('typeof qa.closeReply==="function"');
 const request=await evaluate('qa.calls.find(x=>x.name==="closeManualDraftAction").args[1]');
 await evaluate('qa.closeReply({ok:true,value:{closedAt:null}})');await until('qa.navigation.length===1');
 assert.equal(await evaluate(`localStorage.getItem('swiftpress:manual-terminal:00000000-0000-4000-8000-000000000001')`),request);
 results.push({scenario:'Manual Leave isolates feedback and retains request identity',passed:true});
 await evaluate("mount('Workspace')");await until('typeof qa.configurationReply==="function"');
 await evaluate(`Array.from(document.querySelectorAll('button')).find(x=>x.textContent==='Leave Draft').click()`);
 await until('document.querySelector("dialog").open');
 await evaluate(`Array.from(document.querySelector('dialog').querySelectorAll('button')).find(x=>x.textContent==='Leave Draft').click()`);
 await until('typeof qa.closeReply==="function"');
 await evaluate('qa.closeReply({ok:true,value:{closedAt:null}})');await until('qa.navigation.length===1');
 await evaluate("qa.configurationReply({ok:false,message:'Late configuration failure'})");
 await evaluate('new Promise(resolve=>setTimeout(resolve,100))');
 assert.equal(await evaluate("document.body.textContent.includes('Late configuration failure')"),false);
 results.push({scenario:'late configuration response cannot overwrite terminal closure',passed:true});
 console.log(JSON.stringify({actualReact:true,results}));
}finally{socket?.close();browser.kill();await new Promise(resolve=>server.close(resolve))}
