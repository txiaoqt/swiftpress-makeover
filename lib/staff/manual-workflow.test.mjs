import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import { jsx, jsxs } from 'react/jsx-runtime'
import { renderToStaticMarkup } from 'react-dom/server'

const root = new URL('../', import.meta.url)
function load(path, dependencies = {}) {
  const source = readFileSync(new URL(path, root), 'utf8')
  const output = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx:ts.JsxEmit.ReactJSX } }).outputText
  const loadedModule = { exports: {} }
  new Function('exports', 'require', 'module', output)(loadedModule.exports, name => {
    if (name === '../order/finishing-semantics') return load('order/finishing-semantics.ts')
    if (name === 'server-only') return {}
    if (name === '../order/photo-preferences') return {readPhotoPreferences:async(client,_actor,args)=>client.rpc('get_manual_service_configuration',args)}
    if (name === './manual-photo-preferences') return {ManualPhotoPreferences:()=>null}
    if (name === '../order/document-quote-completion') return {DocumentQuoteCompletion:()=>null}
    if (name === '../../../../lib/staff/manual-workflow') return workflow
    if (name === '../backend/read-recovery') return { readWithRecovery: async (_name, read) => read() }
    if (name === '../../lib/order/use-analysis-dispatch-recovery') return { useAnalysisDispatchRecovery: () => {} }
    if (Object.hasOwn(dependencies, name)) return dependencies[name]
    throw new Error('Unexpected dependency: ' + name)
  }, loadedModule)
  return loadedModule.exports
}
const contract = load('staff/manual-contract.ts')
const workflow = load('staff/manual-workflow.ts')
const id = '00000000-0000-4000-8000-000000000101'
const fileId = '00000000-0000-4000-8000-000000000102'
const otherId = '00000000-0000-4000-8000-000000000103'
const branchId = '00000000-0000-4000-8000-000000000104'
const complete = { id:fileId, name:'test.pdf', validationStatus:'valid', message:null, analysisStatus:'completed', totalPages:13 }

function operations({ service='bw_print', files=[complete], locked=false, fail=null, draftStatus='draft' } = {}) {
  let state = files.map(file => ({...file}))
  const calls=[]
  const configuration={submission_id:id,service_code:service}
  const operationsModule=load('staff/manual-operations.ts', {
    '../auth/branch-admin':{requireBranchAdmin:async()=>({supabase:{rpc:async(name)=>{
      calls.push(name)
      if (name === fail) return {data:null,error:{code:'XX000',message:'sensitive SQL must not appear'}}
      if(name==='get_manual_processing_state') return {error:null,data:{submission_id:id,files:state.map(f=>({id:f.id,name:f.name,validation_status:f.validationStatus,validation_message:f.message,analysis_status:f.analysisStatus,total_pages:f.totalPages}))}}
      if(name==='request_manual_file_analysis') {state=state.map(f=>({...f,analysisStatus:f.analysisStatus??'queued'}));return {data:{},error:null}}
      if(name==='get_manual_service_configuration') return {data:configuration,error:null}
      throw new Error('Unexpected RPC: '+name)
    }}})},
    '../files/manual-upload-server':{},
    '../order/registered-customer-analyzer-client':{analyzeRegisteredCustomerFile:async file=>{calls.push('analyze:'+file);return {available:true}}},
    '../order/registered-customer-bw-print':{parseBwPrintConfiguration:value=>value},
    '../order/registered-customer-colored-print':{parseColoredPrintConfiguration:value=>value},
    '../order/registered-customer-book-binding-configuration':{parseRegisteredCustomerBookBindingConfiguration:value=>value},
    '../order/registered-customer-book-binding-cost':{},
    '../order/registered-customer-photo-print':{parsePhotoConfiguration:value=>value},
    './manual-drafts':{getManualDraft:async()=>({draft:{id,serviceCode:service,status:draftStatus,configurationLockedAt:locked?'2026-10-27T00:00:00Z':null}}),isManualDraftId:value=>contract.manualUuid.test(value)},
    './manual-contract':contract,
    './manual-workflow':workflow,
    './manual-validation':{validateRegisteredManualFile:async file=>{calls.push('validate:'+file);state=state.map(f=>f.id===file?{...f,validationStatus:'valid'}:f);return 'valid'}},
  })
  return {module:operationsModule,calls}
}

