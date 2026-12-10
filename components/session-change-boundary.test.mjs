import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
function harness(path='/staff/orders'){
 let callback,renderState=false,reloads=0,unsubscribed=0;const destinations=[];const effects=[],scheduled=[],listeners=new Map();let current={user:{id:'A'}}
 let readSession=async()=>({data:{session:current},error:null})
 let verifyUser=async()=>({data:{user:current?.user??null},error:null})
 const location={pathname:path,replace:path=>{reloads++;destinations.push(path)}}
 const exports={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./session-change-boundary.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText,{exports,require:name=>{
  if(name==='react')return{useEffect:fn=>effects.push(fn),useState:()=>[renderState,v=>renderState=v]}
  if(name==='react/jsx-runtime')return{jsx:(type,props)=>({type,props})}
  if(name==='../lib/supabase/client')return{createClient:()=>({auth:{getSession:()=>readSession(),getUser:()=>verifyUser(),onAuthStateChange:fn=>{callback=fn;return{data:{subscription:{unsubscribe:()=>unsubscribed++}}}}}})}
  throw Error(name)
 },document:{visibilityState:'visible',addEventListener:(n,f)=>listeners.set(n,f),removeEventListener:n=>listeners.delete(n)},window:{addEventListener:(n,f)=>listeners.set(n,f),removeEventListener:n=>listeners.delete(n),location,setTimeout:fn=>scheduled.push(fn)}})
 const render=()=>exports.SessionChangeBoundary({children:'protected A'});render();const cleanup=effects.shift()()
 return{render,destinations,focus:()=>listeners.get('focus')(),setSession:id=>current=id?{user:{id}}:null,event:(event,id)=>callback(event,id?{user:{id}}:null),reloads:()=>reloads,flush:()=>scheduled.splice(0).forEach(fn=>fn()),cleanup,unsubscribed:()=>unsubscribed,setRead:fn=>readSession=fn,setVerify:fn=>verifyUser=fn,navigate:path=>location.pathname=path}
}
test('another tab account switch hides the old tree before a fresh server-authorized page',()=>{
 const h=harness();h.event('INITIAL_SESSION','A');h.event('TOKEN_REFRESHED','A');assert.equal(h.reloads(),0);assert.equal(h.render(),'protected A')
 h.event('SIGNED_IN','B');assert.notEqual(h.render(),'protected A');assert.equal(h.reloads(),0,'navigation leaves the Auth callback');h.flush();assert.equal(h.reloads(),1);assert.deepEqual(h.destinations,['/auth/session'])
 h.event('SIGNED_IN','C');h.flush();assert.equal(h.reloads(),1,'collapse duplicate events');h.cleanup();assert.equal(h.unsubscribed(),1)
})
test('same-browser logout clears the old view without signing out another device or cancelling drafts',()=>{const h=harness('/order/draft/a');h.event('INITIAL_SESSION','A');h.event('SIGNED_OUT',null);assert.notEqual(h.render(),'protected A');h.flush();assert.equal(h.reloads(),1);assert.deepEqual(h.destinations,['/login'])})
test('Guest/public routes are not interrupted by Registered account changes',()=>{for(const path of ['/guest/order/draft/a','/login','/']){const h=harness(path);h.event('INITIAL_SESSION','A');h.event('SIGNED_IN','B');h.flush();assert.equal(h.reloads(),0);assert.equal(h.render(),'protected A');h.cleanup()}})

test('foreground detects a cookie-only server sign-in in another tab without an SDK event',async()=>{const h=harness('/orders');h.event('INITIAL_SESSION','A');h.setSession('B');await h.focus();assert.notEqual(h.render(),'protected A');h.flush();assert.equal(h.reloads(),1);h.cleanup()})

test('initial empty session followed by the first signed-in identity preserves the order',()=>{
 const h=harness('/order/draft/a');h.event('INITIAL_SESSION',null);h.event('SIGNED_IN','A');h.flush()
 assert.equal(h.render(),'protected A');assert.deepEqual(h.destinations,[]);h.cleanup()
})

