import assert from 'node:assert/strict'
import {readFileSync,existsSync,mkdtempSync} from 'node:fs'
import {createRequire} from 'node:module'
import {resolve,dirname,extname,join} from 'node:path'
import {tmpdir} from 'node:os'
import {createServer} from 'node:http'
import {spawn} from 'node:child_process'
import ts from 'typescript'
import test from 'node:test'

test('actual React: all nine document journeys save during validation, preserve changes, reject duplicate clicks and adopt validated forms', {timeout:180000}, async()=>{
const require=createRequire(import.meta.url),modules=new Map(),root=process.cwd()
const workflow=`const React=require('react');exports.Context=React.createContext(null);exports.useUnifiedOrder=()=>React.useContext(exports.Context)`
function add(file){
 if(modules.has(file))return file
 modules.set(file,{source:'',deps:{}})
 let source=file==='mock:save'?`exports.savePendingDocumentPreferences=(...args)=>window.savePreferences(...args)`:file==='mock:workflow'?workflow:file==='mock:actions'?`module.exports=new Proxy({},{get:()=> (...args)=>window.saveReady(...args)})`:file==='mock:router'?`exports.useRouter=()=>({push(){},refresh(){window.refreshes=(window.refreshes||0)+1;window.refreshOrder?.()}})`:readFileSync(file,'utf8')
 if(/\.tsx?$/.test(file))source=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
 const deps={}
 for(const [,name] of source.matchAll(/\brequire\(['"]([^'"]+)['"]\)/g)){
  let target
  if(name.endsWith('document-preferences-actions'))target='mock:save'
  else if(name==='@/web/nav')target='mock:router'
  else if(/(?:^|\/)(?:actions|operational-actions)$/.test(name))target='mock:actions'
  else if(file.endsWith('book-binding-configuration-form.tsx')&&name==='./actions')target='mock:actions'
  else if(name.startsWith('.')||name.startsWith('@/')){target=name.startsWith('@/')?resolve(root,name.slice(2)):resolve(dirname(file),name);if(!extname(target))target=['.ts','.tsx','.js'].map(x=>target+x).find(existsSync)}
  else target=require.resolve(name,{paths:[file.startsWith('mock:')?root:dirname(file)]})
  assert.ok(target,name);deps[name]=add(target)
 }
 modules.set(file,{source,deps});return file
}

const files={pending:'components/order/pending-document-preferences.tsx',book:'app/order/draft/[submissionId]/configuration/book-binding-configuration-form.tsx',guestBook:'app/guest/order/draft/[submissionId]/configuration/book-binding-form.tsx',workflow:'components/order/unified-order-workflow.tsx',registered:'app/order/draft/[submissionId]/configuration/bw-print-configuration-form.tsx',guestBw:'app/guest/order/draft/[submissionId]/configuration/bw-print-form.tsx',guestColor:'app/guest/order/draft/[submissionId]/configuration/colored-print-form.tsx',manual:'components/staff/manual-configuration-form.tsx',retention:'lib/order/use-document-preferences.ts'};
const entries=Object.fromEntries(Object.entries(files).map(([key,path])=>[key,add(resolve(root,path))]));
const ReactId=add(require.resolve('react')),dom=add(require.resolve('react-dom/client'));
const bundle=`const process={env:{NODE_ENV:'development'}};const modules={${[...modules].map(([id,m])=>`${JSON.stringify(id)}:[function(module,exports,require){\n${m.source}\n},${JSON.stringify(m.deps)}]`).join(',')}};const cache={};function load(id){if(cache[id])return cache[id].exports;const m=cache[id]={exports:{}};const [fn,deps]=modules[id];fn(m,m.exports,name=>load(deps[name]));return m.exports};window.React=load(${JSON.stringify(ReactId)});window.createRoot=load(${JSON.stringify(dom)}).createRoot;window.exportsByKey=Object.fromEntries(Object.entries(${JSON.stringify(entries)}).map(([key,id])=>[key,load(id)]));`;
const setup=`
window.actionCalls=0;window.db={};window.failure=false;window.hold=false;let root;const W=exportsByKey.workflow;
const availability=['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'].map(code=>({code,is_active:true,quantity_available:10,status:'available'}));
window.availability=availability;window.savePreferences=async(role,id,service,branch,revision,preferences)=>{window.actionCalls++;const expected=window.db[id];if(window.hold)await new Promise(resolve=>window.release=resolve);if(window.failure)return {ok:false,message:'Synthetic save failed'};if(expected.revision!==revision)return {ok:false,message:'Changed in another tab'};const result={...expected,preferences:structuredClone(preferences),revision:String(window.actionCalls+1).padStart(32,'0')};window.db[id]=result;return {ok:true,value:result}};
window.writes=[];
window.saveReady=async (id,input)=>{
 const quantity=String(input.quantity)
 window.lastInput=input
 window.writes.push(quantity)
 if(window.hold)await new Promise(resolve=>window.release=resolve)
 if(window.failure)return {status:'error',message:'Synthetic save failed'}
 const p=window.db[id].preferences
 p.copies=quantity; p.paperSize=input.paper_size
 return {status:'success',configuration:{paper_size:p.paperSize,quantity:Number(quantity),book_title_line_count:0,book_name_count:0}}
};
function Harness({role,service,id}){
 const [ready,setReady]=React.useState(false);const [cycle,setCycle]=React.useState(0);window.refreshOrder=()=>setCycle(x=>x+1);window.complete=()=>setReady(true);window.empty=()=>setReady(false);
 const contract=window.db[id],p=contract.preferences,scope={role,submissionId:id,service,context:ready&&cycle>0?{branch:contract.branch_id,files:'synthetic'}:undefined};
 const retained=exportsByKey.retention.useDocumentPreferences(role==='manual'?scope:null);
 const c={submission_id:id,service_code:service,paper_size:p.paperSize??null,paper_stock:p.paperStock??null,quantity:Number(p.copies),book_title_line_count:Number(p.titleLines??0),book_name_count:Number(p.names??0),files:[{id:'00000000-0000-4000-8000-000000000002',file_sequence:1,original_file_name:'synthetic.pdf',page_count:1}],finishing_items:p.finishingCode&&p.finishingCode!=='none'?[{finishing_code:p.finishingCode,quantity:Number(p.finishingQuantity),target_file_id:null,target_page_number:null}]:[],finishing_availability:availability};
 const Pending=exportsByKey.pending.PendingDocumentPreferences;
 if(role==='manual')return !ready?React.createElement(Pending,{actor:role,id,service,contract,staged:retained.preferences,onStage:retained.stage,onSaved:()=>retained.clear(),disabled:!retained.ready}):retained.ready?React.createElement(exportsByKey.manual.ManualConfigurationForm,{configuration:c,pages:[],initialPreferences:retained.preferences,onStage:retained.stage,analysisComplete:false,hasSavedConfiguration:true,onSaved(){},onBack(){},onPendingChange(){},onDirty(){}}):null;
 const Form=service==='book_binding'?(role==='registered'?exportsByKey.book.BookBindingConfigurationForm:exportsByKey.guestBook.GuestBookBindingForm):role==='registered'?exportsByKey.registered.BwPrintConfigurationForm:service==='bw_print'?exportsByKey.guestBw.GuestBwPrintForm:exportsByKey.guestColor.GuestColoredPrintForm;
 return React.createElement(W.UnifiedOrderWorkflow,{documentScope:scope,revision:JSON.stringify([ready,cycle]),hasSavedConfiguration:!!p.paperSize},ready?React.createElement(W.UnifiedAutoConfiguration,{explicitSave:true},React.createElement(Form,{initialConfiguration:c,configuration:c,blankPageKeys:[],printablePageKeys:[]})):React.createElement(Pending,{actor:role,id,service,contract}));
}
window.mount=(role,service,id)=>{if(!window.db[id])window.db[id]={submission_id:id,branch_id:'00000000-0000-4000-8000-000000000003',service_code:service,preferences:service==='book_binding'?{copies:'1',titleLines:'0',names:'0'}:{copies:'1',finishingCode:'none',finishingQuantity:'1',...(service==='colored_print'?{paperStock:null}:{})},revision:'0'.repeat(32),finishing_availability:service==='book_binding'?null:availability};root?.unmount();root=createRoot(document.getElementById('root'));root.render(React.createElement(Harness,{role,service,id}))};
window.saveButton=()=>[...document.querySelectorAll('button')].find(x=>x.textContent==='Save'||x.textContent.startsWith('Saving'));
window.choosePaper=()=>[...document.querySelectorAll('button')].find(x=>x.textContent==='A4').click();
window.changeCopies=()=>document.querySelector('button[aria-label="Increase copies"]').click();
`;
const source=bundle+setup;
const server=createServer((_q,r)=>{r.setHeader('Content-Type','text/html');r.end('<div id="root"></div><script>'+source+'</script>')});await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
const browserPath=[process.env.SWIFTPRESS_TEST_BROWSER,'/usr/bin/google-chrome','/usr/bin/chromium','C:/Program Files/Google/Chrome/Application/chrome.exe','C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe'].find(x=>x&&existsSync(x));assert.ok(browserPath)
const browser=spawn(browserPath,['--headless=new','--no-first-run','--no-default-browser-check','--remote-debugging-port=0','--user-data-dir='+mkdtempSync(join(tmpdir(),'swiftpress-config-')),'about:blank'],{stdio:['ignore','ignore','pipe'],windowsHide:true});let socket;const pending=new Map();let seq=0
try{
 let diagnostic='';const port=await new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(Error(diagnostic)),30000);browser.stderr.on('data',chunk=>{diagnostic+=chunk;const m=diagnostic.match(/DevTools listening on ws:\/\/127\.0\.0\.1:(\d+)/);if(m){clearTimeout(timer);resolve(Number(m[1]))}});browser.on('error',reject)})
 const page=await fetch(`http://127.0.0.1:${port}/json/new?http://127.0.0.1:${server.address().port}`,{method:'PUT'}).then(r=>r.json());socket=new WebSocket(page.webSocketDebuggerUrl);await new Promise(resolve=>socket.addEventListener('open',resolve,{once:true}));socket.addEventListener('message',event=>{const m=JSON.parse(event.data);if(m.id&&pending.has(m.id)){pending.get(m.id)(m);pending.delete(m.id)}})
 const call=(method,params={})=>new Promise(resolve=>{const id=++seq;pending.set(id,resolve);socket.send(JSON.stringify({id,method,params}))})
 const evaluate=async expression=>{const r=await call('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});if(r.result?.exceptionDetails)throw Error(JSON.stringify(r.result.exceptionDetails));return r.result?.result?.value}
 const until=async expression=>{for(let i=0;i<500;i++){if(await evaluate(expression))return;await new Promise(resolve=>setTimeout(resolve,40))}throw Error('Timed out: '+expression+' '+JSON.stringify(await evaluate('({text:document.getElementById("root").innerText,storage:Object.fromEntries(Object.entries(sessionStorage)),db,actions:actionCalls})')))}

 await until('typeof mount === "function"');

 const results=[];
 for(const role of ['registered','guest','manual'])for(const service of ['bw_print','colored_print','book_binding']){
  const id='00000000-0000-4000-8000-'+String(results.length+501).padStart(12,'0');
  await evaluate(`mount(${JSON.stringify(role)},${JSON.stringify(service)},${JSON.stringify(id)})`);
  if(role==='registered'){
    await until('!!document.querySelector("#unified-staged-copies")&&!document.querySelector("fieldset[disabled]")')
    assert.equal(await evaluate('!!saveButton()'),false)
    const before=await evaluate('actionCalls')
    await evaluate('choosePaper()')
    await evaluate('changeCopies()')
    await until(`db[${JSON.stringify(id)}].preferences.copies==="2"&&document.body.innerText.includes("Preferences saved")`)
    assert.equal(await evaluate('actionCalls'),before+1)
    await evaluate('window.failure=true;changeCopies()')
    await until('!!document.querySelector("[role=alert]")')
    assert.equal(await evaluate('document.querySelector("#unified-staged-copies").value'),'3')
    await evaluate(`window.failure=false;window.hold=true;[...document.querySelectorAll("button")].find(x=>x.textContent==="Retry").click()`)
    await until('document.body.innerText.includes("Saving preferences")')
    assert.equal(await evaluate('!!saveButton()'),false)
    await evaluate('window.hold=false;release()')
    await until('document.body.innerText.includes("Preferences saved")')
    assert.equal(await evaluate('actionCalls'),before+3)
  }else{
  await until('!!saveButton()&&!document.querySelector("fieldset[disabled]")');
  assert.equal(await evaluate('saveButton().disabled'),true);
  await evaluate('choosePaper()');await until('!saveButton().disabled');
  await evaluate('changeCopies()');await until('document.querySelector("#unified-staged-copies").value==="2"');
  const before=await evaluate('actionCalls');
  await evaluate('saveButton().click()');await until('saveButton()?.disabled&&saveButton()?.textContent==="Save"');
  assert.equal(await evaluate('actionCalls'),before+1);
  assert.equal(await evaluate(`db[${JSON.stringify(id)}].preferences.copies`),'2');
  await evaluate('changeCopies()');await until('!saveButton().disabled');
  await evaluate('window.failure=true;saveButton().click()');await until('!!document.querySelector("[role=alert]")');
  assert.equal(await evaluate('saveButton().disabled'),false);
  assert.equal(await evaluate('document.querySelector("#unified-staged-copies").value'),'3');
  await evaluate('window.failure=false;window.hold=true;saveButton().click()');await until('saveButton().textContent.startsWith("Saving")');
  const inflight=await evaluate('actionCalls');await evaluate('saveButton().click()');assert.equal(await evaluate('actionCalls'),inflight);
  await evaluate('window.hold=false;release()');await until('saveButton()?.disabled&&saveButton()?.textContent==="Save"');
  }
  await evaluate('complete()');
  if(role==='registered') await until('document.body.innerText.includes("Preferences saved")')
  else await until('!!document.querySelector("button[type=submit]")');
  const savedCopies=await evaluate('document.querySelector("input[id$=copies],#manual-print-quantity,input[name=quantity]")?.value');
  assert.equal(savedCopies,'3');
  if(role==='registered'){
    await evaluate('window.writes=[];window.hold=true;window.control=document.querySelector("input[id$=copies],input[name=quantity]");window.more=()=>control.parentElement.querySelectorAll("button")[1].click()')
    await evaluate('more()');await until('control.value==="4"')
    await evaluate('more()');await until('writes.length===1')
    await evaluate('more()');await until('control.value==="6"')
    assert.deepEqual(await evaluate('writes'),['5'])
    await evaluate('window.hold=false;release()')
    await until('writes.length===2&&document.body.innerText.includes("Preferences saved")')
    assert.deepEqual(await evaluate('writes'),['5','6'])
    assert.equal(await evaluate('control.isConnected && control.value==="6"'),true)
    assert.equal(await evaluate(`db[${JSON.stringify(id)}].preferences.copies`),'6')
    if(service!=='book_binding'){
      await evaluate(`window.stock=availability.find(r=>r.code==='folder_short');window.stock.quantity_available=1;
        window.finish=document.querySelector('select:has(option[value=folder])');finish.value='folder';finish.dispatchEvent(new Event('change',{bubbles:true}))`)
      await until('!!document.querySelector("input[name=folder_quantity]")')
      await evaluate(`{const q=document.querySelector('input[name=folder_quantity]');Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(q,'2');q.dispatchEvent(new Event('input',{bubbles:true}))}`)
      await until('document.body.innerText.includes("Only 1 available")')
      await new Promise(resolve=>setTimeout(resolve,500))
      assert.equal(await evaluate('writes.length'),2)
      await evaluate(`stock.quantity_available=10;finish.value='none';finish.dispatchEvent(new Event('change',{bubbles:true}))`)
      await until('document.body.innerText.includes("Preferences saved")')
    }
    if(service==='bw_print'){
      await evaluate('window.failure=true;more()')
      await until('document.body.innerText.includes("Retry")')
      await new Promise(resolve=>setTimeout(resolve,550))
      assert.equal(await evaluate('writes.length'),3)
      await evaluate('window.failure=false;document.querySelector("button[type=submit]").click()')
      await until('writes.length===4&&document.body.innerText.includes("Preferences saved")')
    }
  }
  results.push({role,service,saveBeforeValidation:true,disabledAfterSave:true,reEnabledAfterChange:true,failedSaveRetainsEdits:true,duplicateClickRejected:true,validatedFormRetainsSavedCopies:true});
 }
 for (const service of ['bw_print','colored_print','book_binding']) {
   const id='00000000-0000-4000-8000-000000000'+String(801+['bw_print','colored_print','book_binding'].indexOf(service))
   await evaluate(`window.writes=[];window.hold=false;window.failure=false;mount('registered',${JSON.stringify(service)},${JSON.stringify(id)})`)
   await until('!!document.querySelector("#unified-staged-copies")&&!document.querySelector("fieldset[disabled]")')
   assert.equal(await evaluate('[...document.querySelectorAll("button")].find(b=>b.textContent==="Short").getAttribute("aria-pressed")'),'true')
   const before=await evaluate('actionCalls')
   await new Promise(resolve=>setTimeout(resolve,450))
   assert.equal(await evaluate('actionCalls'),before)
   await evaluate('complete()')
   await new Promise(resolve=>setTimeout(resolve,520))
   assert.deepEqual(await evaluate('writes'),[])
   await evaluate('refreshOrder()')
   await until('writes.length===1')
   const input=await evaluate('lastInput')
   assert.equal(input.paper_size,'short')
   assert.equal(Number(input.quantity),1)
   if (service !== 'book_binding') assert.equal(input.finishing_code,'none')
   await new Promise(resolve=>setTimeout(resolve,500))
   assert.deepEqual(await evaluate('writes'),['1'])
 }
 console.log(JSON.stringify({browser:'Chromium',actualReact:true,journeys:results}));
}finally{socket?.close();browser.kill();await new Promise(resolve=>server.close(resolve))}

})
