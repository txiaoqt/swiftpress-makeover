import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
const module={exports:{}}
new Function('exports','require',ts.transpileModule(readFileSync(new URL('./photo-preferences.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText)(module.exports,()=>({parsePhotoConfiguration:value=>value}))
for(const actor of ['registered','guest','manual'])test(actor+': only missing RPC permits compatible fallback',async()=>{
 for(const code of ['PGRST202','42883','42501','57014','PT409']){
  const calls=[];await module.exports.readPhotoPreferences({rpc:async(name)=>{calls.push(name);return {data:null,error:{code}}}},actor,{p_submission_id:'fixture'})
  assert.equal(calls.length,['PGRST202','42883'].includes(code)?2:1)
 }
})
test('present malformed capability fails closed without fallback',async()=>{
 let calls=0;const r=await module.exports.readPhotoPreferences({rpc:async()=>{calls++;return{data:{},error:null}}},'registered',{})
 assert.equal(r.error.code,'INVALID_CONTRACT');assert.equal(calls,1)
})

function actionModule(actor,{error=null,fileStatus='valid'}={}){
 const calls=[];const id='00000000-0000-4000-8000-000000000001'
 const rpc=async(name,args)=>{calls.push({name,args});return{data:{submission_id:id,photo_preferences_version:1,file:{validation_status:fileStatus}},error}}
 const deps=name=>{
  if(name.includes('auth/registered-customer'))return{requireRegisteredCustomer:async()=>({supabase:{rpc}})}
  if(name.includes('auth/guest-session'))return{readGuestCredentials:async()=>({sessionId:id,token:'synthetic-test-token'})}
  if(name.includes('supabase/admin'))return{createAdminClient:()=>({rpc})}
  if(name.includes('registered-customer-photo-print'))return{isValidPhotoAddOnSelection:()=>true,parsePhotoConfiguration:x=>x,parsePhotoCostPreview:x=>x}
  if(name.includes('registered-customer-submission'))return{normalizeRegisteredCustomerSubmissionId:x=>x,registeredCustomerReviewPath:x=>'/review/'+x}
  return new Proxy({},{get:(_target,key)=>()=>{throw Error('Unexpected action dependency '+name+':'+String(key))}})
 }
 const path=actor==='registered'?'../../app/order/draft/[submissionId]/photo-actions.ts':'../../app/guest/order/draft/[submissionId]/configuration/actions.ts'
 const loaded={exports:{}};new Function('exports','require',ts.transpileModule(readFileSync(new URL(path,import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText)(loaded.exports,deps)
 return{calls,id,save:loaded.exports[actor==='registered'?'savePhotoConfiguration':'saveGuestPhotoPrintConfiguration']}
}
for(const actor of ['registered','guest']){
 test(actor+': additive Photo Save persists preferences without coupling success to quotation',async()=>{
  for(const fileStatus of ['pending','valid']){
   const h=actionModule(actor,{fileStatus});const r=await h.save(h.id,{expectedRevision:'a'.repeat(32),mode:'package',optionCode:'package_2x2',material:null,quantity:2,addOns:[],nameToDisplay:null})
   assert.equal(r.status,'success');assert.equal(h.calls.length,1);assert.equal(h.calls[0].name,actor+'_photo_preferences')
   assert.equal(h.calls[0].args.p_expected_revision,'a'.repeat(32))
  }
 })
 test(actor+': baseline valid-photo Save retains its existing calculator',async()=>{
  const h=actionModule(actor);const r=await h.save(h.id,{mode:'package',optionCode:'package_2x2',material:null,quantity:2,addOns:[],nameToDisplay:null})
  assert.equal(r.status,'success');assert.equal(h.calls.length,2);assert.match(h.calls[1].name,/calculate.*photo_print_cost/)
 })
}
