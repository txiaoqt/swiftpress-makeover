// Genuine local browser/Auth/Storage/validator boundaries; no production settings.
import assert from 'node:assert/strict'
import { createHash, randomBytes, randomUUID } from 'node:crypto'
import { spawn, spawnSync } from 'node:child_process'
import { readFileSync, writeFileSync, mkdirSync, openSync } from 'node:fs'
import { resolve } from 'node:path'
import { createConnection } from 'node:net'
import { createClient } from '@supabase/supabase-js'
import { createServerClient } from '@supabase/ssr'

const root=process.cwd(), target='swiftpress-srpc-closure-8754d8a'
const output=resolve(root,'qa-local-evidence/srpc/closure/browser')
mkdirSync(output,{recursive:true})
const privateConfig=JSON.parse(readFileSync('node_modules/.cache/srpc-closure/private.json'))
const origin='http://127.0.0.1:4173', api='http://127.0.0.1:58481'
const results={startedAt:new Date().toISOString(),mockedActions:false,brokerVerified:false,uploadMode:'baseline legacy-compatible; database readiness gates unchanged',checks:[],journeys:[]}
const save=()=>writeFileSync(resolve(output,'results.json'),JSON.stringify(results,null,2))
// Include failures before server/browser creation rather than retaining an old run.
process.on('uncaughtExceptionMonitor',error=>{results.failure={message:error.message};save()})
const q=value=>"'"+value.replaceAll("'","''")+"'"
function sql(source) {
  const result=spawnSync('docker',['exec','-i',target,'psql','-U','postgres','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1'],{input:source,encoding:'utf8',windowsHide:true})
  assert.equal(result.status,0,result.stderr?.slice(-1500)); return result.stdout.trim()
}
const expect=(result,label)=>{assert.ok(!result.error,label+': '+(result.error?.code??'')+' '+(result.error?.message??''));return result.data}
const auth={auth:{persistSession:false,autoRefreshToken:false}}
const admin=createClient(api,privateConfig.service_key,auth)
const fixturePath=resolve(root,'node_modules/.cache/srpc-closure/browser-fixture.json')
let fixture
try {fixture=JSON.parse(readFileSync(fixturePath))} catch {
  const password=randomBytes(24).toString('base64url')+'Aa9!', email='srpc-'+randomUUID()+'@example.invalid'
  const user=expect(await admin.auth.admin.createUser({email,password,email_confirm:true,role:'authenticated'}),'local Auth admin creation').user
  sql(`INSERT INTO public.profiles(id,full_name,role,is_active) VALUES(${q(user.id)},'SRPC browser customer','customer',true)`)
  const branch=sql("SELECT b.id FROM public.branches b WHERE b.is_active AND b.staff_onboarding->>'state'='completed' ORDER BY b.id LIMIT 1")
  assert.match(branch,/^[a-f0-9-]{36}$/)
  fixture={email,password,id:user.id,branch}
  writeFileSync(fixturePath,JSON.stringify(fixture))
}
const customer=createClient(api,privateConfig.anon_key,auth)
expect(await admin.auth.admin.updateUserById(fixture.id,{role:'authenticated'}),'explicit QA Auth role')
const session=expect(await customer.auth.signInWithPassword({email:fixture.email,password:fixture.password}),'actual password sign-in').session
assert.equal(expect(await customer.rpc('current_user_role'),'current active role'),'customer')
if(!fixture.submission) {
  fixture.submission=expect(await customer.rpc('create_registered_customer_submission',{p_branch_id:fixture.branch,p_service_code:'colored_print'}),'protected Colored draft creation')
  writeFileSync(fixturePath,JSON.stringify(fixture))
}
results.checks.push({name:'Actual Auth and protected Colored submission',passed:true})
save()

