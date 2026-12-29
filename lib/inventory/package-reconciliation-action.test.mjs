import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'
const branch='00000000-0000-4000-8000-000000250001', itemId='00000000-0000-4000-8000-000000250002', key='00000000-0000-4000-8000-000000250003'
function fixture({result={data:{already_applied:false,version:1},error:null},missing=false,reread=false,denied=false,current={},configuration={},missingItem=false,malformedReread=false}={}) {
 const calls=[]
 const item={inventory_item_id:itemId,item_is_active:true,base_unit:'sheet',reporting_unit:'ream',units_per_reporting_unit:500,quantity_on_hand:1000,...configuration,logical_packages:missing?undefined:{contract_version:1,status:'unresolved',version:0}}
 const mocks={'node:crypto':{randomUUID:()=>branch},'@/web/invalidation':{revalidatePath:()=>{}},
 '../../../lib/auth/super-admin':{requireSuperAdmin:async()=>{if(denied)throw Error('Denied');return {supabase:{rpc:async(name,params)=>{
 calls.push([name,params]);assert.ok(calls.filter(([call])=>call==='reconcile_inventory_packages').length<=1,'at most one reconciliation RPC per invocation')
 if(name==='reconcile_inventory_packages'||name==='record_photo_paper_count')return typeof result==='function'?result(params,item):result
 return {data:malformedReread&&calls.length>1?null:{items:missingItem&&calls.length>1?[]:[calls.length>1?{...item,logical_packages:{contract_version:1,status:'verified',version:1},...current}:item]},error:reread&&calls.length>1?{code:'42501'}:null}
 }}}}},'../../../lib/super-admin/inventory-administration':{parseInventorySnapshot:v=>v}}
 const photo={exports:{}}
 new Function('module','exports',ts.transpileModule(readFileSync('lib/inventory/photo-paper.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText)(photo,photo.exports)
 mocks['../../../lib/inventory/photo-paper']=photo.exports
 const mod={exports:{}}
 const js=ts.transpileModule(readFileSync('app/super-admin/inventory/package-action.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText
 new Function('module','exports','require',js)(mod,mod.exports,n=>{if(n in mocks)return mocks[n];throw Error(n)})
 const form=new FormData()
 for(const [k,v]of Object.entries({branch_id:branch,inventory_item_id:itemId,idempotency_key:key,expected_balance:'1000',expected_version:'0',group_count:'1',physically_verified:'yes',evidence:'Synthetic physical receiving count',group_0_kind:'unopened',group_0_unit:'ream',group_0_count:'2',group_0_capacity:'500'}))form.set(k,v)
 return {calls,form,run:()=>mod.exports.reconcileInventoryPackagesAction({status:'idle',message:'',idempotencyKey:key},form)}
}

test('photo evidence uses explicit sheets and original pack capacities without a reporting conversion',async()=>{
 const groups=[{unit:'pack',capacity:50,count:1,remaining:50,unopened:true,whole:50,partial_count:0},{unit:'pack',capacity:100,count:1,remaining:49.8332,unopened:false,whole:49,partial_count:2}]
 const f=fixture({configuration:{code:'a4_glossy_photo_paper',reporting_unit:null,quantity_on_hand:99.8332,logical_photo_paper:{contract_version:1,status:'unresolved',version:0}},current:{logical_photo_paper:{contract_version:1,status:'verified',version:1}}})
 f.form.set('expected_balance','99.8332');f.form.set('group_count','2');f.form.set('photo_groups',JSON.stringify(groups))
 assert.equal((await f.run()).outcome,'verified')
 assert.deepEqual(f.calls[1][1].p_packages,groups);assert.equal(f.calls[1][1].p_expected_balance,99.8332);assert.equal(f.calls[1][1].p_expected_version,0);assert.equal(f.calls[1][1].p_request,key)
 assert.equal(f.calls.filter(([name])=>name==='reconcile_inventory_packages').length,1)
})
test('photo action rejects fabricated fractional counts and does not fall back without the protected capability',async()=>{
 for(const patch of [{whole:99.8332},{partial_count:0},{unit:'ream'},{remaining:1}]) {
 const f=fixture({configuration:{code:'a4_matte_photo_paper',reporting_unit:null,quantity_on_hand:99.8332,logical_photo_paper:{contract_version:1,status:'unresolved',version:0}}})
 f.form.set('expected_balance','99.8332');f.form.set('photo_groups',JSON.stringify([{unit:'pack',capacity:100,count:1,remaining:99.8332,unopened:false,whole:99,partial_count:2,...patch}]))
 assert.equal((await f.run()).outcome,'rejected');assert.equal(f.calls.length,1)
 }
 const unavailable=fixture({configuration:{code:'a4_matte_photo_paper',reporting_unit:null}})
 assert.equal((await unavailable.run()).outcome,'unresolved');assert.equal(unavailable.calls.length,1)
})
test('package count action requires Super Admin and explicit evidence before any mutation',async()=>{
 await assert.rejects(fixture({denied:true}).run(),/Denied/)
 for(const field of ['physically_verified','evidence','idempotency_key']) {
 const f=fixture();f.form.delete(field);assert.equal((await f.run()).status,'error');assert.equal(f.calls.length,0)
 }
 const f=fixture();f.form.set('group_0_capacity','500.5');assert.equal((await f.run()).status,'error');assert.equal(f.calls.length,1)
})
test('count action sends original package evidence through the protected RPC and rereads before success',async()=>{
 const f=fixture();const result=await f.run();assert.equal(result.status,'success');assert.notEqual(result.idempotencyKey,key)
 assert.deepEqual(f.calls.map(c=>c[0]),['get_super_admin_inventory','reconcile_inventory_packages','get_super_admin_inventory'])
 assert.deepEqual(f.calls[1][1].p_packages,[{unit:'ream',capacity:500,count:2,remaining:500,unopened:true}])
 assert.equal(f.calls[1][1].p_request,key)
 const replay=fixture({result:{data:{already_applied:true},error:null}});assert.equal((await replay.run()).status,'success')
})
test('missing contracts, operational errors, malformed present responses and uncertain rereads retain the same request',async()=>{
 for(const result of [{data:null,error:{code:'PGRST202'}},{data:null,error:{code:'42883'}},{data:null,error:{code:'PT409'}},{data:null,error:{code:'42501'}},
 {data:null,error:{code:'23505'}},{data:null,error:{code:'XX000'}},{data:{},error:null},{data:{already_applied:false},error:null},{data:{already_applied:true,version:'bad'},error:null}]) {
 const f=fixture({result});const r=await f.run();assert.equal(r.status,'error');assert.equal(r.idempotencyKey,key);assert.equal(f.calls.length,2)
 }
 const missing=fixture({missing:true});assert.equal((await missing.run()).status,'error');assert.equal(missing.calls.length,1)
 const uncertain=fixture({reread:true});assert.equal((await uncertain.run()).idempotencyKey,key)
})

test('optional notes produce stable audit evidence without inventing actor or timestamp',async()=>{
 const f=fixture();f.form.delete('evidence');f.form.set('notes','');f.form.set('actor','forged');f.form.set('timestamp','forged')
 assert.equal((await f.run()).outcome,'verified')
 assert.equal(f.calls[1][1].p_evidence,'Administrator confirmed a physical count of these packages and contents.')
 assert.equal(f.calls[1][1].p_request,key)
 assert.equal(f.calls.filter(([name])=>name==='reconcile_inventory_packages').length,1)
 const noted=fixture();noted.form.delete('evidence');noted.form.set('notes','Different original labels checked')
 await noted.run();assert.match(noted.calls[1][1].p_evidence,/Notes: Different original labels checked$/)
 const denied=fixture();denied.form.set('notes','');denied.form.delete('physically_verified');await denied.run();assert.equal(denied.calls.length,0)
})

function assertSingleMutation(fixture, result) {
 assert.equal(result.idempotencyKey,key)
 const mutations=fixture.calls.filter(([name])=>name==='reconcile_inventory_packages')
 assert.equal(mutations.length,1)
 assert.equal(mutations[0][1].p_request,key)
}
test('matching verified authoritative version and Base balance confirm the current physical count',async()=>{
 const f=fixture();const result=await f.run()
 assert.equal(result.status,'success');assert.match(result.message,/Physical package count verified/)
 assert.equal(f.calls.filter(([name])=>name==='reconcile_inventory_packages').length,1)
})
test('recorded reconciliation followed by unresolved tracking never claims current verification',async()=>{
 const f=fixture({current:{logical_packages:{contract_version:1,status:'unresolved',version:1}}})
 const result=await f.run();assert.equal(result.status,'error');assert.match(result.message,/current package verification could not be confirmed/)
 assertSingleMutation(f,result)
})
test('newer or stale tracking, changed Base balance and inconsistent RPC version retain the original request',async()=>{
 for(const current of [{logical_packages:{contract_version:1,status:'verified',version:2}},
  {logical_packages:{contract_version:1,status:'verified',version:0}}, {quantity_on_hand:999}, {logical_packages:undefined}]) {
  const f=fixture({current});const result=await f.run();assert.equal(result.status,'error');assert.match(result.message,/Refresh inventory/);assertSingleMutation(f,result)
 }
 const f=fixture({result:{data:{already_applied:false,version:2},error:null}})
 const result=await f.run();assert.equal(result.status,'error');assertSingleMutation(f,result)
})
test('historical idempotent replay is acknowledged separately from confirmation of current stock',async()=>{
 for(const current of [{logical_packages:{contract_version:1,status:'unresolved',version:2}},
  {logical_packages:{contract_version:1,status:'verified',version:2}}, {quantity_on_hand:999}]) {
  const f=fixture({result:{data:{already_applied:true},error:null},current})
  const result=await f.run();assert.equal(result.status,'error');assert.match(result.message,/already recorded, but it does not confirm the current stock/);assertSingleMutation(f,result)
 }
 const f=fixture({result:{data:{already_applied:true},error:null}});const result=await f.run()
 assert.equal(result.status,'success');assert.match(result.message,/already recorded. Current package count verified/)
 assert.equal(f.calls.filter(([name])=>name==='reconcile_inventory_packages').length,1)
})
test('reread failure, missing item and malformed reread never repeat the reconciliation',async()=>{
 for(const options of [{reread:true},{missingItem:true},{malformedReread:true}]) {
  const f=fixture(options);const result=await f.run();assert.equal(result.status,'error');assert.match(result.message,/could not be refreshed/);assertSingleMutation(f,result)
 }
})
test('configured package unit reaches the RPC while historical original capacity stays independent',async()=>{
 const f=fixture({configuration:{base_unit:'milliliter',reporting_unit:'pack',units_per_reporting_unit:800}})
 f.form.set('group_0_unit','pack')
 const result=await f.run();assert.equal(result.status,'success')
 const mutations=f.calls.filter(([name])=>name==='reconcile_inventory_packages')
 assert.equal(mutations.length,1);assert.equal(mutations[0][1].p_request,key)
 assert.deepEqual(mutations[0][1].p_packages,[{unit:'pack',capacity:500,count:2,remaining:500,unopened:true}])
})
test('missing, malformed, unsupported and Base-incompatible package units fail before mutation',async()=>{
 for(const unit of ['ream','milliliter','unsupported','7','',null]) {
  const f=fixture({configuration:{base_unit:'milliliter',reporting_unit:'pack'}})
  if(unit===null)f.form.delete('group_0_unit');else f.form.set('group_0_unit',unit)
  const result=await f.run();assert.equal(result.status,'error');assert.equal(result.idempotencyKey,key)
  assert.deepEqual(f.calls.map(([name])=>name),['get_super_admin_inventory'])
 }
 const sheet=fixture();sheet.form.set('group_0_unit','bottle')
 assert.equal((await sheet.run()).status,'error');assert.equal(sheet.calls.length,1)
})

// Model the relevant protected ordering: immutable full-request matching precedes
// the current-unit check for new requests. Structural validation remains in the action.
const originalPackRequest={p_branch:branch,p_item:itemId,p_expected_balance:1000,p_expected_version:0,
 p_packages:[{unit:'pack',capacity:1000,count:1,remaining:1000,unopened:true}],
 p_evidence:'Synthetic physical receiving count',p_request:key}
function protectedResult(recorded) {
 return (params,item)=>{
  if(recorded?.p_request===params.p_request) {
   return JSON.stringify(params)===JSON.stringify(recorded)
    ?{data:{already_applied:true},error:null}:{data:null,error:{code:'23505'}}
  }
  if(params.p_packages.some(group=>group.unit!==item.reporting_unit))return {data:null,error:{code:'22023'}}
  return {data:{already_applied:false,version:params.p_expected_version+1},error:null}
 }
}
function packRetry(options={}) {
 const f=fixture({configuration:{base_unit:'milliliter',reporting_unit:'bottle',units_per_reporting_unit:800},...options})
 f.form.set('group_0_unit','pack');f.form.set('group_0_count','1');f.form.set('group_0_capacity','1000')
 return f
}
test('historical pack request survives a unit change with all original evidence intact',async()=>{
 const f=packRetry({result:protectedResult(originalPackRequest)})
 const before=[...f.form.entries()];const result=await f.run()
 assert.equal(result.status,'success');assert.match(result.message,/already recorded. Current package count verified/)
 assert.deepEqual(f.calls.map(([name])=>name),['get_super_admin_inventory','reconcile_inventory_packages','get_super_admin_inventory'])
 assert.deepEqual(f.calls[1][1],originalPackRequest);assert.deepEqual([...f.form.entries()],before)
})
test('new mismatched units reach protected validation and reused IDs reject changed evidence',async()=>{
 for(const unit of ['pack','cartridge']) {
  const f=packRetry({result:protectedResult()});f.form.set('group_0_unit',unit)
  const result=await f.run();assert.equal(result.status,'error');assert.match(result.message,/current configured package unit/)
  assertSingleMutation(f,result);assert.equal(f.calls.length,2)
 }
 const reused=packRetry({result:protectedResult(originalPackRequest)})
 reused.form.set('evidence','Altered original evidence')
 const result=await reused.run();assert.equal(result.status,'error');assert.match(result.message,/already used for a different count/)
 assertSingleMutation(reused,result);assert.equal(reused.calls.length,2)
})
test('historical recovery after uncertainty preserves request evidence and never verifies changed stock',async()=>{
 const f=packRetry({result:{data:null,error:{code:'XX000'}}})
 const original=[...f.form.entries()];const uncertain=await f.run()
 assertSingleMutation(f,uncertain);assert.match(uncertain.message,/Retry the same request/)
 for(const current of [{quantity_on_hand:999},{logical_packages:{contract_version:1,status:'unresolved',version:2}},
  {logical_packages:{contract_version:1,status:'verified',version:2}}]) {
  const retry=packRetry({result:protectedResult(originalPackRequest),current})
  for(const [name,value]of original)retry.form.set(name,value)
  const result=await retry.run();assert.equal(result.status,'error');assert.match(result.message,/already recorded, but it does not confirm the current stock/)
  assertSingleMutation(retry,result);assert.deepEqual(retry.calls[1][1],originalPackRequest)
  assert.deepEqual([...retry.form.entries()],original)
 }
 const fresh=packRetry({result:protectedResult()});fresh.form.set('group_0_unit','bottle')
 assert.equal((await fresh.run()).status,'success');assert.equal(fresh.calls.length,3)
})
test('missing, unsupported and incompatible authoritative Reporting Unit configuration fails closed',async()=>{
 for(const reporting_unit of [undefined,null,'','sheet','bottle','unsupported',7]) {
  const f=fixture({configuration:{reporting_unit}});const result=await f.run()
  assert.equal(result.status,'error');assert.match(result.message,/temporarily unavailable/)
  assert.equal(result.idempotencyKey,key);assert.deepEqual(f.calls.map(([name])=>name),['get_super_admin_inventory'])
 }
})

test('explicit outcomes distinguish unresolved attempts, protected rejections and recorded counts',async()=>{
 for(const code of ['22023','23505','PT409']) {
  const f=fixture({result:{data:null,error:{code}}});const result=await f.run()
  assert.equal(result.outcome,'rejected');assertSingleMutation(f,result)
 }
 for(const code of ['XX000','PGRST202','42883','42501']) {
  const f=fixture({result:{data:null,error:{code}}});const result=await f.run()
  assert.equal(result.outcome,'unresolved');assertSingleMutation(f,result)
 }
 for(const options of [{reread:true},{current:{quantity_on_hand:999}},{result:{data:{already_applied:true},error:null},current:{quantity_on_hand:999}}]) {
  const f=fixture(options);const result=await f.run();assert.equal(result.outcome,'recorded');assertSingleMutation(f,result)
 }
 assert.equal((await fixture().run()).outcome,'verified')
 assert.equal((await fixture({missing:true}).run()).outcome,'unresolved')
})

function observedFixture(options={}) {
 const counts=[{unit:'sheet',capacity:1,count:99,unopened:true,whole:1,partial_count:0},{unit:'sheet',capacity:1,count:1,unopened:false,whole:0,partial_count:1}]
 const observation={request_id:key,version:1,groups:counts,whole_sheets:99,partial_sheets:1,recorded_balance:99.8332,recorded_at:'2026-10-31T00:00:00Z'}
 const f=fixture({configuration:{code:'a4_matte_photo_paper',reporting_unit:null,quantity_on_hand:99.8332,logical_photo_paper:{contract_version:1,count_contract_version:1,status:'unresolved',version:0}},current:{logical_photo_paper:{contract_version:1,count_contract_version:1,status:'unresolved',version:1,observation}},...options})
 f.form.set('expected_balance','99.8332');f.form.set('group_count','2');f.form.set('photo_count_contract','1');f.form.set('photo_groups',JSON.stringify(counts));f.form.set('notes','Actual observed pieces only')
 return {...f,counts,observation}
}
test('observed counts persist without fabricated precision and are never reported as exact verification',async()=>{
 const f=observedFixture();const result=await f.run();assert.equal(result.outcome,'recorded');assert.equal(result.status,'success');assert.equal(result.message,'Physical count recorded \u00b7 Stock balance unchanged')
 assert.deepEqual(f.calls.map(c=>c[0]),['get_super_admin_inventory','record_photo_paper_count','get_super_admin_inventory'])
 assert.deepEqual(f.calls[1][1].p_counts,f.counts);assert.equal(f.calls[1][1].p_expected_balance,99.8332);assert.equal(f.calls[1][1].p_packages,undefined)
 assert.ok(f.calls[1][1].p_counts.every(row=>!('remaining' in row)));assert.match(f.calls[1][1].p_evidence,/not measured/)
})
test('new app against old database capability is unavailable and never falls back to exact reconciliation',async()=>{
 const f=observedFixture({configuration:{code:'a4_matte_photo_paper',base_unit:'sheet',reporting_unit:null,logical_photo_paper:{contract_version:1,status:'unresolved',version:0}}})
 const result=await f.run();assert.equal(result.status,'error');assert.match(result.message,/not been saved/);assert.equal(f.calls.length,1)
 for(const code of ['PGRST202','42883','XX000','42501','PT409']){const x=observedFixture({result:{data:null,error:{code}}});const r=await x.run();assert.equal(r.status,'error');assert.equal(x.calls.filter(c=>c[0]==='reconcile_inventory_packages').length,0)}
})
test('count acknowledgement requires the exact saved request and current authoritative version',async()=>{
 for(const patch of [{request_id:branch},{version:2},{recorded_balance:99},{groups:[] }]) {
  const f=observedFixture();const current=observedFixture({current:{logical_photo_paper:{contract_version:1,count_contract_version:1,status:'unresolved',version:1,observation:{...f.observation,...patch}}}})
  const r=await current.run();assert.equal(r.status,'error');assert.equal(r.outcome,'recorded');assert.equal(r.idempotencyKey,key);assert.notEqual(r.message,'Physical count recorded \u00b7 Stock balance unchanged')
 }
 const lost=observedFixture({reread:true});assert.equal((await lost.run()).status,'error')
 const malformed=observedFixture({result:{data:{already_applied:false},error:null}});assert.equal((await malformed.run()).status,'error')
})
test('historical count replay cannot claim verification after stock/version changes',async()=>{
 const f=observedFixture({result:{data:{already_applied:true},error:null},current:{quantity_on_hand:99.6,logical_photo_paper:{contract_version:1,count_contract_version:1,status:'unresolved',version:2}}})
 const r=await f.run();assert.equal(r.outcome,'recorded');assert.equal(r.status,'error');assert.equal(f.calls.filter(c=>c[0]==='record_photo_paper_count').length,1)
})

test('malformed verified projections cannot convert an unknown partial observation into exact proof',async()=>{
 const original=observedFixture()
 const f=observedFixture({current:{logical_photo_paper:{contract_version:1,count_contract_version:1,status:'verified',version:1,observation:original.observation}}})
 const result=await f.run();assert.equal(result.outcome,'recorded');assert.equal(result.status,'error');assert.match(result.message,/does not establish exact usable contents/)
})
