import assert from 'node:assert/strict'
import test from 'node:test'

import { bwPageBaseAnalysisLabel } from './bw-page-base-analysis-label.ts'

test('blank B&W page status is exactly BLANK', () => {
  assert.equal(
    bwPageBaseAnalysisLabel({
      is_blank: true,
      visual_only: false,
      tier_name_snapshot: 'unused blank tier name',
    }),
    'BLANK',
  )
})
