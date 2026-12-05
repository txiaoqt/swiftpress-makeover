import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
function harness(path='/staff/orders'){
 let callback,renderState=false,reloads=0,unsubscribed=0;const destinations=[];const effects=[],scheduled=[],listeners=new Map();let current={user:{id:'A'}}
 const exports={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./session-change-boundary.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText,{exports,require:name=>{
  if(name==='react')return{useEffect:fn=>effects.push(fn),useState:()=>[renderState,v=>renderState=v]}
  if(name==='react/jsx-runtime')return{jsx:(type,props)=>({type,props})}
  if(name==='../lib/supabase/client')return{createClient:()=>({auth:{getSession:async()=>({data:{session:current},error:null}),onAuthStateChange:fn=>{callback=fn;return{data:{subscription:{unsubscribe:()=>unsubscribed++}}}}}})}
  throw Error(name)
 },document:{visibilityState:'visible',addEventListener:(n,f)=>listeners.set(n,f),removeEventListener:n=>listeners.delete(n)},window:{addEventListener:(n,f)=>listeners.set(n,f),removeEventListener:n=>listeners.delete(n),location:{pathname:path,replace:path=>{reloads++;destinations.push(path)}},setTimeout:fn=>scheduled.push(fn)}})
 const render=()=>exports.SessionChangeBoundary({children:'protected A'});render();const cleanup=effects.shift()()
 return{render,destinations,focus:()=>listeners.get('focus')(),setSession:id=>current=id?{user:{id}}:null,event:(event,id)=>callback(event,id?{user:{id}}:null),reloads:()=>reloads,flush:()=>scheduled.splice(0).forEach(fn=>fn()),cleanup,unsubscribed:()=>unsubscribed}
}
test('another tab account switch hides the old tree before a fresh server-authorized page',()=>{
 const h=harness();h.event('INITIAL_SESSION','A');h.event('TOKEN_REFRESHED','A');assert.equal(h.reloads(),0);assert.equal(h.render(),'protected A')
 h.event('SIGNED_IN','B');assert.notEqual(h.render(),'protected A');assert.equal(h.reloads(),0,'navigation leaves the Auth callback');h.flush();assert.equal(h.reloads(),1);assert.deepEqual(h.destinations,['/auth/session'])
 h.event('SIGNED_IN','C');h.flush();assert.equal(h.reloads(),1,'collapse duplicate events');h.cleanup();assert.equal(h.unsubscribed(),1)
})
test('same-browser logout clears the old view without signing out another device or cancelling drafts',()=>{const h=harness('/order/draft/a');h.event('INITIAL_SESSION','A');h.event('SIGNED_OUT',null);assert.notEqual(h.render(),'protected A');h.flush();assert.equal(h.reloads(),1);assert.deepEqual(h.destinations,['/login'])})
test('Guest/public routes are not interrupted by Registered account changes',()=>{for(const path of ['/guest/order/draft/a','/login','/']){const h=harness(path);h.event('INITIAL_SESSION','A');h.event('SIGNED_IN','B');h.flush();assert.equal(h.reloads(),0);assert.equal(h.render(),'protected A');h.cleanup()}})

test('foreground detects a cookie-only server sign-in in another tab without an SDK event',async()=>{const h=harness('/orders');h.event('INITIAL_SESSION','A');h.setSession('B');await h.focus();assert.notEqual(h.render(),'protected A');h.flush();assert.equal(h.reloads(),1);h.cleanup()})
