import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const file = new URL('../../lib/order/registered-customer-colored-print.ts', import.meta.url)
const source = readFileSync(file, 'utf8')
const transpiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
const cjsModule = { exports: {} }
const semanticsSource = readFileSync(new URL('../../lib/order/finishing-semantics.ts', import.meta.url), 'utf8')
const semantics = { exports: {} }
new Function('exports', 'module', ts.transpileModule(semanticsSource, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText)(semantics.exports, semantics)
new Function('exports', 'module', 'require', transpiled)(cjsModule.exports, cjsModule, name => { assert.equal(name, './finishing-semantics'); return semantics.exports })
const contract = cjsModule.exports


const id='00000000-0000-0000-0000-000000000001'
for(const [classification,coverage] of [['BLANK',0],['MONOCHROME',0],['ACTUAL_COLOR',2.42],['ACTUAL_COLOR',17.3],['SCANNED',8],['MONOCHROME',20]]) {
 test('one approved label for '+classification+' '+coverage,()=>assert.equal(contract.coloredPageContentLabel({page_classification:classification,colored_pricing_coverage_pct:coverage}),classification === 'BLANK' ? 'BLANK PAGE' : `Colored Content Detected - ${coverage.toFixed(2)}%`))
}
test('invalid coverage cannot be displayed as validated content',()=>{
 for(const coverage of [NaN,Infinity,-1,100.01])assert.throws(()=>contract.coloredPageContentLabel({page_classification:'ACTUAL_COLOR',colored_pricing_coverage_pct:coverage}))
})
const page={page_number:1,tier_code_snapshot:'colored_quarter',tier_name_snapshot:'Quarter Color',has_graphic:false,black_coverage_pct:5,colored_pricing_coverage_pct:20,is_blank:false,page_classification:'MONOCHROME',commercial_coverage_pct:20,pricing_family:'bw',algorithm_version:'colored-printable-color-v8',commercial_pricing_mode:'colored_visual',commercial_pricing_family:'colored'}
const response=(p)=>({submission_id:id,service_code:'colored_print',files:[{file_id:id,file_sequence:1,original_file_name:'content.pdf',validation_status:'valid',analysis:{status:'completed',total_pages:1,pages:[p]}}]})
test('V8 generic content keeps a single Colored route without claiming text/graphic identity',()=>{
 assert.ok(contract.parseColoredAnalysisResults(response(page)))
 assert.equal(contract.coloredPageBusinessLabel(page),'Quarter Color')
 assert.equal(contract.coloredPageContentLabel(page),'Colored Content Detected - 20.00%')
})
test('new and historical policies stay readable; malformed present policies fail closed',()=>{
 for(const version of ['colored-printable-color-v7','colored-printable-color-v8'])assert.ok(contract.parseColoredAnalysisResults(response({...page,algorithm_version:version})))
 for(const delta of [{algorithm_version:'colored-printable-color-v99'},{commercial_pricing_family:'bw'},{colored_pricing_coverage_pct:NaN},{colored_pricing_coverage_pct:Infinity},{commercial_pricing_mode:null}])assert.equal(contract.parseColoredAnalysisResults(response({...page,...delta})),null)
 for(const version of ['colored-printable-color-v1','colored-printable-color-v2','colored-printable-color-v3','colored-printable-color-v4','colored-printable-color-v5','colored-printable-color-v6'])assert.ok(contract.parseColoredAnalysisResults(response({...page,algorithm_version:version,commercial_pricing_mode:null,commercial_pricing_family:null})))
})
const {parseCustomerOrderDetail}=await import('../../lib/order/registered-customer-orders.ts')
const detail=(payload)=>({id,order_reference:'SP-TEST',status:'confirmed',service_code:'colored_print',service_display_name:'Colored Print',branch_name:'Assigned branch',quantity:1,paper_size:'a4',paper_stock_display_name:null,total_pages:1,printable_pages:1,blank_pages:0,total_amount:8,created_at:'2026-10-13T00:00:00Z',confirmed_at:'2026-10-13T00:00:00Z',processing_started_at:null,ready_at:null,completed_at:null,estimate:null,files:[],history:[],cost_items:[],page_analyses:[{file_id:id,file_sequence:1,page_number:1,tier_code:'colored_quarter',tier_name:'Quarter Color',black_coverage_pct:5,colored_pricing_coverage_pct:20,analysis_payload:payload}],finishing_items:[]})
test('order detail preserves the immutable commercial route used by its coverage display',()=>{
 const parsed=parseCustomerOrderDetail(detail(page))
 assert.ok(parsed);assert.equal(parsed.page_analyses[0].analysis_payload.commercial_pricing_mode,'colored_visual')
 assert.equal(parsed.page_analyses[0].analysis_payload.commercial_pricing_family,'colored')
 for(const delta of [{algorithm_version:'colored-printable-color-v99'},{commercial_pricing_family:'bw'},{colored_pricing_coverage_pct:NaN}])assert.equal(parseCustomerOrderDetail(detail({...page,...delta})),null)
})
