import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
import { createRequire } from 'node:module'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
const branch='00000000-0000-4000-8000-000000251001',id='00000000-0000-4000-8000-000000251002'
function snapshot(status='pending_invitation') {
 return {contract_version:2,display_name:'Super',counts:{total:1,active:status==='active'?1:0,inactive:status==='inactive'?1:0,pending:['pending_invitation','pending_setup','unverified'].includes(status)?1:0},
 branches:[{id:branch,name:'Synthetic',address:'Synthetic',is_active:true,current_branch_admin_profile_id:id}],
 staff:[{profile_id:id,full_name:'Admin',branch_id:branch,branch_name:'Synthetic',branch_is_active:true,is_active:true,operational_status:status,created_at:'2026-10-29T00:00:00Z',updated_at:'2026-10-29T00:00:00Z'}]}
}
function load(value, identityRead = async uid => ({ data: { user: { id: uid, email: 'synthetic@example.invalid' } }, error: null })){
 const mod={exports:{}},mocks={'server-only':{},'../auth/super-admin':{requireSuperAdmin:async()=>({profileId:id,supabase:{rpc:async()=>({data:value,error:null})}})},
 '../supabase/admin':{createAdminClient:()=>({auth:{admin:{getUserById:identityRead}}})}}
 const js=ts.transpileModule(readFileSync('lib/super-admin/staff-management.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
 new Function('module','exports','require',js)(mod,mod.exports,n=>{if(n in mocks)return mocks[n];if(n.endsWith('backend/rpc-failure')){const m={exports:{}};new Function('module','exports',ts.transpileModule(readFileSync('lib/backend/rpc-failure.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(m,m.exports);return m.exports}throw Error(n)})
 return mod.exports.getStaffManagement
}
test('staff query rejects a different profile before reading identities',async()=>{
 const read=load(snapshot(),async()=>assert.fail('unexpected identity lookup'))
 assert.equal(await read(branch),null)
 assert.equal(await read(''),null)
 assert.equal((await load(snapshot())(id)).staff.length,1)
})
test('staff parsing counts authoritative pending states independently of raw active assignment',async()=>{
 for(const state of ['pending_invitation','pending_setup','active','inactive','unverified']) {
 const result=await load(snapshot(state))();assert.equal(result.staff[0].operational_status,state);assert.equal(result.staff[0].is_active,true)
 }
})
test('staff present version, status and count inconsistencies fail closed',async()=>{
 for(const change of [v=>v.contract_version=3,v=>v.counts.active=1,v=>delete v.staff[0].operational_status,v=>v.staff[0].operational_status='made_up',v=>v.staff.push({...v.staff[0],profile_id:branch}),v=>v.staff[0].branch_is_active=false]) {
 const v=snapshot();change(v);await assert.rejects(load(v)(),/Invalid staff/)
 }
})
test('baseline responses remain readable without inferring completed invitations from active profiles',async()=>{
 const v=snapshot('active');delete v.contract_version;delete v.counts.pending;delete v.staff[0].operational_status
 const result=await load(v)();assert.equal(result.staff[0].operational_status,'unverified');assert.equal(result.counts.active,0);assert.equal(result.counts.pending,1)
})

test('onboarding classification distinguishes protected legacy evidence and rejects inconsistent assignments',async()=>{
 const unresolved=snapshot('active');Object.assign(unresolved.staff[0],{onboarding_classification:'legacy_unresolved',onboarding_record:null})
 assert.equal((await load(unresolved)()).staff[0].onboarding_classification,'legacy_unresolved')
 const legacy=snapshot('active');Object.assign(legacy.staff[0],{onboarding_classification:'legacy_confirmed',onboarding_record:{legacy_confirmation:{profile_id:id,actor:branch,confirmed_at:'2026-10-29T00:00:00Z',evidence:'Explicit synthetic historical review'}}})
 assert.equal((await load(legacy)()).staff[0].onboarding_classification,'legacy_confirmed')
 for(const patch of [
  {onboarding_classification:'completed',onboarding_record:null},
  {onboarding_classification:'legacy_confirmed',onboarding_record:{}},
  {onboarding_classification:'legacy_unresolved',onboarding_record:{current:{profile_id:branch}}},
  {onboarding_classification:'pending_invitation',onboarding_record:null},
 ]){const v=snapshot('active');Object.assign(v.staff[0],patch);await assert.rejects(load(v)(),/Invalid/)}
})

test('staff summary exposes outstanding legacy review separately from pending operational authorization',()=>{
 const require=createRequire(import.meta.url),mod={exports:{}}
 const mocks={react:{useActionState:()=>[{status:'idle',message:''},()=>{},false],useRef:()=>({current:null}),useState:value=>[value,()=>{}]},
  '../../app/super-admin/staff/actions':{},'./stat-card-styles':{},
  '@/components/ui/status-notice':{StatusNotice:({children})=>React.createElement('div',null,children)},
  './status-badge':{StatusBadge:({children})=>React.createElement('span',null,children)}}
 const js=ts.transpileModule(readFileSync('components/super-admin/staff-management.tsx','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText
 new Function('module','exports','require',js)(mod,mod.exports,name=>name in mocks?mocks[name]:require(name))
 const value=snapshot('active');Object.assign(value.staff[0],{email:'synthetic@example.invalid',onboarding_record:null,onboarding_classification:'legacy_unresolved'})
 const html=renderToStaticMarkup(React.createElement(mod.exports.StaffManagementWorkspace,{management:value,shopName:'QA'}))
 assert.match(html,/Legacy onboarding review<\/span>[\s\S]*?tabular-nums[^>]*>1<\/span>/)
 assert.match(html,/Pending \/ unverified<\/span>[\s\S]*?tabular-nums[^>]*>0<\/span>/)
 assert.match(html,/Onboarding unresolved/)
})


test('staff directory stays readable during identity-provider outages without inventing an email', async () => {
 for (const identityRead of [async () => ({ data: { user: null }, error: { status: 503 } }), async () => { throw new TypeError('private transport details') }]) {
  const result = await load(snapshot('active'), identityRead)()
  assert.equal(result.staff[0].profile_id, id)
  assert.equal(result.staff[0].email, null)
  assert.equal(result.counts.active, 1)
 }
})

test('a present identity for a different user still fails closed', async () => {
 await assert.rejects(load(snapshot('active'), async () => ({ data: { user: { id: branch, email: 'other@example.invalid' } }, error: null }))(), /Unable to verify staff identity/)
})