test('two stages retain service-specific readiness gates',()=>{
  assert.deepEqual(workflow.manualWorkflowSteps(false).map(s=>s.label),['Upload & Configure','Cost Summary & Payment'])
  assert.deepEqual(workflow.manualWorkflowSteps(true).map(s=>s.label),['Upload & Configure','Cost Summary & Payment'])
  for(const files of [[],[{...complete,validationStatus:'pending'}],[{...complete,validationStatus:'invalid'}]]) assert.equal(workflow.manualFilesValidated(files),false)
  for(const status of [null,'queued','processing','failed']) assert.equal(workflow.manualAnalysisComplete([{...complete,analysisStatus:status}]),false)
  assert.equal(workflow.manualAnalysisComplete([{...complete,totalPages:null}]),false)
  assert.equal(workflow.manualAnalysisComplete([complete]),true)
})

test('pending validation is scoped, starts trusted validation only, and valid files are not dispatched again',async()=>{
  const pending=operations({files:[{...complete,validationStatus:'pending',analysisStatus:null,totalPages:null}]})
  assert.equal((await pending.module.validateManualFile(id,fileId))[0].validationStatus,'valid')
  assert.equal(pending.calls.filter(c=>c.startsWith('validate:')).length,1)
  assert.equal(pending.calls.some(c=>c.startsWith('analyze:')||c==='request_manual_file_analysis'),false)
  await pending.module.validateManualFile(id,fileId)
  assert.equal(pending.calls.filter(c=>c.startsWith('validate:')).length,1)
  await assert.rejects(pending.module.validateManualFile(id,otherId),/unavailable in this Manual draft/)
})

test('explicit Proceed queues and dispatches document analysis for all three document services',async()=>{
  for(const service of ['bw_print','colored_print','book_binding']) {
    const {module,calls}=operations({service,files:[{...complete,analysisStatus:null,totalPages:null}]})
    const result=await module.proceedManualAnalysis(id)
    assert.equal(result.files[0].analysisStatus,'queued')
    assert.equal(calls.filter(c=>c==='request_manual_file_analysis').length,1)
    assert.equal(calls.filter(c=>c.startsWith('analyze:')).length,1)
  }
})

test('completed and processing analyses are reconciled without new jobs',async()=>{
  for(const status of ['completed','processing']) {
    const {module,calls}=operations({files:[{...complete,analysisStatus:status}]})
    await module.proceedManualAnalysis(id)
    assert.equal(calls.some(c=>c==='request_manual_file_analysis'||c.startsWith('analyze:')),false)
  }
})

test('Proceed rejects Photo, invalid/pending files, failed analysis and locked quotations',async()=>{
  for(const args of [{service:'photo_print'},{files:[{...complete,validationStatus:'pending'}]},{files:[{...complete,validationStatus:'invalid'}]},{files:[{...complete,analysisStatus:'failed'}]},{locked:true}]) {
    const {module,calls}=operations(args)
    await assert.rejects(module.proceedManualAnalysis(id))
    assert.equal(calls.some(c=>c==='request_manual_file_analysis'||c.startsWith('analyze:')),false)
  }
})

test('Configuration rechecks completed authoritative state and preserves quote locking',async()=>{
  const ready=operations()
  assert.equal((await ready.module.readManualConfiguration(id)).submission_id,id)
  for(const args of [{locked:true},{files:[]}]) {
    const {module,calls}=operations(args)
    await assert.rejects(module.readManualConfiguration(id))
    assert.equal(calls.includes('get_manual_service_configuration'),false)
  }
  const pending=operations({files:[{...complete,analysisStatus:'queued'}]})
  assert.equal((await pending.module.readManualConfiguration(id)).submission_id,id)
  const photo=operations({service:'photo_print',files:[{...complete,analysisStatus:null,totalPages:null}]})
  assert.equal((await photo.module.readManualConfiguration(id)).service_code,'photo_print')
})

