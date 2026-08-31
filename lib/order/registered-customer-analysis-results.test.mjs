import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const file = new URL('./registered-customer-analysis-results.ts', import.meta.url)
const source = readFileSync(file, 'utf8')
const transpiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
const cjsModule = { exports: {} }
new Function('exports', 'module', transpiled)(cjsModule.exports, cjsModule)
const { parseRegisteredCustomerAnalysisResults } = cjsModule.exports

const submissionId = '00000000-0000-0000-0000-000000000001'
const fileId = '00000000-0000-0000-0000-000000000002'

function result(serviceCode, tierCodeSnapshot, tierNameSnapshot) {
  return {
    submission_id: submissionId,
    service_code: serviceCode,
    files: [{
      file_id: fileId,
      file_sequence: 1,
      original_file_name: 'synthetic-document.pdf',
      validation_status: 'valid',
      analysis: {
        status: 'completed',
        total_pages: 1,
        pages: [{
          page_number: 1,
          tier_code_snapshot: tierCodeSnapshot,
          tier_name_snapshot: tierNameSnapshot,
          has_graphic: true,
          black_coverage_pct: 4,
          colored_coverage_pct: 12,
        }],
      },
    }],
  }
}

test('shared parser accepts only paired nullable tier snapshots for Colored non-tier pages', () => {
  const scanned = parseRegisteredCustomerAnalysisResults(
    result('colored_print', null, null),
  )

  assert.ok(scanned)
  assert.equal(scanned.files[0].analysis.pages[0].tier_code_snapshot, null)
  assert.equal(scanned.files[0].analysis.pages[0].tier_name_snapshot, null)
  assert.equal(
    parseRegisteredCustomerAnalysisResults(
      result('colored_print', 'colored_quarter', null),
    ),
    null,
  )
  assert.equal(
    parseRegisteredCustomerAnalysisResults(
      result('colored_print', null, 'Quarter Color'),
    ),
    null,
  )
})

test('shared parser keeps tier snapshots required for other services', () => {
  assert.equal(
    parseRegisteredCustomerAnalysisResults(
      result('bw_print', null, null),
    ),
    null,
  )
  assert.ok(
    parseRegisteredCustomerAnalysisResults(
      result('bw_print', 'bw_standard', 'B&W Pricing'),
    ),
  )
})
