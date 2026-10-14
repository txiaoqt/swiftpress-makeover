import assert from 'node:assert/strict'
import test from 'node:test'
import { bwPageBaseAnalysisLabel, bwPageVisualAnalysisLabel, bwPageLogoAnalysisLabel } from './bw-page-base-analysis-label.ts'

test('blank content preserves blank semantic', () => {
  assert.equal(bwPageBaseAnalysisLabel({is_blank:true,visual_only:false,tier_name_snapshot:'unused',commercial_coverage_pct:0}), 'BLANK PAGE')
})
for (const [tier, coverage] of [['Minimum',6.36],['Quarter Page',32.1],['Half Page',61.45],['Whole Page',82.3]]) {
  for (const visual_only of [true,false]) test(`${tier} preserves actual tier with visual_only=${visual_only}`, () => {
    assert.equal(bwPageBaseAnalysisLabel({is_blank:false,visual_only,tier_name_snapshot:tier,commercial_coverage_pct:coverage}), `${tier} content — ${coverage.toFixed(2)}% detected`)
  })
}

const successor = { is_blank: false, visual_only: false, tier_name_snapshot: 'Minimum', commercial_coverage_pct: 1, algorithm_version: 'bw-printable-visual-v9' }
test('V9 visual-only does not imply a Base charge', () => {
  assert.equal(bwPageBaseAnalysisLabel({ ...successor, pricing_mode: 'visual_only' }), '—')
  assert.equal(bwPageVisualAnalysisLabel({ ...successor, visual_content_state: 'DETECTED', visual_content_union_pct: 10, visual_surcharge_tier: 'QUARTER_VISUAL' }), 'Quarter Visual Coverage')
})

test('blank label precedes V9 visual-only and retains neutral Visual and Logo columns', () => {
  const page = { ...successor, is_blank: true, pricing_mode: 'visual_only', visual_surcharge_tier: null, logo_state: 'NOT_DETECTED' }
  assert.equal(bwPageBaseAnalysisLabel(page), 'BLANK PAGE')
  assert.equal(bwPageVisualAnalysisLabel(page), '—')
  assert.equal(bwPageLogoAnalysisLabel(page), '—')
})

for (const pricing_mode of ['base_only', 'base_and_visual']) test(`V9 ${pricing_mode} retains Base content coverage`, () => {
  assert.equal(bwPageBaseAnalysisLabel({ ...successor, pricing_mode }), 'Minimum content — 1.00% detected')
})

for (const [name, page, expected] of [
  ['absent visual evidence', { visual_content_state: 'NOT_DETECTED', visual_content_union_pct: 0, visual_surcharge_tier: null }, '—'],
  ['below threshold at 3.76%', { visual_content_state: 'NOT_DETECTED', visual_content_union_pct: 3.76, visual_surcharge_tier: null }, '—'],
  ['no inferred tier from a numeric percentage', { visual_content_state: 'DETECTED', visual_content_union_pct: 19.96 }, '—'],
  ['Quarter tier', { visual_content_state: 'DETECTED', visual_content_union_pct: 8.58, visual_surcharge_tier: 'QUARTER_VISUAL' }, 'Quarter Visual Coverage'],
  ['Medium tier', { visual_content_state: 'DETECTED', visual_content_union_pct: 13.30, visual_surcharge_tier: 'MEDIUM_VISUAL' }, 'Medium Visual Coverage'],
  ['Whole tier', { visual_content_state: 'DETECTED', visual_content_union_pct: 19.96, visual_surcharge_tier: 'WHOLE_VISUAL' }, 'Whole Visual Coverage'],
  ['visual-only tier without separate surcharge', { visual_content_state: 'DETECTED', visual_content_union_pct: 20, visual_surcharge_tier: 'WHOLE_VISUAL', visual_only: true, visual_charge_applicable: false }, 'Whole Visual Coverage'],
  ['unknown tier', { visual_content_state: 'DETECTED', visual_content_union_pct: 20, visual_surcharge_tier: 'UNKNOWN' }, '—'],
]) test(`Visual Content Coverage shows ${name}`, () => {
  assert.equal(bwPageVisualAnalysisLabel({ ...successor, ...page }), expected)
})
test('historical visual empty-state label remains unchanged', () => {
  for (const algorithm_version of [undefined, 'bw-printable-visual-v8']) {
    assert.equal(bwPageVisualAnalysisLabel({ algorithm_version, visual_surcharge_tier: null }), '--')
  }
})
test('V9 small-image and logo fallbacks retain their meaning', () => {
  assert.equal(bwPageBaseAnalysisLabel({ ...successor, pricing_mode: 'base_fallback_subthreshold_image' }), 'Minimum — small-image Base Page fallback (1.00%)')
  assert.equal(bwPageBaseAnalysisLabel({ ...successor, pricing_mode: 'base_fallback_logo_only' }), 'Minimum — logo-only Base Page fallback (1.00%)')
})