test('Configuration diagnostics identify the failing RPC without SQL values or identifiers',async()=>{
  const events=[],original=console.error
  console.error=(...args)=>events.push(args)
  try {
    const {module}=operations({fail:'get_manual_service_configuration'})
    await assert.rejects(module.readManualConfiguration(id),/Service configuration could not be loaded/)
    assert.deepEqual(events,[['Manual configuration read failed',{operation:'get_manual_service_configuration',code:'XX000'}]])
  } finally {console.error=original}
})

test('simultaneous validation is coalesced; unavailable outcome stays pending without automatic retry',async()=>{
  let resolve,calls=0
  const wait=new Promise(done=>{resolve=done})
  const validationModule=load('staff/manual-validation.ts',{'./manual-contract':contract,'../order/registered-customer-validator-client':{validateRegisteredCustomerFile:async()=>{calls++;await wait;return {available:false}}}})
  const first=validationModule.validateRegisteredManualFile(fileId),second=validationModule.validateRegisteredManualFile(fileId)
  assert.equal(calls,1);resolve()
  assert.deepEqual(await Promise.all([first,second]),['pending','pending'])
  assert.equal(calls,1)
  await assert.rejects(validationModule.validateRegisteredManualFile('not-a-file'))
})

function actions({deny=false,registrationError=false,validationError=false,photo=false,closureError=false,terminalStatus='draft'}={}) {
  const calls=[]
  const actionsModule=load('../app/staff/orders/create-manual/operational-actions.ts',{
    '@/web/nav':{rethrowNavigation:()=>{}},
    '../../../../lib/auth/branch-admin':{requireBranchAdmin:async()=>{calls.push('auth');if(deny)throw new Error('Denied')}},
    '../../../../lib/staff/manual-drafts':{getManualDraft:async()=>({draft:{serviceCode:photo?'photo_print':'bw_print',status:terminalStatus}}),isManualDraftId:value=>contract.manualUuid.test(value)},
    '../../../../lib/order/registered-customer-photo-print':load('order/registered-customer-photo-print.ts'),
    '../../../../lib/staff/manual-contract':contract,
    '../../../../lib/staff/manual-link-server':{},
    '../../../../lib/staff/manual-operations':{
      manualFileContractsForStaff:async()=>({register:async()=>{calls.push('register');if(registrationError)throw new Error('Unconfirmed');return {status:'available',value:{file_id:fileId}}}}),
      validateManualFile:async(submission,file)=>{assert.equal(submission,id);assert.equal(file,fileId);calls.push('validate');if(validationError)throw new Error('Pending');return [complete]},
      readManualFiles:async()=>[complete],
      readManualConfiguration:async()=>({service_code:photo?'photo_print':'bw_print'}),
      manualRpc:async(name)=>{calls.push(name);if(name==='close_unpaid_manual_submission'){if(closureError)throw new Error('Uncertain closure');return {submission_id:id,status:'expired',reason:'abandoned',closed_at:'2026-12-12T07:00:00Z'}}return [{file_id:fileId,page_number:1,is_blank:false}]},
      manualCost:async(submission,operation)=>{assert.equal(submission,id);calls.push('cost:'+operation);return {locked:false,total:13,items:[]}},
    },
  })
  return {module:actionsModule,calls}
}

test('Staff registration validates only after confirmed registration; no document analysis is started',async()=>{
  const {module,calls}=actions()
  assert.equal((await module.registerManualFileAction(id,otherId)).ok,true)
  assert.deepEqual(calls,['auth','register','validate'])
  const failed=actions({registrationError:true})
  assert.equal((await failed.module.registerManualFileAction(id,otherId)).ok,false)
  assert.equal(failed.calls.includes('validate'),false)
  const uncertain=actions({validationError:true})
  assert.equal((await uncertain.module.registerManualFileAction(id,otherId)).ok,true)
  const denied=actions({deny:true})
  await assert.rejects(denied.module.registerManualFileAction(id,otherId),/Denied/)
  assert.deepEqual(denied.calls,['auth'])
})

