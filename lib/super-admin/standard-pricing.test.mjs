import assert from 'node:assert/strict'
import test from 'node:test'
import { readFileSync } from 'node:fs'
import ts from 'typescript'
const mod = { exports: {} }
new Function('exports', 'module', ts.transpileModule(readFileSync(new URL('./standard-pricing.ts', import.meta.url), 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText)(mod.exports, mod)
const groups = [['bw_base', null, 1.5, 1.5, ['bw_minimum','bw_quarter','bw_half','bw_whole']], ['bw_visual',null,1,1,['bw_visual_quarter','bw_visual_medium','bw_visual_whole']], ...['short','a4','long','a5'].map(size => ['colored',size,5,3,['colored_minimum','colored_quarter','colored_medium','colored_whole']])]
let id = 0
const fixture = { version: 1, groups: groups.map(([group,paper_size,base,surcharge,tiers]) => ({ group,paper_size,base,surcharge,rates: tiers.map((tier_code,i) => ({ id: `00000000-0000-4000-8000-${String(++id).padStart(12,'0')}`,tier_code,amount:base+i*surcharge,is_provisional:false })) })) }
test('six selectors validate independently with exactly twelve monetary inputs', () => assert.ok(mod.exports.parseStandardPricing(fixture)))
for (const [name, change] of Object.entries({ missing:v=>v.groups.pop(), duplicate:v=>v.groups[5]=v.groups[4], invalidArithmetic:v=>v.groups[0].rates[2].amount=4, precision:v=>v.groups[0].base=1.501, nonfinite:v=>v.groups[0].base=NaN, negative:v=>v.groups[0].surcharge=-1, inventedStock:v=>v.groups[2].paper_size='c2s_glossy_120', duplicateRate:v=>v.groups[2].rates[0].id=v.groups[0].rates[0].id, unknownVersion:v=>v.version=2 })) test(`fails closed: ${name}`, () => { const v=structuredClone(fixture);change(v);assert.equal(mod.exports.parseStandardPricing(v),null) })
