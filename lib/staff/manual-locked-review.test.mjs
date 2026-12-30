import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import {renderToStaticMarkup} from 'react-dom/server'

function load(path,deps={}){
  const source=readFileSync(new URL(path,import.meta.url),'utf8')
  const output=ts.transpileModule(source,{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
  const loaded={exports:{}}
  new Function('exports','require',output)(loaded.exports,name=>deps[name]??requireDependency(name))
  return loaded.exports
}
function requireDependency(name){if(name==='react')return React;if(name==='react/jsx-runtime')return awaitJsx;if(name==='server-only')return {};throw new Error(name)}
const awaitJsx=await import('react/jsx-runtime')
const {parseManualLockedReview}=load('./manual-contract.ts')
const {ManualLockedConfigurationReview}=load('../../components/staff/manual-locked-configuration-review.tsx')
const id='00000000-0000-4000-8000-000000000101',branch='00000000-0000-4000-8000-000000000102',file='00000000-0000-4000-8000-000000000103'
const fingerprint='a'.repeat(64),amount='123.00'
const base={contract_version:1,submission_id:id,branch_id:branch,status:'payment_pending',configuration_locked_at:'2026-10-27T01:00:00Z',quote_fingerprint:fingerprint,locked_total_amount:amount}
const examples={
  bw_print:{paper_size:'a4',paper_stock:null,quantity:2,finishing_items:[{code:'lamination',quantity:1,target_file_id:file,target_page_number:3}]},
  colored_print:{paper_size:'a5',paper_stock:'c2s_glossy_120',quantity:4,finishing_items:[]},
  book_binding:{paper_size:'long',quantity:2,book_title_line_count:1,book_name_count:0},
  photo_print:{mode:'package',option_code:'id_package',option_name:'Saved ID Package',quantity:2,material:'matte',selected_add_ons:['with_name'],name_to_display:'Jane'},
}
const raw=(service,configuration=examples[service])=>({...base,service_code:service,configuration})
const parse=(value,service)=>parseManualLockedReview(value,id,branch,service,fingerprint,amount)

test('all four saved service projections render without current catalog data',()=>{
  for(const service of Object.keys(examples)){
    const review=parse(raw(service),service)
    assert.ok(review,service)
    const html=renderToStaticMarkup(React.createElement(ManualLockedConfigurationReview,{review}))
    assert.match(html,/Saved configuration/)
    if(service==='bw_print'){assert.match(html,/page 3/);assert.match(html,new RegExp(file))}
    if(service==='photo_print'){assert.match(html,/Saved ID Package/);assert.match(html,/Jane/)}
  }
})

test('optional selections and unavailable review fail safely',()=>{
  const photo=raw('photo_print',{...examples.photo_print,mode:'loose_print',selected_add_ons:[],name_to_display:null,material:'glossy'})
  assert.ok(parse(photo,'photo_print'))
  assert.match(renderToStaticMarkup(React.createElement(ManualLockedConfigurationReview,{review:null})),/could not be verified/)
})

test('identity, branch, amount, fingerprint and locked state must agree',()=>{
  for(const change of [{submission_id:file},{branch_id:file},{status:'draft'},{quote_fingerprint:'b'.repeat(64)},{locked_total_amount:'124.00'},{configuration_locked_at:null},{contract_version:2}]){
    assert.equal(parse({...raw('bw_print'),...change},'bw_print'),null)
  }
  assert.equal(parse(raw('bw_print'),'colored_print'),null)
})

test('incomplete or malformed selections are rejected',()=>{
  assert.equal(parse(raw('bw_print',{...examples.bw_print,finishing_items:[{code:'lamination',quantity:1,target_file_id:null,target_page_number:3}]}),'bw_print'),null)
  assert.equal(parse(raw('colored_print',{...examples.colored_print,paper_stock:null}),'colored_print'),null)
  assert.equal(parse(raw('book_binding',{...examples.book_binding,book_name_count:-1}),'book_binding'),null)
  assert.equal(parse(raw('photo_print',{...examples.photo_print,option_name:''}),'photo_print'),null)
  assert.equal(parse(raw('photo_print',{...examples.photo_print,selected_add_ons:['with_name','with_name']}),'photo_print'),null)
})

test('deployment gate avoids absent RPC and enabled read fails closed',async()=>{
  const prior=process.env.MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED
  const calls=[]
  let response={data:raw('bw_print'),error:null}
  const operations=load('./manual-operations.ts',{
    '../order/finishing-semantics':load('../order/finishing-semantics.ts'),
    '../auth/branch-admin':{requireBranchAdmin:async()=>({branchId:branch,supabase:{rpc:async(name)=>{calls.push(name);return response}}})},
    '../order/photo-preferences':{},'../files/manual-upload-server':{},'../order/registered-customer-analyzer-client':{},
    '../order/registered-customer-bw-print':{},'../order/registered-customer-colored-print':{},
    '../order/registered-customer-book-binding-configuration':{},'../order/registered-customer-book-binding-cost':{},
    '../order/registered-customer-photo-print':{},'./manual-drafts':{},'./manual-validation':{},
    './manual-workflow':{},'./manual-contract':load('./manual-contract.ts'),
    '../backend/read-recovery':{readWithRecovery:async(_name,read)=>read()},
  })
  const payment={state:'awaiting_payment',fingerprint,amount}
  try{
    delete process.env.MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED
    assert.equal(await operations.manualLockedConfigurationReview(id,'bw_print',payment),null)
    assert.deepEqual(calls,[])
    process.env.MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED='true'
    assert.ok(await operations.manualLockedConfigurationReview(id,'bw_print',payment))
    assert.deepEqual(calls,['get_manual_locked_configuration_review'])
    response={data:null,error:{code:'PGRST202'}}
    assert.equal(await operations.manualLockedConfigurationReview(id,'bw_print',payment),null)
    response={data:raw('bw_print',{...examples.bw_print,quantity:0}),error:null}
    await assert.rejects(operations.manualLockedConfigurationReview(id,'bw_print',payment),/inconsistent/)
  }finally{
    if(prior===undefined)delete process.env.MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED
    else process.env.MANUAL_LOCKED_CONFIGURATION_REVIEW_ENABLED=prior
  }
})

test('locked draft refresh uses protected review result and does not trust browser configuration',()=>{
  const page=readFileSync(new URL('../../app/staff/orders/create-manual/[submissionId]/page.tsx',import.meta.url),'utf8')
  const workspace=readFileSync(new URL('../../components/staff/manual-operational-workspace.tsx',import.meta.url),'utf8')
  assert.match(page,/manualLockedConfigurationReview\(draft\.id,draft\.serviceCode,review\)/)
  assert.match(page,/initialLockedConfiguration=\{workspace\.lockedConfiguration\}/)
  assert.match(workspace,/<ManualLockedConfigurationReview review=\{lockedConfiguration\}/)
  assert.doesNotMatch(workspace,/<ManualConfigurationReview configuration=\{config\.configuration\}/)
  assert.match(workspace,/stage==='payment'[\s\S]*<ManualLockedConfigurationReview review=\{lockedConfiguration\}/)
})
