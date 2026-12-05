import assert from 'node:assert/strict'
import test from 'node:test'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'
import ts from 'typescript'
import {loadPresentation} from '../../tests/helpers/load-presentation-module.mjs'
const inventory={selected_branch_id:null,branches:[],items:[],summary:{branch_count:0,balance_row_count:0,active_item_balance_count:0,low_stock_count:0,out_of_stock_count:0}}
const transactions={items:[],total_count:0,current_page:1,page_size:25,total_pages:0}
const reconciliation={selected_branch_id:null,items:[],summary:{total_checked:0,consistent_count:0,discrepancy_count:0}}
function harness(mode){const calls=[],exports={};const workspace={inventory,transactions,reconciliation};vm.runInNewContext(ts.transpileModule(readFileSync(new URL('./inventory-administration.ts',import.meta.url),'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText,{exports,require:name=>{
 if(name==='server-only')return{}
 if(name==='../auth/super-admin')return{requireSuperAdmin:async()=>({supabase:{rpc:async(name)=>{calls.push(name);if(name==='get_super_admin_inventory_workspace')return mode==='atomic'?{data:structuredClone(workspace),error:null}:mode==='malformed'?{data:{},error:null}:{data:null,error:{code:mode}};const key=name.includes('transactions')?'transactions':name.includes('reconciliation')?'reconciliation':'inventory';return{data:structuredClone(workspace[key]),error:null}}}})}
 if(name.startsWith('../inventory/'))return loadPresentation('lib/inventory/'+name.split('/').at(-1)+'.ts')
 throw Error(name)
 }});return{calls,run:()=>exports.getInventoryAdministration(null,1)}}
test('present aggregate loads one strict workspace with one RPC',async()=>{const h=harness('atomic');const result=await h.run();assert.equal(result.inventory.items.length,0);assert.deepEqual(h.calls,['get_super_admin_inventory_workspace'])})
for(const code of ['PGRST202','42883'])test('only absent aggregate '+code+' permits baseline projection compatibility',async()=>{const h=harness(code);await h.run();assert.equal(h.calls.length,4)})
for(const code of ['57014','42501','malformed'])test('aggregate '+code+' fails closed without fallback or manufactured results',async()=>{const h=harness(code);await assert.rejects(h.run());assert.equal(h.calls.length,1)})
