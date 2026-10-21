import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const file = new URL('./registered-customer-colored-print.ts', import.meta.url)
const source = readFileSync(file, 'utf8')
const transpiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
const cjsModule = { exports: {} }
const semanticsSource = readFileSync(new URL('./finishing-semantics.ts', import.meta.url), 'utf8')
const semantics = { exports: {} }
new Function('exports', 'module', ts.transpileModule(semanticsSource, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText)(semantics.exports, semantics)
new Function('exports', 'module', 'require', transpiled)(cjsModule.exports, cjsModule, name => { assert.equal(name, './finishing-semantics'); return semantics.exports })
const contract = cjsModule.exports

const id = '00000000-0000-0000-0000-000000000001'

test('Colored analysis keeps historical V4 scanned results readable', () => {
  const base = { submission_id: id, service_code: 'colored_print', files: [{ file_id: id, file_sequence: 1, original_file_name: 'document.pdf', validation_status: 'valid', analysis: { status: 'completed', total_pages: 1, pages: [{ page_number: 1, tier_code_snapshot: 'colored_minimum', tier_name_snapshot: 'Minimum Color', has_graphic: true, black_coverage_pct: 1, colored_pricing_coverage_pct: 8, is_blank: false, page_classification: 'ACTUAL_COLOR', commercial_coverage_pct: 25, pricing_family: 'colored' }] } }] }
  assert.ok(contract.parseColoredAnalysisResults(base))
  const scanned = { ...base, files: [{ ...base.files[0], analysis: { ...base.files[0].analysis, pages: [{ ...base.files[0].analysis.pages[0], tier_code_snapshot: null, tier_name_snapshot: null, page_classification: 'SCANNED', pricing_family: 'scanned' }] } }] }
  assert.ok(contract.parseColoredAnalysisResults(scanned))
  assert.equal(contract.parseColoredAnalysisResults({ ...base, files: [{ ...base.files[0], analysis: { ...base.files[0].analysis, pages: [{ ...base.files[0].analysis.pages[0], page_classification: 'UNCERTAIN' }] } }] }), null)
})

test('V6 monochrome printed coverage stays a B&W customer result', () => {
  const result = { submission_id: id, service_code: 'colored_print', files: [{ file_id: id, file_sequence: 1, original_file_name: 'black-text.pdf', validation_status: 'valid', analysis: { status: 'completed', total_pages: 1, pages: [{ page_number: 1, tier_code_snapshot: 'colored_quarter', tier_name_snapshot: 'Quarter Color', has_graphic: false, black_coverage_pct: 5, colored_pricing_coverage_pct: 20, is_blank: false, page_classification: 'MONOCHROME', commercial_coverage_pct: 35, pricing_family: 'bw' }] } }] }
  const parsed = contract.parseColoredAnalysisResults(result)
  assert.ok(parsed)
  assert.equal(parsed.files[0].analysis.pages[0].colored_pricing_coverage_pct, 20)
  assert.equal(contract.coloredPageBusinessLabel(parsed.files[0].analysis.pages[0]), 'Monochrome \u2014 B&W Pricing')
})

test('customer labels never expose internal color state', () => {
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'BLANK', colored_pricing_coverage_pct: 0 }), 'BLANK PAGE')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'SCANNED', colored_pricing_coverage_pct: 17.3 }), 'Quarter Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'MONOCHROME', colored_pricing_coverage_pct: 0 }), 'Monochrome — B&W Pricing')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 17.29 }), 'Minimum Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 17.3 }), 'Quarter Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 26.73 }), 'Quarter Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 26.74 }), 'Medium Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 39.97 }), 'Medium Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 40.97 }), 'Medium Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 40.98 }), 'Whole Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 53.18 }), 'Whole Color')
  assert.equal(contract.coloredPageBusinessLabel({ page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 100 }), 'Whole Color')
})

test('configuration enforces the Colored stock-size matrix', () => {
  const configuration = { submission_id: id, service_code: 'colored_print', finishing_availability: semantics.exports.physicalFinishingCodes.map(code => ({ code, is_active: true, quantity_available: 10, status: 'available' })), paper_size: 'a4', paper_stock: null, quantity: 2, finishing_items: [{ finishing_code: 'staple', quantity: 1, target_file_id: null, target_page_number: null }], files: [{ id, file_sequence: 1, original_file_name: 'document.pdf', page_count: 4 }] }
  assert.ok(contract.parseColoredPrintConfiguration(configuration))
  assert.ok(contract.parseColoredPrintConfiguration({ ...configuration, paper_size: 'a5', paper_stock: 'c2s_glossy_120' }))
  assert.equal(contract.parseColoredPrintConfiguration({ ...configuration, paper_size: 'a5' }), null)
  assert.equal(contract.parseColoredPrintConfiguration({ ...configuration, paper_size: 'short', paper_stock: 'c2s_matte_150' }), null)
  assert.equal(contract.parseColoredPrintConfiguration({ ...configuration, paper_size: 'a3' }), null)
})

for (const [classification, coverage, expected] of [
  ['BLANK',0,'BLANK PAGE'],
  ['MONOCHROME',100,'Colored Content Detected - 100.00%'],
  ['ACTUAL_COLOR',2.42,'Colored Content Detected - 2.42%'],
  ['ACTUAL_COLOR',17.3,'Colored Content Detected - 17.30%'],
  ['ACTUAL_COLOR',26.74,'Colored Content Detected - 26.74%'],
  ['ACTUAL_COLOR',40.98,'Colored Content Detected - 40.98%'],
  ['SCANNED',17.3,'Colored Content Detected - 17.30%'],
]) test(`Color on Page preserves pricing semantics for ${classification} ${coverage}`, () => {
  assert.equal(contract.coloredPageContentLabel({page_classification:classification,colored_pricing_coverage_pct:coverage}),expected)
})