test('Preferences never request analysis pages after Lamination retirement',async()=>{
  const document=actions()
  assert.equal((await document.module.readManualConfigurationAction(id)).ok,true)
  assert.deepEqual(document.calls,['auth'])
  const photo=actions({photo:true})
  assert.deepEqual((await photo.module.readManualConfigurationAction(id)).value.pages,[])
  assert.deepEqual(photo.calls,['auth'])
})

test('Save & Proceed retains protected configuration save followed by authoritative cost calculation',async()=>{
  const {module,calls}=actions()
  const result=await module.saveManualConfigurationAction(id,{paper_size:'a4',quantity:1})
  assert.deepEqual(result,{ok:true,value:{locked:false,total:13,items:[]}})
  assert.deepEqual(calls,['auth','set_manual_service_configuration','cost:calculate'])
})

test('QR registration validates the protected registration identity, never a browser-supplied file ID',async()=>{
  const calls=[]
  const portalModule=load('staff/manual-portal.ts',{
    '../supabase/admin':{createAdminClient:()=>({rpc:async name=>{assert.equal(name,'resolve_manual_upload_link');return {data:{branch_id:branchId,submission_id:id,expires_at:'2026-10-27T01:15:00Z'},error:null}}})},
    '../files/manual-upload-server':{createManualFileContracts:()=>({registerFromLink:async()=>{calls.push('register');return {status:'available',value:{file_id:fileId}}}})},
    './manual-contract':contract,
    './manual-validation':{validateRegisteredManualFile:async file=>{calls.push(file);return 'valid'}},
  })
  assert.deepEqual(await portalModule.manualPortalOperation(otherId,'a'.repeat(64),{operation:'register',attemptId:otherId,fileId:'forged'}),{registered:true,validation:'valid'})
  assert.deepEqual(calls,['register',fileId])
  await assert.rejects(portalModule.manualPortalOperation(otherId,'a'.repeat(64),{operation:'validate',fileId}),/Invalid portal operation/)
})