const { readFileSync } = await import('node:fs')
test('Registered and Guest B&W tables use the shared visual and logo formatters', () => {
  for (const pageUrl of [
    new URL('./page.tsx', import.meta.url),
    new URL('../../../../guest/order/draft/[submissionId]/analysis/page.tsx', import.meta.url),
  ]) {
    const source = readFileSync(pageUrl, 'utf8')
    assert.match(source, /Visual Content Coverage/)
    assert.match(source, /\{bwPageBaseAnalysisLabel\(page\)\}/)
    assert.match(source, /\{bwPageVisualAnalysisLabel\(page\)\}/)
    assert.match(source, /\{bwPageLogoAnalysisLabel\(page\)\}/)
  }
})
const { default: ts } = await import('typescript')
const compile = source => ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
const semantics = { exports: {} }
new Function('exports', 'module', compile(readFileSync(new URL('../../../../../lib/order/finishing-semantics.ts', import.meta.url), 'utf8')))(semantics.exports, semantics)
const parser = { exports: {} }
new Function('exports', 'module', 'require', compile(readFileSync(new URL('../../../../../lib/order/registered-customer-bw-print.ts', import.meta.url), 'utf8')))(parser.exports, parser, () => semantics.exports)
const id = '00000000-0000-4000-8000-000000207001'
const v9page = { page_number: 1, tier_code_snapshot: 'bw_minimum', tier_name_snapshot: 'Minimum', has_graphic: true, black_coverage_pct: 7.25, is_blank: false, commercial_coverage_pct: 10, visual_content_union_pct: 20, visual_content_state: 'DETECTED', logo_state: 'NOT_DETECTED', visual_only: false, algorithm_version: 'bw-printable-visual-v9', pricing_mode: 'visual_only', native_text_line_count: 4, base_content_coverage_pct: 10, base_charge_applicable: false, visual_charge_applicable: true, eligible_vector_content: false, ordinary_image_present: true, visual_surcharge_tier: 'WHOLE_VISUAL', logo_charge_applicable: false }
const response = page => ({ submission_id: id, service_code: 'bw_print', files: [{ file_id: id, file_sequence: 1, original_file_name: 'fixture.pdf', validation_status: 'valid', analysis: { status: 'completed', total_pages: 1, pages: [page] } }] })

