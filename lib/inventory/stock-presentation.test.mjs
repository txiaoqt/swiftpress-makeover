import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve, dirname } from 'node:path'
import test from 'node:test'
import ts from 'typescript'
const cache=new Map()
function load(path) {
 path=resolve(path);if(cache.has(path))return cache.get(path)
 const mod={exports:{}};cache.set(path,mod.exports)
 new Function('module','exports','require',ts.transpileModule(readFileSync(path,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(mod,mod.exports,name=>load(resolve(dirname(path),name+'.ts')))
 return mod.exports
}
const {inventoryStockPresentation:present,parsePhysicalPackageDetails}=load('lib/inventory/stock-presentation.ts')
const {photoPhysicalCount,parsePhotoPaperAccounting}=load('lib/inventory/photo-paper.ts')
const base={code:'a4_bond_paper',baseUnit:'sheet',reportingUnit:'ream',quantityOnHand:1100}
const proof={contract_version:1,status:'verified',version:2,unopened:2,unopened_base:'1000.0000',opened_count:1,opened_base:'100.0000',package_units:[{unit:'ream',unopened:2,unopened_base:'1000.0000',opened_count:1,opened_base:'100.0000'}]}
const groups=[{unit:'pack',capacity:50,count:1,remaining:50,unopened:true,whole:50,partial_count:0},{unit:'pack',capacity:100,count:1,remaining:49.8332,unopened:false,whole:49,partial_count:2}]
const photo={code:'a4_glossy_photo_paper',baseUnit:'sheet',reportingUnit:null,quantityOnHand:99.8332}
test('one compact hierarchy shows Full then In Use; recorded totals appear only in details',()=>{
 const p=present({...base,logicalPackages:proof})
 assert.equal(p.value,'2');assert.equal(p.label,'Full reams');assert.deepEqual(p.secondary,['1 ream in use']);assert.equal(p.unverified,false)
 assert.ok(p.details.some(d=>d.label==='Recorded Base stock'&&d.value==='1,100 sheets'))
 assert.ok(!p.secondary.join('').includes('1,100'))
 const inUse=present({...base,quantityOnHand:100,logicalPackages:{...proof,unopened:0,unopened_base:'0.0000',package_units:[{...proof.package_units[0],unopened:0,unopened_base:'0.0000'}]}})
 assert.equal(inUse.value,'0');assert.deepEqual(inUse.secondary,['1 ream in use'])
})
test('all original fifteen and four Standard inks share Full/In Use conventions without changing eligibility',()=>{
 const paper=['short_bond_paper','long_bond_paper','a4_bond_paper','a4_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a4_c2s_matte_150_paper','a5_c2s_glossy_120_paper','a5_c2s_glossy_150_paper','a5_c2s_matte_150_paper','lamination_unit']
 for(const code of paper)assert.equal(present({...base,code,logicalPackages:proof}).label,'Full reams')
 for(const code of ['tarpaulin_black_ink','tarpaulin_cyan_ink','tarpaulin_magenta_ink','tarpaulin_yellow_ink','tarpaulin_eyelets','black_ink','cyan_ink','magenta_ink','yellow_ink']) {
 const unit=code.endsWith('eyelets')?'pack':'bottle',accounting={...proof,package_units:[{...proof.package_units[0],unit}]}
 const p=present({...base,code,baseUnit:code.endsWith('eyelets')?'piece':'milliliter',reportingUnit:unit,logicalPackages:accounting,logicalBottles:accounting})
 assert.equal(p.value,'2');assert.equal(p.secondary.length,1);assert.match(p.label,/Full (bottles|packages)/)
 if(!code.endsWith('eyelets'))assert.ok(p.details.some(d=>d.label==='Estimation notice'))
 }
})
test('supported missing evidence is Unverified; unsupported and zero balances never invent packages',()=>{
 for(const code of ['a4_bond_paper','black_ink','a4_glossy_photo_paper','a4_matte_photo_paper']) {
 const p=present({...base,code,quantityOnHand:97.5954});assert.equal(p.value,'97.5954');assert.equal(p.unverified,true);assert.deepEqual(p.secondary,[]);assert.deepEqual(p.details,[])
 const zero=present({...base,code,quantityOnHand:0});assert.equal(zero.value,'0');assert.equal(zero.unverified,false);assert.deepEqual(zero.details,[])
 }
 for(const [code,baseUnit]of [['economy_vinyl','square_foot'],['tarpaulin_hem_tape_meter','meter'],['folder_long','piece']]) {
 const p=present({...base,code,baseUnit,quantityOnHand:10});assert.equal(p.value,'10');assert.equal(p.unverified,false);assert.deepEqual(p.details,[])
 }
})
test('verified photo display uses explicit whole and partial counts, never accounting floors or per-sheet remainders',()=>{
 for(const code of ['a4_glossy_photo_paper','a4_matte_photo_paper']) {
 const evidence={contract_version:1,status:'verified',version:1,whole_sheets:99,partial_sheets:2,groups,verified_at:'2026-10-30T00:00:00Z'}
 const p=present({...photo,code,logicalPhotoPaper:evidence});assert.equal(p.value,'99');assert.equal(p.label,'Whole sheets');assert.deepEqual(p.secondary,['2 partial sheets in use'])
 assert.ok(p.details.some(d=>d.value.includes('99.8332 A4 sheets')))
 assert.ok(!p.details.some(d=>d.value.includes('0.8332')))
 assert.ok(p.details.some(d=>d.value.includes('100 sheets')))
 assert.equal(photoPhysicalCount(groups,99.8332).partial,2)
 assert.throws(()=>parsePhotoPaperAccounting({...evidence,partial_sheets:1},code,99.8332))
 assert.throws(()=>parsePhotoPaperAccounting({...evidence,whole_sheets:99.8332},code,99.8332))
 assert.throws(()=>parsePhotoPaperAccounting(evidence,code,97.5954))
 assert.throws(()=>parsePhotoPaperAccounting({...evidence,verified_at:null},code,99.8332))
 }
})
test('photo details round only the combined estimated A4 area and use plain language',()=>{
 for(const [remainder,count,area]of [[0.8332,1,'520'],[0.3884,1,'242'],[1.5954,3,'995']]) {
 const p=present({...photo,quantityOnHand:99+remainder,logicalPhotoPaper:{contract_version:1,status:'verified',version:4,whole_sheets:99,partial_sheets:count,groups:[{unit:'sheet',capacity:1,count:99,remaining:1,unopened:true,whole:1,partial_count:0},{unit:'sheet',capacity:1,count,remaining:remainder,unopened:false,whole:0,partial_count:count}],verified_at:'2026-10-30T00:00:00Z'}})
 assert.equal(p.value,'99');assert.deepEqual(p.secondary,[`${count} partial ${count===1?'sheet':'sheets'} in use`])
 assert.deepEqual(p.details.find(d=>d.label==='Estimated remaining paper area'),{label:'Estimated remaining paper area',value:`≈ ${area} cm²`})
 assert.equal(p.details.find(d=>d.label==='Estimation notice').value,"Estimated from recorded paper consumption. Actual usable size depends on the remaining paper's shape.")
 assert.doesNotMatch(JSON.stringify(p),/sheet.equivalent|\d+\s*[×x]\s*\d+\s*cm/i)
 assert.equal(present({...photo,quantityOnHand:99+remainder}).details.length,0)
 }
})
test('partial-only photo evidence shows zero intact sheets and the actual multiple partial count',()=>{
 const p=present({...photo,quantityOnHand:0.5954,logicalPhotoPaper:{contract_version:1,status:'verified',version:4,whole_sheets:0,partial_sheets:3,groups:[{unit:'sheet',capacity:1,count:3,remaining:0.5954,unopened:false,whole:0,partial_count:3}],verified_at:'2026-10-30T00:00:00Z'}})
 assert.equal(p.value,'0');assert.deepEqual(p.secondary,['3 partial sheets in use'])
})
test('derived pack splits do not weaken the original submission group limit',()=>{
 const groups=Array.from({length:101},()=>({unit:'sheet',capacity:1,count:1,remaining:1,unopened:true,whole:1,partial_count:0}))
 assert.throws(()=>photoPhysicalCount(groups,101))
 assert.equal(parsePhotoPaperAccounting({contract_version:1,status:'verified',version:3,whole_sheets:101,partial_sheets:0,groups,verified_at:'2026-10-30T00:00:00Z'},photo.code,101).whole_sheets,101)
 assert.throws(()=>parsePhotoPaperAccounting({contract_version:1,status:'verified',version:3,whole_sheets:201,partial_sheets:0,groups:Array.from({length:201},()=>groups[0]),verified_at:'2026-10-30T00:00:00Z'},photo.code,201))
})
test('strict photo groups reject guessed capacities, units, partial counts, precision, overflow and malformed evidence',()=>{
 for(const patch of [{capacity:0},{capacity:50.5},{unit:'ream'},{count:0},{count:1.5},{whole:49.8332},{partial_count:0},{partial_count:1.5},{remaining:49.83321},{unopened:true},{partial_count:100}])assert.throws(()=>photoPhysicalCount([groups[0],{...groups[1],...patch}],99.8332))
 assert.throws(()=>photoPhysicalCount([...groups,{}],99.8332));assert.throws(()=>photoPhysicalCount(groups,97.5954))
 assert.throws(()=>parsePhotoPaperAccounting(null,photo.code,99.8332))
 assert.throws(()=>parsePhotoPaperAccounting({contract_version:2},photo.code,99.8332))
 assert.equal(parsePhotoPaperAccounting(undefined,photo.code,99.8332),undefined)
})
test('capacity details retain historical sizes but reject stale versions and inconsistent totals',()=>{
 const capacities={contract_version:1,version:2,verified_at:'2026-10-30T00:00:00Z',capacities:[{unit:'ream',capacity:'500.0000',unopened:2,opened_count:1,opened_base:'100.0000'}]}
 const p=present({...base,logicalPackages:proof,physicalPackageDetails:capacities});assert.ok(p.details.some(d=>d.value==='500 sheets'))
 assert.throws(()=>present({...base,logicalPackages:proof,physicalPackageDetails:{...capacities,version:1}}))
 assert.throws(()=>present({...base,logicalPackages:proof,physicalPackageDetails:{...capacities,capacities:[{...capacities.capacities[0],capacity:'800.0000'}]}}))
 assert.throws(()=>parsePhysicalPackageDetails({...capacities,capacities:[{...capacities.capacities[0],capacity:null}]}))
 assert.throws(()=>present({...base,quantityOnHand:NaN}))
})
