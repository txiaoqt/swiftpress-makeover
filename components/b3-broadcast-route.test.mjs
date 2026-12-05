import assert from 'node:assert/strict'
import test from 'node:test'
import vm from 'node:vm'
import { readFileSync } from 'node:fs'
import ts from 'typescript'

function harness(role) {
 const state=[],listeners=new Map(),effects=[],calls=[];let cursor=0,verification=true,refreshes=0
 const node=(type,props)=>({type,props:props??{}})
 const react={Suspense:({children})=>children,useState:initial=>{const i=cursor++;if(!(i in state))state[i]=typeof initial==='function'?initial():initial;return [state[i],value=>{state[i]=typeof value==='function'?value(state[i]):value}]},useRef:initial=>({current:initial}),useEffect:fn=>effects.push(fn)}
 const document={visibilityState:'visible',addEventListener:(n,fn)=>listeners.set('document:'+n,fn),removeEventListener:n=>listeners.delete('document:'+n)}
 const window={addEventListener:(n,fn)=>listeners.set(n,fn),removeEventListener:n=>listeners.delete(n)}
 const verify=async(...args)=>{calls.push(args);if(verification instanceof Error)throw verification;return verification}
 const mocks={react,'react/jsx-runtime':{jsx:node,jsxs:node,Fragment:({children})=>children},'next/navigation':{useRouter:()=>({refresh(){refreshes++}}),usePathname:()=>'/super-admin/staff',useSearchParams:()=>({toString:()=>''})},'../app/staff/broadcast-scope-action':{verifyStaffBroadcastScope:verify},'../app/super-admin/configuration/broadcast-scope-action':{verifySuperBroadcastScope:verify},'../lib/supabase/client':{createClient:()=>({})},'../lib/sync/b3-route-topics':{staffB3Topics:()=>[],superB3Topics:()=>[]},'../lib/sync/guarded-protected-read':{},'../lib/sync/use-private-broadcast-refresh':{usePrivateBroadcastRefresh(){throw Error('A page without topics must not subscribe')}}}
 const exports={};vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./b3-broadcast-route.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText,{exports,require:n=>{assert.ok(n in mocks,n);return mocks[n]},window,document})
 function text(value){if(value==null||value===false)return '';if(Array.isArray(value))return value.map(text).join(' ');if(typeof value!=='object')return String(value);if(typeof value.type==='function')return text(value.type(value.props));return text(value.props.children)}
 const render=()=>{cursor=0;return text(exports.B3BroadcastRoute({accountId:'account-A',branchId:role==='branch_admin'?'branch-A':undefined,role,children:'protected workspace'}))}
 render();const cleanups=effects.splice(0).map(effect=>effect())
 return {render,calls,focus:()=>listeners.get('focus')(),show:persisted=>listeners.get('pageshow')({persisted}),setVerification:value=>verification=value,refreshes:()=>refreshes,dispose:()=>cleanups.forEach(fn=>fn?.()),listeners}
}
for(const role of ['branch_admin','super_admin'])test(`${role}: a page without live topics rechecks foreground access and recovers from an outage`,async()=>{
 const h=harness(role)
 assert.match(h.render(),/protected workspace/)
 assert.equal(h.calls.length,0,'no extra request or subscription on mount')
 await h.show(false);assert.equal(h.calls.length,0,'initial page show does not duplicate verification')
 h.setVerification(new Error('temporary dependency outage'));await h.focus()
 assert.match(h.render(),/protected workspace/)
 assert.match(h.render(),/temporarily unavailable/)
 assert.equal(h.refreshes(),0)
 h.setVerification(false);await h.focus()
 assert.doesNotMatch(h.render(),/protected workspace/)
 assert.match(h.render(),/Access changed/)
 assert.equal(h.refreshes(),1)
 h.setVerification(true);await h.focus()
 assert.match(h.render(),/protected workspace/)
 assert.doesNotMatch(h.render(),/temporarily unavailable|Access changed/)
 assert.deepEqual(h.calls[0],role==='branch_admin'?['account-A','branch-A']:['account-A'])
 await h.show(true);assert.match(h.render(),/protected workspace/)
 h.dispose();assert.equal(h.listeners.size,0)
})