test('cookie-only SSR login after an empty public initialization does not reset branch selection',async()=>{
 const h=harness('/login');h.event('INITIAL_SESSION',null);h.navigate('/order/draft/a');await h.focus();h.flush()
 assert.equal(h.render(),'protected A');assert.deepEqual(h.destinations,[]);h.cleanup()
})

for(const result of [null,'B'])test('a newer same-account Auth event supersedes a delayed '+result+' foreground read',async()=>{
 const h=harness('/order/draft/a');h.event('INITIAL_SESSION','A');let resolve
 h.setRead(()=>new Promise(done=>resolve=done));const pending=h.focus();h.event('TOKEN_REFRESHED','A')
 resolve({data:{session:result?{user:{id:result}}:null},error:null});await pending;h.flush()
 assert.equal(h.render(),'protected A');assert.deepEqual(h.destinations,[]);h.cleanup()
})

test('empty foreground read verifies the current user without unmounting the order',async()=>{
 const h=harness('/order/draft/a');h.event('INITIAL_SESSION','A');h.setRead(async()=>({data:{session:null},error:null}))
 await h.focus();h.flush();assert.equal(h.render(),'protected A');assert.deepEqual(h.destinations,[]);h.cleanup()
})

for(const fault of ['returned','thrown'])test('temporary '+fault+' verification fault retains the active order and can recover on focus',async()=>{
 const h=harness('/order/draft/a');h.event('INITIAL_SESSION','A');h.setSession(null)
 h.setVerify(async()=>{if(fault==='thrown')throw Error('network');return{data:{user:null},error:{name:'AuthRetryableFetchError'}}})
 await h.focus();h.flush();assert.equal(h.render(),'protected A');assert.equal(h.reloads(),0)
 h.setSession('A');await h.focus();h.flush();assert.equal(h.render(),'protected A');assert.equal(h.reloads(),0);h.cleanup()
})

test('a newer Auth event supersedes a delayed user verification',async()=>{
 const h=harness('/order/draft/a');h.event('INITIAL_SESSION','A');h.setSession(null);let resolve
 h.setVerify(()=>new Promise(done=>resolve=done));const pending=h.focus();await new Promise(done=>setImmediate(done))
 h.event('TOKEN_REFRESHED','A');resolve({data:{user:null},error:null});await pending;h.flush()
 assert.equal(h.render(),'protected A');assert.equal(h.reloads(),0);h.cleanup()
})

for(const error of [null,{name:'AuthSessionMissingError'}])test('confirmed foreground session loss still protects the previous account view '+JSON.stringify(error),async()=>{
 const h=harness('/orders');h.event('INITIAL_SESSION','A');h.setSession(null);h.setVerify(async()=>({data:{user:null},error}))
 await h.focus();assert.notEqual(h.render(),'protected A');h.flush();assert.deepEqual(h.destinations,['/login']);h.cleanup()
})

test('unmount invalidates an outstanding read and deferred navigation',async()=>{
 const h=harness('/orders');h.event('INITIAL_SESSION','A');let resolve
 h.setRead(()=>new Promise(done=>resolve=done));const pending=h.focus();h.cleanup()
 resolve({data:{session:{user:{id:'B'}}},error:null});await pending;h.flush();assert.equal(h.reloads(),0)
 const other=harness('/orders');other.event('INITIAL_SESSION','A');other.event('SIGNED_IN','B');other.cleanup();other.flush();assert.equal(other.reloads(),0)
})

test('a read begun on another route cannot interrupt the newly opened order',async()=>{
 const h=harness('/account');h.event('INITIAL_SESSION','A');let resolve
 h.setRead(()=>new Promise(done=>resolve=done));const pending=h.focus();h.navigate('/order/draft/a')
 resolve({data:{session:null},error:null});await pending;h.flush()
 assert.equal(h.render(),'protected A');assert.equal(h.reloads(),0);h.cleanup()
})