function pdf(label) {
  const content=`BT /F1 14 Tf 40 720 Td (${label}) Tj ET`
  const objects=['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Count 1 /Kids [4 0 R] >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 3 0 R >> >> /Contents 5 0 R >>',
    `<< /Length ${content.length} >>\nstream\n${content}\nendstream`]
  let s='%PDF-1.4\n';const offsets=[0]
  objects.forEach((body,i)=>{offsets.push(Buffer.byteLength(s));s+=`${i+1} 0 obj\n${body}\nendobj\n`})
  const start=Buffer.byteLength(s)
  return s+`xref\n0 ${objects.length+1}\n0000000000 65535 f \n`+offsets.slice(1).map(n=>String(n).padStart(10,'0')+' 00000 n \n').join('')+`trailer\n<< /Size ${objects.length+1} /Root 1 0 R >>\nstartxref\n${start}\n%%EOF\n`
}
for(let n=1;n<=2;n++) writeFileSync(resolve(output,`sequential-${n}.pdf`),pdf('SRPC genuine synthetic document '+n))
const environment=Object.fromEntries(Object.entries(process.env).filter(([key])=>['PATH','Path','SYSTEMROOT','SystemRoot','WINDIR','windir','TEMP','TMP','USERPROFILE','APPDATA','LOCALAPPDATA','ProgramFiles','ProgramFiles(x86)','COMSPEC','ComSpec','PATHEXT'].includes(key)))
Object.assign(environment,{NEXT_TELEMETRY_DISABLED:'1',NEXT_PUBLIC_SUPABASE_URL:api,NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:privateConfig.anon_key,
  SUPABASE_SERVICE_ROLE_KEY:privateConfig.service_key,NEXT_PUBLIC_SITE_URL:origin,SWIFTPRESS_MANUAL_LINK_KEY:randomBytes(32).toString('hex'),
  SWIFTPRESS_FILE_VALIDATOR_URL:'http://127.0.0.1:58491',SWIFTPRESS_VALIDATOR_SHARED_SECRET:privateConfig.validator_secret,
  SWIFTPRESS_FILE_ANALYZER_URL:'http://127.0.0.1:58492',SWIFTPRESS_AFA_SHARED_SECRET:privateConfig.analyzer_secret,
  SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED:'false',SWIFTPRESS_DRAFT_UPLOAD_ORIGIN:'http://127.0.0.1:58491',
  SWIFTPRESS_REGISTERED_DRAFT_LIFECYCLE_ENABLED:'false',SWIFTPRESS_DRAFT_WRITE_TRACKING_ENABLED:'false'})
