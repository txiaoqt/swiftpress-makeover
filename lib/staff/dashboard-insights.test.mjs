import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import ts from 'typescript'
const period={startDate:'2026-12-01',endDate:'2026-12-02'},base={branch_id:'own',start_date:period.startDate,end_date:period.endDate,daily_orders:[{date:'2026-12-01',orders_received:3},{date:'2026-12-02',orders_received:0}],status_counts:{pending:1,confirmed:2,processing:0,ready_for_claiming:0,completed:3},inventory_counts:{total:3,in_stock:1,low_stock:1,out_of_stock:1}}
function run(data=structuredClone(base),error=null){let fallback=0;const exports={};new Function('exports','require',ts.transpileModule(readFileSync(new URL('./dashboard-insights.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS}}).outputText)(exports,name=>{
 if(name==='server-only')return{}
 if(name==='../auth/branch-admin')return{requireBranchAdmin:async()=>({branchId:'own',supabase:{rpc:async()=>({data,error})}})}
 if(name==='./branch-admin-reports')return{getBranchAdminReport:async()=>{fallback++;return{dailySales:[],orderOperations:{currentStatusCounts:{}},inventoryStatus:[]}}}
 throw Error(name)
 });return{read:()=>exports.getDashboardInsights(period),fallback:()=>fallback}}
test('narrow dashboard read preserves actual daily, status and stock counts',async()=>{const h=run();const r=await h.read();assert.equal(r.dailySales[0].ordersReceived,3);assert.equal(r.statusCounts.completed,3);assert.equal(r.inventoryCounts.total,3);assert.equal(h.fallback(),0)})
for(const code of ['PGRST202','42883'])test('only missing additive contract permits app-first compatibility '+code,async()=>{const h=run(null,{code});await h.read();assert.equal(h.fallback(),1)})
for(const code of ['57014','42501','PGRST303'])test('present failure never hides behind expensive legacy report '+code,async()=>{const h=run(null,{code});await assert.rejects(h.read);assert.equal(h.fallback(),0)})
for(const mutate of [d=>d.branch_id='foreign',d=>d.daily_orders.reverse(),d=>d.daily_orders.pop(),d=>d.daily_orders[0].orders_received=-1,d=>d.inventory_counts.total=999,d=>d.extra='bad'])test('malformed, foreign or incoherent dashboard response fails closed '+mutate,async()=>{const d=structuredClone(base);mutate(d);await assert.rejects(run(d).read)})