test('UI keeps guarded analysis admission, quote lock and payment safeguards',()=>{
  const workspace=readFileSync(new URL('../components/staff/manual-operational-workspace.tsx',root),'utf8')
  const intake=readFileSync(new URL('../components/staff/manual-file-intake.tsx',root),'utf8')
  const form=readFileSync(new URL('../components/staff/manual-configuration-form.tsx',root),'utf8')
  for (const step of [1,2,3]) assert.match(workspace,new RegExp(`UnifiedOrderSection step=\\{${step}\\}`))
  assert.doesNotMatch(workspace,/manual-analysis-heading/)
  assert.match(intake,/Analysis complete/)
  assert.match(workspace,/readManualConfigurationAction/)
  assert.doesNotMatch(workspace,/setInterval/)
  assert.doesNotMatch(intake,/Start Document Analysis/)
  assert.doesNotMatch(intake,/Proceed to Analysis/)
  assert.match(form,/'Save'/)
  assert.doesNotMatch(form,/requestSubmit\(|setTimeout\(/)
  assert.match(workspace,/lockManualQuoteAction/)
  assert.doesNotMatch(workspace,/ManualConfigurationReview configuration=\{config\.configuration\}|Lock &amp; Continue/)
  assert.match(workspace,/onDirty=\{\(\)=>\{preferenceGeneration\.current\+\+;setConfigurationDirty\(true\);setCostRead/)
  assert.match(workspace,/Leave this draft\?/)
  assert.match(workspace,/locked\?'payment'/)
  assert.match(workspace,/analysisAttempt\.current===pending/)
  assert.match(workspace,/holdUpload\|\|uploadUncertain/)
  assert.match(workspace,/readManualFilesAction/)
  const payment=readFileSync(new URL('../components/staff/manual-payment-confirmation.tsx',root),'utf8')
  assert.match(payment,/inFlight\.current\|\|!verified\|\|uncertain\|\|!consistent/)
  assert.match(payment,/confirmManualPaymentAction/)
  assert.match(payment,/setMethod\('gcash_counter'\)/)
  assert.doesNotMatch(payment,/GCash at Counter is currently unavailable/)
  assert.match(payment,/router\.push\(`\/staff\/orders\/create-manual\/\$\{review\.submissionId\}`\)/)
  const detail=readFileSync(new URL('../app/staff/orders/create-manual/[submissionId]/page.tsx',root),'utf8')
  assert.match(detail,/confirmedReference=order\.orderReference/)
  assert.match(detail,/Order Created Successfully/)
  assert.match(detail,/Order reference: /)
  assert.match(detail,/\{confirmedReference\}/)
  assert.match(detail,/Payment status: /)
  assert.match(detail,/Order status: /)
  assert.match(detail,/Create Another Manual Order/)
})

test('numbered unified sections retain pending safety and locked Manual payment behavior',()=>{
  const Section=load('../components/order/unified-order-section.tsx',{'react/jsx-runtime':{jsx,jsxs}}).UnifiedOrderSection
  const view=load('../components/staff/manual-operational-workspace.tsx',{
    react:React,'react/jsx-runtime':{jsx,jsxs,Fragment:React.Fragment},
    '@/web/link':{default:props=>React.createElement('a',props)},
    '@/web/nav':{useRouter:()=>({push:()=>{}})},
    './manual-file-intake':{ManualFileIntake:()=>React.createElement('h2',null,'File Intake')},
    './manual-configuration-form':{},'./manual-configuration-review':{},'./manual-locked-configuration-review':{ManualLockedConfigurationReview:()=>null},
    './manual-payment-confirmation':{ManualPaymentConfirmation:()=>React.createElement('h2',null,'Payment')},
    '../../lib/staff/manual-contract':contract,'../../lib/staff/manual-workflow':workflow,
    '../order/pending-document-preferences':{PendingDocumentPreferences:()=>React.createElement(Section,{step:2,title:'Service preferences'})},
    '../../lib/order/use-document-preferences':{useDocumentPreferences:()=>({ready:true,preferences:{},stage:()=>{},clear:()=>{}})},
    '../order/unified-order-section':{UnifiedOrderSection:Section},
    '../order/order-processing-status':{OrderProcessingStatus:({label})=>React.createElement('p',null,label)},
    '../../lib/order/unified-order-state':load('order/unified-order-state.ts'),
    '../../lib/order/registered-customer-book-binding-cost':{formatPhp:value=>String(value)},
    '../../app/staff/orders/create-manual/operational-actions.ts':{},
    '../../app/staff/orders/create-manual/operational-actions':{},
  }).ManualOperationalWorkspace
  for(const service of ['bw_print','colored_print','book_binding','photo_print']) {
    const html=renderToStaticMarkup(React.createElement(view,{draft:{id,serviceCode:service,status:'draft',configurationLockedAt:null},files:[],initialCost:null,initialReview:null}))
    assert.deepEqual([...html.matchAll(/aria-hidden="true"[^>]*>([123])<\/span>/g)].map(match=>Number(match[1])),[1,2,3])
    assert.doesNotMatch(html,/<ol aria-label="Manual Order progress"|Proceed to Analysis/)
    assert.match(html,/File Intake/)
    assert.match(html,/Cost Summary/)
    assert.match(html,/<button[^>]*disabled=""[^>]*>Lock &amp; Proceed<\/button>/)
  }
  const locked=renderToStaticMarkup(React.createElement(view,{draft:{id,serviceCode:'bw_print',status:'draft',configurationLockedAt:'2026-10-27T00:00:00Z'},files:[complete],initialCost:{locked:true,total:1,items:[]},initialReview:{state:'awaiting_payment'}}))
  assert.match(locked,/<h2>Payment<\/h2>/)
  assert.doesNotMatch(locked,/>Back<\/button>|>Configure<\/button>/)
})

test('rendered intake explains automatic document analysis and leaves Photo validation-only',()=>{
  const Intake=load('../components/staff/manual-file-intake.tsx',{
    react:React,'react/jsx-runtime':{jsx,jsxs},'@/web/image':{},
    '../../lib/files/managed-upload':{},
    '../../lib/staff/manual-upload-link':{},
    '../order/order-processing-status':{OrderProcessingStatus:({label})=>React.createElement('p',null,label)},
    '../../lib/staff/manual-workflow':workflow,
    '../../app/staff/orders/create-manual/operational-actions':{},
  }).ManualFileIntake
  for(const [files,expected] of [[[],false],[[{...complete,validationStatus:'pending'}],false],[[{...complete,validationStatus:'invalid'}],false],[[complete],false],[[{...complete,analysisStatus:null}],true]]) {
    const html=renderToStaticMarkup(React.createElement(Intake,{id,photo:false,files,onFilesChanged:()=>{},pending:false}))
    assert.equal(html.includes('Starting analysis'),expected)
    assert.doesNotMatch(html,/Proceed to Analysis/)
    assert.match(html,/aria-label="Recover an interrupted upload"/)
    assert.doesNotMatch(html,/Upload Help &amp; Recovery/)
    assert.doesNotMatch(html,/Check file|Refresh files|Request document analysis/)
  }
  const photo=renderToStaticMarkup(React.createElement(Intake,{id,photo:true,files:[{...complete,analysisStatus:null}],onFilesChanged:()=>{},pending:false}))
  assert.doesNotMatch(photo,/Starting analysis/)
})

test('Manual GCash and Cash remain selectable after compatibility integration',()=>{
  const Payment=load('../components/staff/manual-payment-confirmation.tsx',{
    react:React,'react/jsx-runtime':{jsx,jsxs},
    '@/web/nav':{useRouter:()=>({push:()=>{},refresh:()=>{}})},
    '../../app/staff/orders/create-manual/operational-actions':{},
    '../../lib/staff/manual-contract':contract,
    '../../lib/order/registered-customer-book-binding-cost':{formatPhp:value=>String(value)},
  }).ManualPaymentConfirmation
  const html=renderToStaticMarkup(React.createElement(Payment,{
    review:{state:'awaiting_payment',submissionId:id,fingerprint:'a'.repeat(64),amount:'13.00'},
    cost:{locked:true,total:13,items:[]},
  }))
  assert.match(html,/value="cash"/)
  assert.match(html,/value="gcash_counter"/)
  assert.doesNotMatch(html,/GCash at Counter is currently unavailable/)
})

for (const status of [null,'queued','processing','completed','failed']) {
  test(`Manual return recovery preserves existing admission and state: ${status}`,async()=>{
    const returned=operations({files:[{...complete,analysisStatus:status}]})
    await returned.module.recoverManualAnalysis(id)
    assert.equal(returned.calls.filter(c=>c.startsWith('analyze:')).length,status===null||status==='queued'||status==='processing'?1:0)
    assert.equal(returned.calls.includes('request_manual_file_analysis'),status===null)
    const retry=operations({files:[{...complete,analysisStatus:status}]})
    await retry.module.recoverManualAnalysis(id,true)
    assert.equal(retry.calls.filter(c=>c.startsWith('analyze:')).length,status==='queued'?1:0)
  })
}

for (const options of [{draftStatus:'expired'},{locked:true}]) {
  test(`Manual request retry cannot dispatch after ineligibility: ${JSON.stringify(options)}`,async()=>{
    const value=operations({...options,files:[{...complete,analysisStatus:'queued'}]})
    await value.module.recoverManualAnalysis(id,true)
    assert.equal(value.calls.some(call=>call.startsWith('analyze:')),false)
    assert.equal(value.calls.includes('request_manual_file_analysis'),false)
  })
}

for(const terminalStatus of ['expired','draft','payment_pending','converted'])test('uncertain Manual Leave reconciles only a verified terminal outcome: '+terminalStatus,async()=>{
 const {module}=actions({closureError:true,terminalStatus})
 const r=await module.closeManualDraftAction(id,otherId)
 assert.equal(r.ok,terminalStatus==='expired')
 if(r.ok)assert.equal(r.value.closedAt,null)
 else assert.match(r.message,/Uncertain closure/)
})
test('confirmed Manual Leave preserves the authoritative closed timestamp',async()=>{
 const {module}=actions();const r=await module.closeManualDraftAction(id,otherId)
 assert.equal(r.ok,true);assert.equal(r.value.closedAt,'2026-12-12T07:00:00Z')
})