let app,browser,socket
try {
  const log=openSync(resolve(output,'app.log'),'a')
  const build=JSON.parse(readFileSync(resolve(output,'../build-runtime.json')))
  assert.equal(build.exit_code,0,'Use the successful actual-QA configured production artifact')
  assert.equal(build.build_id,readFileSync('.edge/preview-id','utf8').trim(),'Preserve verified artifact identity')
  assert.equal(build.public_config_sha256,createHash('sha256').update(JSON.stringify([api,privateConfig.anon_key,origin])).digest('hex'),'Require the exact isolated public configuration')
  for(const entry of build.runtime_source_hashes) assert.equal(createHash('sha256').update(readFileSync(entry.file)).digest('hex'),entry.sha256,'Never reuse a build after runtime source changes')
  app=spawn(process.execPath,['node_modules/deno/bin.cjs', 'run', '--no-config', '--no-lock', '--allow-net', '--allow-read=web/dist,.edge', '--allow-env', 'web/start.mjs', 'customer'],{cwd:root,windowsHide:true,stdio:['ignore',log,log],env:environment})
  let serverReady=false
  // Readiness establishes the listener only. The fresh authenticated browser
  // navigation below verifies HTTP rendering; favicon compilation is no gate.
  for(let n=0;n<120;n++) {
    serverReady=await new Promise(resolve=>{const probe=createConnection({host:'127.0.0.1',port:4173});probe.setTimeout(1000);const done=ok=>{probe.destroy();resolve(ok)};probe.once('connect',()=>done(true));probe.once('error',()=>done(false));probe.once('timeout',()=>done(false))})
    if(serverReady)break
    await new Promise(r=>setTimeout(r,500))
  }
  assert.ok(serverReady,'Production QA server did not become ready; no browser workflow attempted')
  browser=spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',['--headless','--disable-gpu','--no-sandbox','--no-first-run','--disable-background-networking','--disable-extensions','--remote-debugging-port=19476','--remote-debugging-address=127.0.0.1',`--user-data-dir=${resolve(root,'node_modules/.cache/srpc-closure/chrome-profile')}`,'about:blank'],{windowsHide:true,stdio:'ignore'})
  let page
  for(let n=0;n<40;n++) {try{page=(await(await fetch('http://127.0.0.1:19476/json/list')).json()).find(t=>t.type==='page');if(page)break}catch{} await new Promise(r=>setTimeout(r,250))}
  assert.ok(page,'Chrome CDP page')
  socket=new WebSocket(page.webSocketDebuggerUrl)
  await new Promise((resolve,reject)=>{socket.onopen=resolve;socket.onerror=reject})
  let sequence=0;const pending=new Map()
  socket.onmessage=event=>{const message=JSON.parse(event.data);if(message.id&&pending.has(message.id)){const item=pending.get(message.id);pending.delete(message.id);clearTimeout(item.timer);if(message.error){item.reject(new Error(message.error.message))}else{item.resolve(message.result)}}else if(message.method==='Network.responseReceived'){const response=message.params.response;try{const url=new URL(response.url);if(['127.0.0.1','localhost'].includes(url.hostname)){(results.httpResponses??=[]).push({path:url.pathname.replace(/[A-Za-z0-9_-]{32,}/g,'[identity]'),status:response.status})}}catch{}}}
  const command=(method,params={})=>new Promise((resolve,reject)=>{const id=++sequence;pending.set(id,{resolve,reject,timer:setTimeout(()=>{pending.delete(id);reject(new Error('CDP timeout '+method))},120000)});socket.send(JSON.stringify({id,method,params}))})
  const evaluate=async expression=>{const result=await command('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true});assert.ok(!result.exceptionDetails,result.exceptionDetails?.text);return result.result.value}
  await command('Network.enable');await command('Page.enable')
  await command('Network.clearBrowserCookies')
  const blank=await command('Page.navigate',{url:'about:blank'})
  assert.ok(!blank.errorText,blank.errorText)
  for(let n=0;n<40;n++){if(await evaluate('location.href==="about:blank" && document.readyState==="complete"'))break;await new Promise(r=>setTimeout(r,100))}
  assert.equal(await evaluate('location.href'),'about:blank','Begin with a new empty document')
  const previousTimeOrigin=await evaluate('performance.timeOrigin')
  const cookies=[{name:'swiftpress-customer-state-swiftpress_selected_branch',value:fixture.branch,url:origin,path:'/',httpOnly:true}]
  const ssr=createServerClient(api,privateConfig.anon_key,{cookieOptions:{name:'swiftpress-customer-auth'},cookies:{getAll:()=>[],setAll:values=>{for(const c of values)cookies.push({name:c.name,value:c.value,url:origin,path:c.options.path??'/'})}},auth:{autoRefreshToken:false}})
  expect(await ssr.auth.setSession(session),'SSR session cookie')
  await command('Network.setCookies',{cookies})
  results.navigation=await command('Page.navigate',{url:origin+'/order/draft/'+fixture.submission})
  save()
  assert.ok(!results.navigation.errorText,results.navigation.errorText)
  for(let n=0;n<120;n++){if(await evaluate(`location.pathname===${JSON.stringify('/order/draft/'+fixture.submission)} && performance.timeOrigin!==${previousTimeOrigin} && document.readyState==='complete' && !!document.querySelector("input[type=file]") && Object.keys(document.querySelector("input[type=file]")).some(k=>k.startsWith("__reactProps"))`))break;await new Promise(r=>setTimeout(r,500))}
  let body=await evaluate('document.body.innerText')
  writeFileSync(resolve(output,'render-body.txt'),body)
  results.renderState=await evaluate('({url:location.href,title:document.title,ready:document.readyState,timeOrigin:performance.timeOrigin,hasFileInput:!!document.querySelector("input[type=file]")})')
  results.renderState.freshDocument=results.renderState.timeOrigin!==previousTimeOrigin
  const initialShot=await command('Page.captureScreenshot',{format:'png'})
  writeFileSync(resolve(output,'render-boundary.png'),Buffer.from(initialShot.data,'base64'))
  save()
  if(process.argv.includes('--diagnostic-render')) throw new Error('Stopped after diagnostic capture of the broken render boundary')
  assert.ok(results.renderState.freshDocument&&results.renderState.url===origin+'/order/draft/'+fixture.submission,'Never interact with a stale document')
  assert.ok(body.includes('Configuration')||body.includes('Print Preferences'),'actual draft rendering')
  results.checks.push({name:'Actual authenticated browser draft render',passed:true})
  for(let n=1;n<=2;n++) {
    const rows=JSON.parse(sql(`SELECT coalesce(jsonb_agg(jsonb_build_object('id',id,'validation',validation_status)),'[]') FROM public.order_files WHERE submission_id=${q(fixture.submission)} AND deleted_at IS NULL`))
    if(rows.length<n) {
      const doc=await command('DOM.getDocument'), input=await command('DOM.querySelector',{nodeId:doc.root.nodeId,selector:'input[type=file]'})
      assert.ok(input.nodeId,'file input present')
      await command('DOM.setFileInputFiles',{nodeId:input.nodeId,files:[resolve(output,`sequential-${n}.pdf`)]})
      let valid=false
      for(let k=0;k<60;k++) {valid=Number(sql(`SELECT count(*) FROM public.order_files WHERE submission_id=${q(fixture.submission)} AND validation_status='valid' AND deleted_at IS NULL`))>=n;if(valid)break;await new Promise(r=>setTimeout(r,500))}
      body=await evaluate('document.body.innerText')
      writeFileSync(resolve(output,`after-upload-${n}.txt`),body)
      results.journeys.push({name:'Sequential Colored upload '+n,validated:valid})
      save();assert.ok(valid,'Actual upload/Storage/validator boundary for file '+n)
    }
  }
  const files=JSON.parse(sql(`SELECT jsonb_agg(jsonb_build_object('id',f.id,'validation',f.validation_status,'analysis',a.status)) FROM public.order_files f LEFT JOIN public.file_analyses a ON a.file_id=f.id WHERE f.submission_id=${q(fixture.submission)} AND f.deleted_at IS NULL`))
  results.files=files;results.checks.push({name:'Two sequential files persisted through actual validation',passed:files.length===2&&files.every(f=>f.validation==='valid')})
  const screenshot=await command('Page.captureScreenshot',{format:'png'})
  writeFileSync(resolve(output,'colored-two-files.png'),Buffer.from(screenshot.data,'base64'))
  results.blocker='No isolated Service Bus endpoint/queues/producer-and-consumer credentials. No broker delivery or authoritative analyzed quotation claimed.'
  save()
} catch(error) {
  results.failure={message:error.message};save();throw error
} finally {
  socket?.close()
  if(browser?.pid)spawnSync('taskkill',['/PID',String(browser.pid),'/T','/F'],{windowsHide:true,stdio:'ignore'})
  if(app?.pid)spawnSync('taskkill',['/PID',String(app.pid),'/T','/F'],{windowsHide:true,stdio:'ignore'})
}
console.log(JSON.stringify(results))
