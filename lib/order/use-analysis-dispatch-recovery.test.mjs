import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

function harness() {
  let slots=[],cursor=0,pendingEffects=[],timers=new Map(),serial=0,calls=[]
  const react={startTransition:callback=>callback(),useRef:initial=>{const n=cursor++;return slots[n]??(slots[n]={current:initial})},
    useEffect:(callback,deps)=>{const n=cursor++,old=slots[n];if(!old||deps.some((x,i)=>x!==old.deps[i]))pendingEffects.push(()=>{old?.cleanup?.();slots[n]={deps,cleanup:callback()}})}}
  const window={setTimeout:(callback,delay)=>{const id=++serial;timers.set(id,{callback,delay});return id},clearTimeout:id=>timers.delete(id)}
  const load=(name,deps)=>{const module={exports:{}};new Function('exports','require','window',ts.transpileModule(readFileSync(new URL(name,import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(module.exports,key=>deps[key],window);return module.exports}
  const scheduler=load('./analysis-dispatch-recovery.ts',{})
  const hook=load('./use-analysis-dispatch-recovery.ts',{'react':react,'./analysis-dispatch-recovery':scheduler}).useAnalysisDispatchRecovery
  const recover=async(id,queuedOnly)=>{calls.push({id,queuedOnly})}
  return {calls,timers,render:(pending,cycle)=>{cursor=0;hook('submission-a',pending,cycle,recover);pendingEffects.splice(0).forEach(run=>run())},
    fire:async()=>{const entries=[...timers.entries()];timers.clear();for(const [,entry] of entries){assert.equal(entry.delay,30000);entry.callback()}await Promise.resolve();await Promise.resolve()},
    unmount:()=>{slots.forEach(slot=>slot?.cleanup?.());slots=[]}}
}

test('first and second explicit request cycles each receive one 30-second opportunity',async()=>{
  const h=harness();h.render(false,0)
  assert.equal(h.calls.length,1,'return reconciliation occurs once on mount')
  assert.equal(h.timers.size,0,'unrequested upload has no timer')
  h.render(true,1);h.render(true,1);assert.equal(h.timers.size,1)
  await h.fire();assert.deepEqual(h.calls.at(-1),{id:'submission-a',queuedOnly:true})
  h.render(true,1);assert.equal(h.timers.size,0,'same cycle cannot rearm')
  h.render(true,2);assert.equal(h.timers.size,1)
  await h.fire();assert.equal(h.calls.filter(x=>x.queuedOnly).length,2)
  h.render(true,2);assert.equal(h.timers.size,0);h.unmount()
})

test('new cycle replaces an outstanding timer; terminal state and unmount cancel it',()=>{
  const h=harness();h.render(true,1);const first=[...h.timers.keys()][0]
  h.render(true,2);assert.equal(h.timers.size,1);assert.equal(h.timers.has(first),false)
  h.render(false,2);assert.equal(h.timers.size,0)
  h.render(true,3);assert.equal(h.timers.size,1);h.unmount();assert.equal(h.timers.size,0)
})
