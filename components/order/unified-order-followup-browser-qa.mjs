// Actual Chromium + production React components; synthetic server responses only.
// Run in an isolated runner with SWIFTPRESS_BROWSER_QA_TOOLS pointing to QA-only node_modules.
import assert from 'node:assert/strict'
import { createServer } from 'node:http'
import { resolve } from 'node:path'
import { pathToFileURL } from 'node:url'
import { fixture, id, root } from './unified-order-fixtures.mjs'

const tools = process.env.SWIFTPRESS_BROWSER_QA_TOOLS
assert.ok(tools, 'QA-only tools directory required')
const { build } = await import(pathToFileURL(resolve(tools, 'esbuild/lib/main.js')).href)
const { chromium, expect } = await import(pathToFileURL(resolve(tools, '@playwright/test/index.mjs')).href)

const actionNames = [
  'proceedBookBindingSubmission', 'saveRegisteredCustomerBwPrintConfiguration',
  'saveRegisteredCustomerColoredPrintConfiguration', 'saveRegisteredCustomerBookBindingConfiguration',
  'saveGuestBwPrintConfiguration', 'saveGuestBwPrintConfigurationInline',
  'saveGuestColoredPrintConfiguration', 'saveGuestColoredPrintConfigurationInline',
  'saveGuestBookBindingConfiguration', 'saveGuestBookBindingConfigurationInline',
  'issueManualFileAction', 'registerManualFileAction', 'recoverManualFilesAction',
  'cancelManualUploadAction', 'issueManualLinkAction', 'readManualLinkAction',
  'validateManualFileAction', 'readManualFilesAction', 'readManualConfigurationAction',
  'requestManualAnalysisAction', 'recoverManualAnalysisAction', 'lockManualQuoteAction',
  'readManualPaymentAction', 'readManualLockedConfigurationAction', 'closeManualDraftAction',
  'saveManualConfigurationAction', 'confirmManualPaymentAction',
]
const entry = `
import React, {useState} from "react";
import {createRoot} from "react-dom/client";
import {UnifiedOrderWorkflow, UnifiedPendingPreferences, UnifiedAutoConfiguration, UnifiedOrderCost} from "./components/order/unified-order-workflow";
import {BwPrintConfigurationForm} from "./app/order/draft/[submissionId]/configuration/bw-print-configuration-form";
import {BookBindingConfigurationForm} from "./app/order/draft/[submissionId]/configuration/book-binding-configuration-form";
import {GuestBwPrintForm} from "./app/guest/order/draft/[submissionId]/configuration/bw-print-form";
import {GuestColoredPrintForm} from "./app/guest/order/draft/[submissionId]/configuration/colored-print-form";
import {GuestBookBindingForm} from "./app/guest/order/draft/[submissionId]/configuration/book-binding-form";
import {ManualOperationalWorkspace} from "./components/staff/manual-operational-workspace";
import {ManualUploadPortal} from "./components/staff/manual-upload-portal";
const f=window.__fixture, role=f.role, service=f.service;
window.__qa={refreshRequests:0,holdRefresh:false};
function Customer(){
  const [ready,setReady]=useState(f.ready),[revision,setRevision]=useState(0);
  window.__qa.complete=()=>{setReady(true);setRevision(n=>n+1)};
  window.__qa.commitRead=()=>setRevision(n=>n+1);
  const c=f.configuration;
  const form=role==="registered"?(service==="book_binding"?<BookBindingConfigurationForm initialConfiguration={c}/>:<BwPrintConfigurationForm initialConfiguration={c} blankPageKeys={[]} printablePageKeys={[]}/>):service==="book_binding"?<GuestBookBindingForm configuration={c}/>:service==="colored_print"?<GuestColoredPrintForm configuration={c} printablePageKeys={[]}/>:<GuestBwPrintForm configuration={c} blankPageKeys={[]} printablePageKeys={[]}/>;
  return <UnifiedOrderWorkflow revision={String(revision)} documentScope={{role,submissionId:c.submission_id,service}}>
    {ready?<UnifiedAutoConfiguration explicitSave>{form}</UnifiedAutoConfiguration>:<UnifiedPendingPreferences service={service}/>}
    <UnifiedOrderCost payable={ready} submissionId={c.submission_id} service={service}><p>Fixture quote</p></UnifiedOrderCost>
  </UnifiedOrderWorkflow>
}
const tree=role==="portal"?<ManualUploadPortal capabilityId={f.capabilityId}/>:role==="manual"?<ManualOperationalWorkspace draft={f.draft} files={f.files} initialCost={null} initialReview={null}/>:<Customer/>;
createRoot(document.getElementById("root")).render(tree);
`.trim()
const bundle = await build({
  stdin: { contents: entry, loader: 'tsx', resolveDir: root, sourcefile: 'followup-browser-fixture.tsx' },
  bundle: true, write: false, platform: 'browser', format: 'iife', jsx: 'automatic',
  define: { 'process.env.NODE_ENV': '"production"' },
  plugins: [{
    name: 'strict-fixture-boundaries',
    setup(plugin) {
      plugin.onResolve({filter:/^next\/(navigation|link|image)$/}, args=>({path:args.path,namespace:'fixture'}))
      plugin.onResolve({filter:/(^|\/)(actions|operational-actions)$/}, args=>{
        const target=resolve(args.resolveDir,args.path)
        if(target.startsWith(resolve(root,'app')+'/'))return {path:'actions',namespace:'fixture'}
      })
      plugin.onLoad({filter:/.*/,namespace:'fixture'}, args=>{
        let contents
        if(args.path==='actions')contents=actionNames.map(name=>'export async function '+name+'(...args){return await call("'+name+'",args)}').join('\n')+'\nasync function call(name,args){const result=await fetch("/qa-action",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({name,args:args.map(a=>a instanceof FormData?Object.fromEntries(a):a)})});if(!result.ok)throw Error("Unexpected fixture action "+name);return result.json()}'
        else if(args.path==='next/navigation')contents='const router={refresh(){window.__qa.refreshRequests++;if(!window.__qa.holdRefresh)queueMicrotask(()=>window.__qa.commitRead?.())},push(){throw Error("Unexpected navigation")},replace(){throw Error("Unexpected navigation")}};export const useRouter=()=>router;'
        else if(args.path==='next/link')contents='import React from "react";export default function Link({href,children,...props}){return React.createElement("a",{href,...props},children)}'
        else contents='import React from "react";export default function Image({unoptimized,priority,...props}){return React.createElement("img",props)}'
        return {contents,loader:'js',resolveDir:root}
      })
    }
  }]
})
const script=bundle.outputFiles[0].text
const capability=id(40), attempt=id(41), branch=id(3), token='a'.repeat(64)
let state, origin
function reset(role,service) {
  const data=fixture(service)
  const configuration={...data.configuration,finishing_availability:null,paper_size:'long'}
  state={role,service,configuration,files:[],saves:[],reads:0,admissions:0,locks:0,issued:false,upload:null}
}
const ok=value=>({ok:true,value})
function currentFile(status=null){return {id:id(2),name:'fixture.pdf',validationStatus:'valid',analysisStatus:status,totalPages:status==='completed'?1:null,message:null}}
function link(){return {capabilityId:capability,token,expiresAt:new Date(Date.now()+60_000).toISOString(),databaseNow:new Date().toISOString()}}
function cost(){return {locked:false,total:24,items:[{id:'fixture',description:'Fixture cost',quantity:2,amount:24}]}}
function issue(name,mime,size){state.upload={name,mime,size};return {protocol:1,attempt_id:attempt,ticket:token,path:'manual/'+branch+'/'+id(1)+'/1/'+attempt,size_bytes:size,mime_type:mime,upload_url:origin+'/v1/draft-uploads/'+attempt}}
function action(name,args){
  if(name==='readManualFilesAction'){state.reads++;return ok(state.files)}
  if(name==='recoverManualAnalysisAction')return null
  if(name==='readManualLinkAction')return ok(state.issued?link():null)
  if(name==='issueManualLinkAction'){state.issued=true;return ok(link())}
  if(name==='issueManualFileAction')return ok(issue(args[1],args[2],args[3]))
  if(name==='registerManualFileAction'){state.files=[currentFile()];return ok({})}
  if(name==='requestManualAnalysisAction'){assert.equal(state.files[0]?.analysisStatus,null);state.admissions++;state.files=[currentFile('queued')];return ok({files:state.files,notice:null})}
  if(name==='readManualConfigurationAction'){assert.equal(state.files[0]?.analysisStatus,'completed');return ok({configuration:state.configuration,pages:[{file_id:id(2),page_number:1,is_blank:false}]})}
  if(name==='saveManualConfigurationAction'){state.saves.push(args[1]);return ok(cost())}
  if(name.startsWith('saveRegisteredCustomer')){state.saves.push(args[1]);return {status:'success',configuration:{...state.configuration,...args[1]}}}
  if(name.startsWith('saveGuest')&&name.endsWith('Inline')){state.saves.push(args[1]);return {status:'accepted'}}
  throw Error('Unexpected fixture action: '+name)
}
const server=createServer(async(req,res)=>{
  try{
    const url=new URL(req.url,origin)
    const json=value=>{res.setHeader('Content-Type','application/json');res.end(JSON.stringify(value))}
    if(url.pathname==='/bundle.js'){res.setHeader('Content-Type','text/javascript');res.end(script);return}
    if(req.method==='GET'){
      const role=url.pathname.startsWith('/manual-intake/')?'portal':state.role
      const f={role,service:state.service,configuration:state.configuration,ready:url.searchParams.get('ready')==='1',capabilityId:capability,draft:{id:id(1),serviceCode:state.service,status:'draft',configurationLockedAt:null},files:state.files}
      res.setHeader('Content-Type','text/html')
      res.end('<!doctype html><html><meta charset="utf-8"><div id="root"></div><script>window.__fixture='+JSON.stringify(f).replaceAll('<','\\u003c')+'</script><script src="/bundle.js"></script></html>');return
    }
    const parts=[];for await(const chunk of req)parts.push(chunk)
    if(url.pathname==='/v1/draft-uploads/'+attempt&&req.method==='PUT'){assert.equal(Buffer.concat(parts).length,state.upload.size);return json({protocol:1,attempt_id:attempt,status:'accepted'})}
    const body=JSON.parse(Buffer.concat(parts).toString())
    if(url.pathname==='/qa-action')return json(action(body.name,body.args))
    if(url.pathname.endsWith('/exchange')){assert.equal(body.token,token);return json({ok:true})}
    if(url.pathname.endsWith('/operations')){
      if(body.operation==='context')return json(ok({submissionId:id(1),branchId:branch,extensions:['pdf'],maximumBytes:1000000}))
      if(body.operation==='issue')return json(ok(issue(body.name,body.mime,body.size)))
      if(body.operation==='register'){state.files=[currentFile()];return json(ok({registered:true,validation:'valid'}))}
    }
    throw Error('Unexpected fixture route')
  }catch(error){console.error(error.message);res.statusCode=500;res.end('{}')}
})
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve))
origin='http://127.0.0.1:'+server.address().port
const browser=await chromium.launch({headless:true})
const failures=[]
async function journey(name,task){
  const context=await browser.newContext()
  await context.route('**/*',route=>new URL(route.request().url()).origin===origin?route.continue():route.abort())
  const page=await context.newPage()
  page.setDefaultTimeout(8000)
  const errors=[]
  page.on('pageerror',error=>errors.push(error.message))
  try{await task(page,context);assert.deepEqual(errors,[]);console.log('PASS '+name)}
  catch(error){failures.push(name);console.error('FAIL '+name+': '+error.message);if(errors.length)console.error(errors.join('\n'))}
  finally{await context.close()}
}
const services=['bw_print','colored_print','book_binding']
const paperStock=page=>page.locator('select:has(option[value="c2s_matte_150"])')
async function stage(page,service){
  if(service==='colored_print'){
    await paperStock(page).selectOption('c2s_matte_150')
    await page.getByRole('button',{name:'A5',exact:true}).click()
  }else await page.getByRole('button',{name:'A4',exact:true}).click()
  await page.getByLabel('Copies',{exact:true}).fill('3')
  if(service==='book_binding'){
    await page.getByLabel('Title Lines on Cover',{exact:true}).fill('0')
    await page.getByLabel('Names on Cover',{exact:true}).fill('2')
  }
}
async function checkReady(page,role,service){
  const size=service==='colored_print'?'A5':'A4'
  if(role==='manual')await expect(page.getByRole('button',{name:size,exact:true})).toHaveAttribute('aria-pressed','true')
  else await expect(page.getByRole('radio',{name:size,exact:true})).toBeChecked()
  await expect(page.getByLabel('Copies',{exact:true})).toHaveValue('3')
  if(service==='colored_print'){
    if(role==='manual')await expect(paperStock(page)).toHaveValue('c2s_matte_150')
    else await expect(page.getByRole('button',{name:/C2S Matte/})).toHaveAttribute('aria-pressed','true')
  }
  if(service==='book_binding'){
    await expect(page.getByLabel('Title Lines on Cover',{exact:true})).toHaveValue('0')
    await expect(page.getByLabel('Names on Cover',{exact:true})).toHaveValue('2')
  }
}
function checkSaved(service){
  assert.equal(state.saves.length,1)
  const value=state.saves[0]
  assert.equal(Number(value.quantity),3)
  assert.equal(value.paper_size,service==='colored_print'?'a5':'a4')
  if(service==='colored_print')assert.equal(value.paper_stock,'c2s_matte_150')
  if(service==='book_binding'){assert.equal(Number(value.book_title_line_count),0);assert.equal(Number(value.book_name_count),2)}
}
try{
  for(const role of ['registered','guest'])for(const service of services)await journey(role+' '+service,async page=>{
    reset(role,service)
    await page.goto(origin)
    await stage(page,service)
    assert.equal(state.saves.length,0)
    await expect(page.getByRole('button',{name:'Proceed to Payment'})).toBeDisabled()
    // Analysis completion in place, then reload the same draft.
    await page.evaluate(()=>window.__qa.complete())
    await checkReady(page,role,service)
    await page.goto(origin+'/?ready=1')
    await checkReady(page,role,service)
    const proceed=page.getByRole('button',{name:'Proceed to Payment'})
    await expect(proceed).toBeDisabled()
    assert.equal(state.saves.length,0)
    await page.evaluate(()=>{window.__qa.holdRefresh=true;window.__qa.refreshRequests=0})
    await page.getByRole('button',{name:'Save',exact:true}).click()
    await expect.poll(()=>state.saves.length).toBe(1)
    checkSaved(service)
    await expect.poll(()=>page.evaluate(()=>window.__qa.refreshRequests)).toBeGreaterThan(0)
    await expect(proceed).toBeDisabled() // No newer authoritative read yet.
    await page.evaluate(()=>window.__qa.commitRead())
    await expect(proceed).toBeEnabled()
    await page.getByLabel('Copies',{exact:true}).fill('4')
    await expect(proceed).toBeDisabled()
    await page.evaluate(()=>window.__qa.commitRead())
    await expect(proceed).toBeDisabled() // Old Save/read cannot clear latest edit.
    assert.equal(state.saves.length,1)
  })
  for(const service of services)for(const mode of ['direct','customer-link'])await journey('manual '+service+' '+mode,async(page,context)=>{
    reset('manual',service)
    await page.goto(origin)
    await stage(page,service)
    const payment=page.getByRole('button',{name:'Lock & Proceed'})
    await expect(payment).toBeDisabled()
    const file={name:'fixture.pdf',mimeType:'application/pdf',buffer:Buffer.from('%PDF-1.4 synthetic QA fixture')}
    if(mode==='direct')await page.locator('input[type=file]').setInputFiles(file)
    else{
      await page.getByLabel('Customer QR / Browser Link').check()
      await page.getByRole('button',{name:'Show customer QR / link'}).click()
      const link=page.getByRole('link',{name:'Open customer upload link'})
      await expect(link).toBeVisible()
      const customer=await context.newPage()
      await customer.goto(await link.getAttribute('href'))
      await customer.locator('input[type=file]').setInputFiles(file)
      await customer.getByRole('button',{name:'Send file to staff'}).click()
      await expect(customer.getByText('Your file was received and passed validation.')).toBeVisible()
      // Do not refocus the staff tab: prove the timer, not a focus event, observes intake.
      await expect.poll(()=>state.admissions,{timeout:35000}).toBe(1)
      await customer.close()
    }
    await expect.poll(()=>state.admissions,{timeout:35000}).toBe(1)
    assert.equal(state.saves.length,0)
    await expect(payment).toBeDisabled()
    state.files=[currentFile('completed')]
    await expect(page.getByRole('button',{name:'Save',exact:true})).toBeVisible({timeout:20000})
    await checkReady(page,'manual',service)
    await expect(payment).toBeDisabled()
    await page.getByRole('button',{name:'Save',exact:true}).click()
    await expect(payment).toBeEnabled()
    checkSaved(service)
    await page.getByLabel('Copies',{exact:true}).fill('4')
    await expect(payment).toBeDisabled()
    assert.equal(state.admissions,1)
    assert.equal(state.saves.length,1)
  })
  assert.deepEqual(failures,[],'Browser lifecycle failures')
}finally{await browser.close();await new Promise(resolve=>server.close(resolve))}
console.log('PASS 12 browser journeys (six customer forms, six Manual intake variants); synthetic server only')
