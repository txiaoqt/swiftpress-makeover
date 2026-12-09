import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'
import ts from 'typescript'

function setup({pending=false,result,action=async()=>({message:'Retry safely'})}={}) {
  const exports={}, ref={current:false}
  let callback
  vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./sign-out-form.tsx',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022,jsx:ts.JsxEmit.ReactJSX}}).outputText,{exports,require(name) {
    if(name==='react')return {useRef:()=>ref,useActionState(fn){callback=fn;return [result,fn,pending]}}
    if(name==='react/jsx-runtime')return {jsx:(type,props)=>({type,props}),jsxs:(type,props)=>({type,props})}
    if(name==='next/link')return {default:'Link'}
    assert.equal(name,'next/navigation')
    return {unstable_rethrow(error){if(error.message==='REDIRECT')throw error}}
  }})
  const form=exports.SignOutForm({action,activeSubmissionId:'current-draft',className:'button'})
  return {form,run:formData=>callback(undefined,formData),ref}
}

test('logout form blocks duplicate submission synchronously and resets after a recoverable result',async()=>{
  const flow=setup(), event=()=>({prevented:false,preventDefault(){this.prevented=true}})
  const first=event(),duplicate=event()
  flow.form.props.onSubmit(first);flow.form.props.onSubmit(duplicate)
  assert.equal(first.prevented,false);assert.equal(duplicate.prevented,true)
  assert.match((await flow.run(new FormData())).message,/Retry safely/)
  const retry=event();flow.form.props.onSubmit(retry);assert.equal(retry.prevented,false)
})
test('logout pending state disables the control and exposes busy status',()=>{
  const {form}=setup({pending:true})
  assert.equal(form.props['aria-busy'],true)
  const button=form.props.children.at(-1)
  assert.equal(button.props.disabled,true)
  assert.equal(button.props.children,'Signing out…')
})
test('session-change recovery displays a local alert and sign-in link',()=>{
  const {form}=setup({result:{message:'Session changed',signInAgain:true}})
  const alert=form.props.children[1]
  assert.equal(alert.props.role,'alert')
  assert.equal(alert.props.children[0],'Session changed')
  assert.match(JSON.stringify(alert),/\/login/)
  assert.equal(form.props.children[0].props.value,'current-draft')
})
test('client transport failure stays at the control without exposing provider details',async()=>{
  const flow=setup({action:async()=>{throw Error('private provider detail')}})
  const result=await flow.run(new FormData())
  assert.match(result.message,/try again/i);assert.doesNotMatch(result.message,/private/)
  assert.equal(flow.ref.current,false)
})
test('framework redirects remain control flow rather than failed logout messages',async()=>{
  const flow=setup({action:async()=>{throw Error('REDIRECT')}})
  await assert.rejects(flow.run(new FormData()),/REDIRECT/)
  assert.equal(flow.ref.current,false)
})
