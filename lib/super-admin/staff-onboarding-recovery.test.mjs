import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
const id='00000000-0000-4000-8000-000000252002',branch='00000000-0000-4000-8000-000000252003',generation='00000000-0000-4000-8000-000000252101'
function flow(failure) {
 const calls=[]
 const identity={id,email:'qa@example.invalid',app_metadata:{retained:'trusted'}}
 const admin={
  getUserById:async()=>({data:{user:identity},error:null}),
  updateUserById:async(user,p)=>{calls.push(['update',user,p]);return {data:{user:{...identity,app_metadata:p.app_metadata}},error:failure==='auth'?{}:null}},
  generateLink:async p=>{calls.push(['link',p]);return {data:{user:{...identity,id:failure==='link-identity'?branch:id},properties:{hashed_token:'private-token'}},error:null}},
 }
 const mocks={
  '@/web/invalidation':{revalidatePath:()=>{}},'node:crypto':{randomUUID:()=>generation},
  '../../../lib/auth/super-admin':{requireSuperAdmin:async()=>{
   if(failure==='authority')throw Error('Denied')
   return {supabase:{rpc:async(name,p)=>{calls.push([name,p]);return {data:true,error:failure==='stale'?{code:'PT409'}:null}}}}
  }},
  '../../../lib/supabase/config':{getStaffSiteUrl:()=> 'https://qa.example.invalid'},
  '../../../lib/super-admin/staff-management':{getStaffManagement:async()=>({branches:[{id:branch,current_branch_admin_profile_id:id}],staff:failure==='assignment'?[]:[{profile_id:id,branch_id:branch,is_active:true,email:identity.email,onboarding_classification:'legacy_unresolved',onboarding_record:null}]})},
  '../../../lib/supabase/admin':{createAdminClient:()=>({auth:{admin}})},
 }
 const mod={exports:{}}
 const js=ts.transpileModule(readFileSync('app/super-admin/staff/actions.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
 new Function('module','exports','require',js)(mod,mod.exports,name=>{if(name in mocks)return mocks[name];throw Error(name)})
 const form=new FormData()
 for(const[k,v]of Object.entries({profileId:id,branchId:branch,mode:'recover',expectedOnboarding:'null',evidence:'Synthetic human authorization',confirmation:'yes'}))form.set(k,v)
 return {calls,form,run:()=>mod.exports.reconcileStaffOnboardingAction({},form)}
}
test('Super Admin authorizes a same-identity recovery link without account replacement or email delivery',async()=>{const f=flow();const result=await f.run();assert.equal(result.status,'success');assert.equal(result.recoveryLink,'https://qa.example.invalid/auth/staff-recovery?token_hash=private-token');assert.equal(f.calls[0][0],'reconcile_staff_onboarding');assert.equal(f.calls[0][1].p_generation,generation);assert.deepEqual(f.calls[1],['update',id,{app_metadata:{retained:'trusted',swiftpress_staff_invitation_generation:generation}}]);assert.deepEqual(f.calls[2],['link',{type:'recovery',email:'qa@example.invalid'}]);assert.equal(f.calls.length,3)})
test('denied, stale, changed assignment and absent attestation never generate recovery links',async()=>{await assert.rejects(flow('authority').run(),/Denied/);for(const reason of ['stale','assignment']){const f=flow(reason);assert.equal((await f.run()).status,'error');assert.equal(f.calls.some(c=>c[0]==='update'||c[0]==='link'),false)}const f=flow();f.form.delete('confirmation');assert.equal((await f.run()).status,'error');assert.equal(f.calls.length,0)})
test('partial Auth failure or mismatched identity keeps recovery pending and never deletes or retries',async()=>{for(const failure of ['auth','link-identity']){const f=flow(failure);const result=await f.run();assert.equal(result.status,'reconcile');assert.equal(result.recoveryLink,undefined);assert.equal(f.calls.filter(c=>c[0]==='reconcile_staff_onboarding').length,1);assert.ok(f.calls.length<=3)}})
test('explicit legacy confirmation writes only the protected human reconciliation',async()=>{const f=flow();f.form.set('mode','confirm_legacy');assert.equal((await f.run()).status,'success');assert.equal(f.calls.length,1);assert.equal(f.calls[0][1].p_generation,null)})
