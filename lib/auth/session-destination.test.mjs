import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import ts from 'typescript'
function run(role,claimsError=null,rpcError=null){const exports={};let reads=0;new Function('exports','require',ts.transpileModule(readFileSync(new URL('../../app/auth/session/page.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText)(exports,n=>{
 if(n==='next/navigation')return{redirect:path=>{throw Error('REDIRECT:'+path)}}
 if(n==='../../../lib/supabase/server')return{createClient:async()=>({auth:{getClaims:async()=>({data:{claims:{sub:'current'}},error:claimsError})},rpc:async()=>{reads++;return{data:role,error:rpcError}}})}
 throw Error(n)
 });return{read:exports.default,reads:()=>reads}}
for(const [role,path] of [['customer','/branch-selection'],['branch_admin','/staff'],['super_admin','/super-admin'],[null,'/auth/error']])test('account switch resolves '+role+' through current server authority',async()=>{const h=run(role);await assert.rejects(h.read,new RegExp('REDIRECT:'+path));assert.equal(h.reads(),1)})
test('temporary Auth fault retains session without choosing a role',async()=>{const h=run('super_admin',{status:503});await assert.rejects(h.read,/temporarily unavailable/);assert.equal(h.reads(),0)})
test('rejected Auth and unverified role cannot reach another account workspace',async()=>{await assert.rejects(run('super_admin',{status:401}).read,/REDIRECT:\/login/);await assert.rejects(run('super_admin',null,{code:'57014'}).read,/could not be verified/)})
