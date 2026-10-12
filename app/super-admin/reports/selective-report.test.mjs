import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { parseSuperAdminReportSelection, superAdminReportSections } from '../../../lib/super-admin/selective-report-sections.ts'

const ids = superAdminReportSections.map(section => section.id)
const print = readFileSync('app/super-admin/reports/print/page.tsx', 'utf8')
const controls = readFileSync('components/super-admin/report-controls.tsx', 'utf8')

test('single, multiple, and all eleven sections use canonical order and relevant appendices', () => {
  assert.equal(ids.length, 11)
  assert.deepEqual(parseSuperAdminReportSelection('selected', 'inventory'),
    { mode: 'selected', sections: ['inventory'], appendices: ['D', 'E'] })
  assert.deepEqual(parseSuperAdminReportSelection('selected', ['customers', 'financial', 'inventory']),
    { mode: 'selected', sections: ['financial', 'inventory', 'customers'], appendices: ['A', 'D', 'E', 'H'] })
  const all = parseSuperAdminReportSelection('selected', [...ids].reverse())
  assert.deepEqual(all.sections, ids)
  assert.deepEqual(all.appendices, ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'])
  assert.equal(new Set(all.appendices).size, 8)
})

test('full path and malformed explicit selections remain distinct', () => {
  assert.deepEqual(parseSuperAdminReportSelection(undefined, undefined), { mode: 'full' })
  for (const value of [undefined, [], '', 'unknown', ['inventory', 'inventory'], ['inventory', 'unknown'], [1]]) {
    assert.deepEqual(parseSuperAdminReportSelection('selected', value), { mode: 'invalid' })
  }
  assert.deepEqual(parseSuperAdminReportSelection(undefined, 'inventory'), { mode: 'invalid' })
  assert.deepEqual(parseSuperAdminReportSelection('other', 'inventory'), { mode: 'invalid' })
})

test('print route retains protected loading, original full path, and all section/appendix boundaries', () => {
  assert.match(print, /await requireSuperAdmin\(\)/)
  assert.match(print, /const report = await getSuperAdminReport\(branch, period\)/)
  assert.match(print, /const includeSection = .*selection\.mode === 'full'/)
  assert.match(print, /const includeAppendix = .*selection\.mode === 'full'/)
  for (const id of ids) assert.match(print, new RegExp(`includeSection\\('${id}'\\)`))
  for (const letter of 'ABCDEFGH') assert.match(print, new RegExp(`includeAppendix\\('${letter}'\\)`))
  assert.match(print, /'System Adjustment', 'Transfer Dispatch', 'Transfer Receipt', 'Transfer Return'/)
})

test('selector uses applied branch and all four existing periods while full PDF and CSV stay present', () => {
  assert.match(controls, /name="period" value=\{period\.mode\}/)
  assert.match(controls, /name="branch" value=\{scopeQuery\}/)
  assert.match(controls, /name="from" value=\{period\.startDate\}/)
  assert.match(controls, /name="to" value=\{period\.endDate\}/)
  assert.match(controls, /new FormData\(event\.currentTarget\)\.getAll\('section'\)\.length === 0/)
  assert.match(controls, /href=\{`\/super-admin\/reports\/print\?\$\{periodQuery\}`\}/)
  assert.match(controls, /action="\/super-admin\/reports\/export"/)
  for (const period of ['day', 'week', 'month', 'custom']) assert.match(controls, new RegExp(`value="${period}"`))
})