test('V7 monochrome visuals use Colored pricing while text uses B&W Base', () => {
  const page = { page_number: 1, tier_code_snapshot: 'colored_quarter', tier_name_snapshot: 'Quarter Color', has_graphic: true, black_coverage_pct: 5, colored_pricing_coverage_pct: 20, is_blank: false, page_classification: 'MONOCHROME', commercial_coverage_pct: 20, pricing_family: 'bw', algorithm_version: 'colored-printable-color-v7', commercial_pricing_mode: 'colored_visual', commercial_pricing_family: 'colored' }
  const value = { submission_id: id, service_code: 'colored_print', files: [{ file_id: id, file_sequence: 1, original_file_name: 'gray.pdf', validation_status: 'valid', analysis: { status: 'completed', total_pages: 1, pages: [page] } }] }
  assert.ok(contract.parseColoredAnalysisResults(value))
  assert.equal(contract.coloredPageBusinessLabel(page), 'Quarter Color')
  assert.equal(contract.coloredPageContentLabel(page), 'Colored Content Detected - 20.00%')
  const text = { ...page, commercial_pricing_mode: 'bw_text', commercial_pricing_family: 'bw', colored_pricing_coverage_pct: 0 }
  assert.equal(contract.coloredPageBusinessLabel(text), 'Black text — B&W Base Pricing')
  for (const delta of [{ commercial_coverage_pct: NaN }, { colored_pricing_coverage_pct: Infinity }, { commercial_pricing_mode: null }, { commercial_pricing_family: 'bw' }, { algorithm_version: 'colored-printable-color-v6' }]) assert.equal(contract.parseColoredAnalysisResults({ ...value, files: [{ ...value.files[0], analysis: { ...value.files[0].analysis, pages: [{ ...page, ...delta }] } }] }), null)
})

const v8page = { page_number: 1, tier_code_snapshot: 'colored_minimum', tier_name_snapshot: 'Minimum Color', has_graphic: false, black_coverage_pct: 0, colored_pricing_coverage_pct: 0, is_blank: false, page_classification: 'MONOCHROME', commercial_coverage_pct: 0, pricing_family: 'bw', algorithm_version: 'colored-printable-color-v8', commercial_pricing_mode: 'bw_text', commercial_pricing_family: 'bw' }
const response = (name, page) => ({ submission_id: id, service_code: 'colored_print', files: [{ file_id: id, file_sequence: 1, original_file_name: name, validation_status: 'valid', analysis: { status: 'completed', total_pages: page.page_number, pages: [page] } }] })

for (const [name, page, expected] of [
  ['COLOR02_color_raster_and_blank.pdf', { ...v8page, page_number: 2, is_blank: true, page_classification: 'BLANK', pricing_family: 'blank', commercial_pricing_mode: 'blank', commercial_pricing_family: 'blank' }, 'BLANK PAGE'],
  ['pure-black text', { ...v8page, black_coverage_pct: 1.82, commercial_coverage_pct: 1.82 }, 'Colored Content Detected - 0.00%'],
  ['dark-navy text', { ...v8page, page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 0.81, commercial_coverage_pct: 0.81, pricing_family: 'colored', commercial_pricing_mode: 'colored_visual', commercial_pricing_family: 'colored' }, 'Colored Content Detected - 0.81%'],
  ['colored raster', { ...v8page, has_graphic: true, page_classification: 'ACTUAL_COLOR', colored_pricing_coverage_pct: 48.33, commercial_coverage_pct: 48.33, pricing_family: 'colored', commercial_pricing_mode: 'colored_visual', commercial_pricing_family: 'colored' }, 'Colored Content Detected - 48.33%'],
]) test(`trusted V8 ${name} retains the correct content label`, () => {
  const parsed = contract.parseColoredAnalysisResults(response(name, page))
  assert.ok(parsed)
  assert.equal(contract.coloredPageContentLabel(parsed.files[0].analysis.pages[0]), expected)
  assert.equal(contract.parseColoredAnalysisResults(response(name, { ...page, is_blank: !page.is_blank })), null)
})

test('content labels fail closed on invalid coverage, including blank pages', () => {
  for (const page_classification of ['BLANK', 'MONOCHROME', 'ACTUAL_COLOR']) {
    for (const colored_pricing_coverage_pct of [NaN, Infinity, -1, 101]) {
      assert.throws(() => contract.coloredPageContentLabel({ page_classification, colored_pricing_coverage_pct }), /Colored coverage is invalid/)
    }
  }
})

test('Registered and Guest Colored tables share content labels and preserve blank pricing', () => {
  for (const path of ['../../app/order/draft/[submissionId]/analysis/page.tsx', '../../app/guest/order/draft/[submissionId]/analysis/page.tsx']) {
    const pageSource = readFileSync(new URL(path, import.meta.url), 'utf8')
    assert.match(pageSource, /\{coloredPageContentLabel\(page\)\}/)
    assert.match(pageSource, /page\.is_blank \? 'No production charge'/)
  }
})
