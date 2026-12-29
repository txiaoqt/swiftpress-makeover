import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import test from 'node:test'
import ts from 'typescript'
const mod={exports:{}}
new Function('module','exports',ts.transpileModule(readFileSync('lib/inventory/photo-paper.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(mod,mod.exports)
const {photoObservedCount:count,parsePhotoPaperAccounting:parse}=mod.exports
const whole=n=>({unit:'sheet',capacity:1,count:n,unopened:true,whole:1,partial_count:0})
const partial=n=>({unit:'sheet',capacity:1,count:n,unopened:false,whole:0,partial_count:n})
test('actual whole and partial counts never contain a remaining-area value',()=>{
 for(const n of [1,2,3]){const p=count([whole(99),partial(n)]);assert.equal(p.whole,99);assert.equal(p.partial,n);assert.ok(p.groups.every(g=>!('remaining' in g)))}
 assert.deepEqual(count([]),{whole:0,partial:0,groups:[]})
 assert.equal(count([{unit:'pack',capacity:50,count:2,whole:50,partial_count:0,unopened:true}]).whole,100)
 assert.equal(count([{unit:'pack',capacity:100,count:1,whole:99,partial_count:1,unopened:false}]).partial,1)
})
test('invalid counts, guessed units/capacities and precision fields are rejected',()=>{
 for(const patch of [{count:1.5},{count:0},{capacity:0},{whole:0.5},{partial_count:-1},{unit:'ream'},{remaining:0.8332}])assert.throws(()=>count([{...partial(1),...patch}]))
 assert.throws(()=>count([{unit:'pack',capacity:100,count:1,whole:99,partial_count:2,unopened:false}]))
 assert.throws(()=>count(Array.from({length:101},()=>whole(1))))
})
test('unresolved observed evidence is separate from exact stock and remains readable after consumption',()=>{
 const observation={request_id:'00000000-0000-4000-8000-000000254001',version:1,groups:[whole(99),partial(1)],whole_sheets:99,partial_sheets:1,recorded_at:'2026-10-31T00:00:00Z',recorded_balance:99.8332}
 const p={contract_version:1,count_contract_version:1,status:'unresolved',version:1,whole_sheets:null,partial_sheets:null,groups:null,verified_at:null,observation}
 assert.equal(parse(p,'a4_matte_photo_paper',99.8332).observation.partial_sheets,1)
 assert.equal(parse({...p,version:2},'a4_matte_photo_paper',99.6).observation.recorded_balance,99.8332)
 assert.equal(parse({...p,observation:{...observation,recorded_balance:0}},'a4_matte_photo_paper',0).status,'unresolved')
 for(const patch of [{whole_sheets:100},{partial_sheets:2},{version:2},{request_id:'bad'},{recorded_at:null}])assert.throws(()=>parse({...p,observation:{...observation,...patch}},'a4_matte_photo_paper',99.8332))
 assert.throws(()=>parse({...p,status:'verified'},'a4_matte_photo_paper',99.8332))
 assert.throws(()=>parse({...p,status:'verified',whole_sheets:100,partial_sheets:0,groups:[{...whole(100),remaining:1}],verified_at:observation.recorded_at,observation:{...observation,groups:[whole(99)],whole_sheets:99,partial_sheets:0,recorded_balance:100}},'a4_matte_photo_paper',100))
 assert.throws(()=>parse({...p,count_contract_version:2},'a4_matte_photo_paper',99.8332))
})
test('QA-02 changes class attributes only and QA-03 deletes only the specified paragraph',()=>{
 // Compare the exact QA release to its parent. Later portal work changed both files.
 const staff='components/super-admin/staff-management.tsx',login='app/login/login-form.tsx'
 const corrected=path=>execFileSync('git',['show','01c8b19:'+path],{encoding:'utf8'}).replaceAll('\r\n','\n')
 const baseline=path=>execFileSync('git',['show','01c8b19^:'+path],{encoding:'utf8'}).replaceAll('\r\n','\n')
 assert.equal(corrected(staff).replace("staff.email ?? 'Identity temporarily unavailable'",'staff.email').replaceAll('\r\n','\n').replace(/className="[^"]*"/g,'className=""'),baseline(staff).replace(/className="[^"]*"/g,'className=""'))
 const paragraph='          <p className="mt-2 text-center text-xs leading-5 text-slate-600">Google sign-in is for Registered Customers only. Branch Admins and Super Admins must use their staff email and password.</p>\n'
 assert.ok(!readFileSync(login,'utf8').includes('Google sign-in is for Registered Customers only.'))
 assert.equal(corrected(login).replaceAll('\r\n','\n'),baseline(login).replace(paragraph,''))
})
