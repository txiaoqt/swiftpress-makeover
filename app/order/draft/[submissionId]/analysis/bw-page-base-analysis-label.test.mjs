import assert from 'node:assert/strict'
import test from 'node:test'
import { bwPageBaseAnalysisLabel } from './bw-page-base-analysis-label.ts'

test('blank content preserves blank semantic', () => {
  assert.equal(bwPageBaseAnalysisLabel({is_blank:true,visual_only:false,tier_name_snapshot:'unused',commercial_coverage_pct:0}), 'Blank — no content detected')
})
for (const [tier, coverage] of [['Minimum',6.36],['Quarter Page',32.1],['Half Page',61.45],['Whole Page',82.3]]) {
  for (const visual_only of [true,false]) test(`${tier} preserves actual tier with visual_only=${visual_only}`, () => {
    assert.equal(bwPageBaseAnalysisLabel({is_blank:false,visual_only,tier_name_snapshot:tier,commercial_coverage_pct:coverage}), `${tier} content — ${coverage.toFixed(2)}% detected`)
  })
}
