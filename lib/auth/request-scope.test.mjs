import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import ts from 'typescript'
const require=createRequire(import.meta.url)
const react=require(require.resolve('react').replace(/index\.js$/,'cjs/react.react-server.development.js'))
const internals=react.__SERVER_INTERNALS_DO_NOT_USE_OR_WARN_USERS_THEY_CANNOT_UPGRADE
for(const [file,fn,role] of [['branch-admin','requireBranchAdmin','branch_admin'],['super-admin','requireSuperAdmin','super_admin'],['registered-customer','requireRegisteredCustomer','customer']])test(`${role} authority deduplicates within a render and is fresh for another request/account`,async()=>{
 const previous=internals.A;let account='A',clients=0,claims=0,rpcs=0;const exports={}
 const scope=()=>{const entries=new Map();internals.A={getCacheForType(factory){if(!entries.has(factory))entries.set(factory,factory());return entries.get(factory)}}}
 try{new Function('exports','require',ts.transpileModule(readFileSync(new URL('./'+file+'.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(exports,name=>{
  if(name==='react')return react
  if(name==='../backend/read-recovery')return {readWithRecovery:(_,read)=>read()}
  if(name==='../backend/rpc-failure')return {isTemporaryDependencyFailure:()=>false}
  if(name==='@/web/nav')return{redirect:path=>{throw Error('redirect:'+path)}}
  if(name==='@/web/customer-context.mjs')return{cookies:async()=>({get:()=>undefined})}
  if(name==='../supabase/server')return{createClient:async()=>{clients++;const current=account;return{auth:{getClaims:async()=>{claims++;return{data:{claims:{sub:current}},error:null}}},rpc:async name=>{rpcs++;return{data:name==='current_branch_id'?'branch-'+current:role,error:null}}}}}
  throw Error(name)
 });scope();const first=exports[fn]();assert.equal(first,exports[fn]());await Promise.all([first,exports[fn](),exports[fn]()]);assert.equal(clients,1);assert.equal(claims,1);assert.equal(rpcs,role==='branch_admin'?2:1)
 account='B';scope();const next=await exports[fn]();assert.equal(clients,2);assert.equal(claims,2);assert.notEqual(next.supabase,(await first).supabase);if(role==='branch_admin')assert.equal(next.branchId,'branch-B')
 }finally{internals.A=previous}
})