for (const [coverage, tier] of [[0, 'bw_minimum'], [20, 'bw_minimum'], [20.01, 'bw_quarter'], [35, 'bw_quarter'], [35.01, 'bw_half'], [50, 'bw_half'], [50.01, 'bw_whole'], [100, 'bw_whole']]) {
  test(`new policy parser accepts ${coverage} as ${tier}`, () => {
    const page = { ...v9page, commercial_tier_policy: 'bw-v9-commercial-20-35-50-v1', commercial_coverage_pct: coverage, base_content_coverage_pct: coverage, tier_code_snapshot: tier }
    assert.ok(parser.exports.parseBwAnalysisResults(response(page)))
    assert.equal(parser.exports.parseBwAnalysisResults(response({ ...page, tier_code_snapshot: 'bw_blank' })), null)
  })
}
test('historical V9 remains 25/50/75 and policy contradictions fail closed', () => {
  const historical = { ...v9page, commercial_coverage_pct: 42.68, base_content_coverage_pct: 42.68, tier_code_snapshot: 'bw_quarter' }
  assert.ok(parser.exports.parseBwAnalysisResults(response(historical)))
  assert.equal(parser.exports.parseBwAnalysisResults(response({ ...historical, commercial_tier_policy: 'bw-v9-commercial-20-35-50-v1' })), null)
  for (const commercial_tier_policy of [null, 'unknown', 1]) assert.equal(parser.exports.parseBwAnalysisResults(response({ ...historical, commercial_tier_policy })), null)
})
test('new Whole identity is displayed as Full Page while historical labels stay unchanged', () => {
  const page = { ...successor, tier_name_snapshot: 'Whole Page', commercial_coverage_pct: 56.92 }
  assert.match(bwPageBaseAnalysisLabel({ ...page, commercial_tier_policy: 'bw-v9-commercial-20-35-50-v1' }), /^Full Page/)
  assert.match(bwPageBaseAnalysisLabel(page), /^Whole Page/)
})
test('shared Registered and Guest parser accepts V9 and historical V8', () => {
  assert.ok(parser.exports.parseBwAnalysisResults(response(v9page)))
  const old = { ...v9page, algorithm_version: 'bw-printable-visual-v8', pricing_mode: null }
  assert.ok(parser.exports.parseBwAnalysisResults(response(old)))
  delete old.algorithm_version
  assert.ok(parser.exports.parseBwAnalysisResults(response(old)))
})
for (const [name, change] of Object.entries({ missingMode: { pricing_mode: undefined }, unknownVersion: { algorithm_version: 'future' }, lineContradiction: { native_text_line_count: 5 }, vectorContradiction: { eligible_vector_content: true }, wrongCharge: { base_charge_applicable: true }, wrongTier: { visual_surcharge_tier: 'QUARTER_VISUAL' }, nonfinite: { black_coverage_pct: Infinity }, duplicateNumbering: { page_number: 2 }, fractionalLines: { native_text_line_count: 1.5 }, blankContradiction: { is_blank: true } })) {
  test(`shared parser fails closed: ${name}`, () => assert.equal(parser.exports.parseBwAnalysisResults(response({ ...v9page, ...change })), null))
}

for (const algorithm_version of [undefined, 'bw-printable-visual-v8', 'bw-printable-visual-v9']) {
  test(`no confirmed logo retains no-surcharge label (${algorithm_version})`, () => {
    assert.equal(bwPageLogoAnalysisLabel({ algorithm_version, logo_state: 'NOT_DETECTED', visual_only: false }), algorithm_version === 'bw-printable-visual-v9' ? '—' : 'No logo surcharge')
  })
}
for (const algorithm_version of [undefined, 'bw-printable-visual-v8']) {
  for (const visual_only of [true, false]) test(`historical logo label is preserved (${algorithm_version}, ${visual_only})`, () => {
    assert.equal(bwPageLogoAnalysisLabel({ algorithm_version, logo_state: 'DETECTED', visual_only }), visual_only ? 'Logo included in base price' : 'Logo surcharge applies')
  })
}
for (const visual_only of [true, false]) {
  test(`V9 logo charge uses actual applicability (${visual_only})`, () => {
    assert.equal(bwPageLogoAnalysisLabel({ ...successor, visual_only, logo_state: 'DETECTED', pricing_mode: 'visual_only', logo_charge_applicable: true }), 'Logo surcharge applies')
  })
  test(`V9 logo-only fallback is accurate (${visual_only})`, () => {
    assert.equal(bwPageLogoAnalysisLabel({ ...successor, visual_only, logo_state: 'DETECTED', pricing_mode: 'base_fallback_logo_only', logo_charge_applicable: false }), 'Logo included in Base Page fallback')
  })
  for (const pricing_mode of ['visual_only', 'base_only', 'base_and_visual', 'base_fallback_subthreshold_image']) test(`V9 uncharged logo is neutral (${pricing_mode}, ${visual_only})`, () => {
    assert.equal(bwPageLogoAnalysisLabel({ ...successor, visual_only, logo_state: 'DETECTED', pricing_mode, logo_charge_applicable: false }), 'Logo detected — no separate logo charge')
  })
}
