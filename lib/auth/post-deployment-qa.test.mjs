import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
const require=createRequire(import.meta.url)
const id='00000000-0000-4000-8000-000000252002',branch='00000000-0000-4000-8000-000000252003'
function load(path,mocks){const mod={exports:{}};const js=ts.transpileModule(readFileSync(path,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText;new Function('module','exports','require',js)(mod,mod.exports,name=>{if(name in mocks)return mocks[name];if(name.endsWith('backend/rpc-failure'))return load('lib/backend/rpc-failure.ts',{});if(name==='react/jsx-runtime')return require(name);throw Error('Unexpected '+name)});return mod.exports}
test('Google staff explanation requires a verified staff session; all other callback failures stay generic',async()=>{
 for(const scenario of ['branch_admin','super_admin','pending','customer','unknown','exchange','claims','provider','role-error']){
  const calls=[]
  const client={auth:{exchangeCodeForSession:async()=>({data:{user:{id},session:{}},error:scenario==='exchange'?{}:null}),getClaims:async()=>({data:{claims:{sub:scenario==='claims'?branch:id}},error:null}),getUserIdentities:async()=>({data:{identities:[{provider:'google'}]},error:null}),getUser:async()=>({data:{user:{id,email_confirmed_at:'synthetic'}},error:null}),signOut:async args=>calls.push(args)},rpc:async()=>({data:scenario==='pending'||scenario==='unknown'?null:scenario,error:scenario==='role-error'?{}:null})}
  const route=load('app/auth/callback/route.ts',{'@/web/edge/runtime.mjs':{PortalResponse:{redirect:url=>url.toString()}},'../../../lib/auth/customer-session-state':{clearCustomerTransientSessionState:async()=>{}},'../../../lib/supabase/config':{getSiteUrl:()=> 'https://qa.example.invalid'},'../../../lib/supabase/server':{createClient:async()=>client},'../../../lib/supabase/admin':{createAdminClient:()=>({rpc:async()=>({data:scenario==='pending'?branch:null,error:null})})}})
  const result=await route.GET(new Request('https://qa.example.invalid/auth/callback?'+(scenario==='provider'?'error=denied':'code=synthetic')))
  if(scenario==='customer'){assert.match(result,/branch-selection$/);assert.equal(calls.length,0)}
  else if(['branch_admin','super_admin','pending'].includes(scenario)){assert.match(result,/reason=staff-google$/);assert.deepEqual(calls,[{scope:'local'}])}
  else if(scenario==='role-error'){assert.match(result,/reason=unavailable$/);assert.deepEqual(calls,[])}
  else {assert.match(result,/\/auth\/error$/);if(scenario!=='provider')assert.deepEqual(calls,[{scope:'local'}])}
 }
})
test('generic authentication error has no Google/customer diagnosis; staff-specific explanation contains no account details',async()=>{
 const page=load('app/auth/error/page.tsx',{'@/lib/public/shop-branding':{getPublicShopBranding:async()=>({shop_name:'QA'})},'@/web/link':{default:({children,...props})=>React.createElement('a',props,children)}})
 const generic=renderToStaticMarkup(await page.default({searchParams:Promise.resolve({})}));assert.doesNotMatch(generic,/Google|Registered Customer|token_hash/)
 const staff=renderToStaticMarkup(await page.default({searchParams:Promise.resolve({reason:'staff-google'})}));assert.match(staff,/staff email and password/);assert.doesNotMatch(staff,/252002|token_hash|@example/)
 // QA-03 removed the explanatory paragraph; the existing Google entry remains.
 assert.match(readFileSync('app/login/login-form.tsx','utf8'),/<GoogleAuthButton\s*\/>/)
})
test('existing-account recovery verifies OTP, current protected generation and identity before onboarding marker',async()=>{
 for(const failure of [null,'otp','identity','generation']){
  const calls=[],markers=[];const context={profileId:id,branchId:branch,generation:'00000000-0000-4000-8000-000000252101'}
  const actions=load('app/auth/staff-invite/actions.ts',{'@/web/customer-context.mjs':{cookies:async()=>({set:(...args)=>markers.push(args)})},'@/web/nav':{redirect:path=>{throw Error('REDIRECT:'+path)}},'../../../lib/supabase/server':{createClient:async()=>({auth:{verifyOtp:async value=>{calls.push(value);return {data:{user:{id},session:{access_token:'synthetic'}},error:failure==='otp'?{}:null}},getClaims:async()=>({data:{claims:{sub:failure==='identity'?branch:id}},error:null}),signOut:async()=>calls.push('signout')}})},'../../../lib/auth/staff-onboarding':{resolveStaffOnboardingContext:async()=>context,recordStaffOnboarding:async(c,e)=>{assert.equal(c,context);assert.equal(e,'accepted');calls.push('accepted')}},'../../../lib/supabase/admin':{createAdminClient:()=>({rpc:async(name,p)=>{assert.equal(name,'verify_staff_recovery_generation');assert.deepEqual(p,{p_profile:id,p_generation:context.generation});return {data:failure!=='generation',error:null}}})}})
  const form=new FormData();form.set('tokenHash','synthetic-one-use-token')
  await assert.rejects(actions.continueStaffRecoveryAction(form),failure?/REDIRECT:\/auth\/staff-invite\/error$/:/REDIRECT:\/auth\/staff-invite\/setup$/)
  assert.deepEqual(calls[0],{token_hash:'synthetic-one-use-token',type:'recovery'});assert.equal(markers.length,failure?0:1);assert.equal(calls.includes('accepted'),!failure)
 }
})
