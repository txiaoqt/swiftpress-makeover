import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import vm from 'node:vm'
import ts from 'typescript'

for (const outcome of ['success', 'auth-error', 'transport-error', 'client-error']) {
  test(`staff sign-out ${outcome} reports truthfully and protects provider details`, async () => {
    const exports = {}, calls = []
    const code = ts.transpileModule(readFileSync(new URL('./staff-sign-out.ts', import.meta.url),'utf8'), {compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
    vm.runInNewContext(code,{exports,require(name) {
      if(name==='server-only') return {}
      if(name==='next/navigation') return {unstable_rethrow(error) { if(error.message.startsWith('REDIRECT:')) throw error },redirect(path) {calls.push(path);throw Error('REDIRECT:'+path)}}
      assert.equal(name,'../supabase/server')
      return {createClient:async()=>{
        if(outcome==='client-error') throw Error('private config detail')
        return {auth:{signOut:async args=>{assert.equal(args.scope,'local');calls.push('signOut');if(outcome==='transport-error')throw Error('private provider detail');return {error:outcome==='auth-error'?{message:'private auth detail'}:null}}}}
      }}
    }})
    if(outcome==='success') {
      await assert.rejects(exports.signOutStaff(),/REDIRECT:\/login/)
      assert.deepEqual(calls,['signOut','/login'])
    } else {
      const result=await exports.signOutStaff()
      assert.match(result.message,/try again/i)
      assert.doesNotMatch(result.message,/private/)
      assert.equal(calls.includes('/login'),false)
    }
  })
}
