import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const path = new URL('./package-transfer-provenance.ts', import.meta.url)
const parsed = ts.transpileModule(readFileSync(path, 'utf8'), {
  fileName: 'package-transfer-provenance.ts',
  reportDiagnostics: true,
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual((parsed.diagnostics ?? [])
  .filter(d => d.category === ts.DiagnosticCategory.Error)
  .map(d => ts.flattenDiagnosticMessageText(d.messageText, '\n')), [])
const compiledModule = { exports: {} }
new Function('module', 'exports', 'require', parsed.outputText)(
  compiledModule, compiledModule.exports, () => { throw Error('Unexpected runtime dependency') },
)
const { planProvenanceTransfer: plan } = compiledModule.exports
const operator = '00000000-0000-4000-8000-000000000021'
const packages = (id, capacity, unopened, openedBase = '0') => ({
  id, capacity, unopened, openedBase,
})
const source = (overrides = {}) => ({
  verified: true, version: 7, baseBalance: '1843',
  batches: [packages('A', '500', 3, '343')], ...overrides,
})
const destination = (overrides = {}) => ({
  verified: true, version: 9, baseBalance: '200',
  batches: [packages('D', '500', 0, '200')], ...overrides,
})
const select = (batchId, unopened, openedBase = '0') => ({ batchId, unopened, openedBase })
const input = (overrides = {}) => ({
  source: source(), destination: destination(), baseQuantity: '500',
  selections: [select('A', 1)], ...overrides,
})
const receipt = (overrides = {}) => ({
  confirmedBy: operator, expectedVersion: 9, items: [select('A', 1)], ...overrides,
})

test('unconfirmed transfer does not claim a physically Verified receipt', () => {
  const result = plan(input())
  assert.equal(result.sourceLedgerProposalBalances, true)
  assert.equal(result.destinationEvidenceCandidateMatches, false)
  assert.equal(result.awaitsPhysicalReceipt, true)
  assert.equal(result.destinationAfter, null)
  assert.equal(result.expectedSourceVersion, 7)
  assert.equal(result.expectedDestinationVersion, 9)
  assert.deepEqual(result.sourceAfter, [packages('A', '500', 2, '343')])
  assert.deepEqual(result.incoming, [packages('A', '500', 1, '0')])
})

test('a separately confirmed identical physical receipt can be proposed for already trusted destination', () => {
  const result = plan(input({ receipt: receipt() }))
  assert.equal(result.destinationEvidenceCandidateMatches, true)
  assert.equal(result.awaitsPhysicalReceipt, false)
  assert.deepEqual(result.destinationAfter, [
    packages('D', '500', 0, '200'),
    packages('receipt:0', '500', 1, '0'),
  ])
})

test('unverified source or corrupted pretransfer batches are never used for automatic provenance', () => {
  assert.equal(plan(input({ source: source({ verified: false }) })), null)
  assert.equal(plan(input({ source: source({ baseBalance: '1850' }) })), null)
  assert.equal(plan(input({ source: source({ batches: [] }) })), null)
  assert.equal(plan(input({ source: source({ batches: [packages('A', '500', 3, '343'), packages('A', '500', 0)] }) })), null)
})

test('unverified destination remains unverified even with matching physical receipt', () => {
  const result = plan(input({ destination: destination({ verified: false }), receipt: receipt() }))
  assert.equal(result.destinationEvidenceCandidateMatches, false)
  assert.equal(result.destinationAfter, null)
  assert.equal(result.awaitsPhysicalReceipt, true)
})

test('incorrect destination physical count/version/operator never certifies receipt', () => {
  for (const proof of [
    receipt({ items: [select('A', 0, '500')] }),
    receipt({ expectedVersion: 8 }),
    receipt({ confirmedBy: 'untrusted' }),
    receipt({ items: [] }),
    receipt({ items: [select('A', 1), select('A', 1)] }),
  ]) {
    const result = plan(input({ receipt: proof }))
    assert.ok(result)
    assert.equal(result.destinationEvidenceCandidateMatches, false)
  }
})

test('exact opened and sealed package selection preserves original capacity', () => {
  const result = plan(input({
    baseQuantity: '543',
    selections: [select('A', 1, '43')],
    receipt: receipt({ items: [select('A', 1, '43')] }),
  }))
  assert.equal(result.baseQuantity, '543')
  assert.deepEqual(result.sourceAfter, [packages('A', '500', 2, '300')])
  assert.deepEqual(result.incoming, [packages('A', '500', 1, '43')])
  assert.equal(result.destinationEvidenceCandidateMatches, true)
})

test('mixed original package capacities never assume current nominal conversion', () => {
  const result = plan(input({
    source: source({
      baseBalance: '980', batches: [
        packages('old', '480', 1, '0'),
        packages('new', '500', 1, '0'),
      ],
    }),
    baseQuantity: '480', selections: [select('old', 1)],
    receipt: receipt({ items: [select('old', 1)] }),
  }))
  assert.ok(result)
  assert.equal(result.baseQuantity, '480')
  assert.equal(result.incoming[0].capacity, '480')
  assert.deepEqual(result.sourceAfter, [packages('old', '480', 0), packages('new', '500', 1)])
})

test('forbid transfer larger than source or selecting more than physically tracked', () => {
  assert.equal(plan(input({ baseQuantity: '1844' })), null)
  assert.equal(plan(input({ selections: [select('A', 4)], baseQuantity: '2000' })), null)
  assert.equal(plan(input({ selections: [select('A', 0, '344')], baseQuantity: '344' })), null)
  assert.equal(plan(input({ selections: [select('missing', 1)] })), null)
})

test('malformed, fractional precision, zero and duplicate selections fail closed', () => {
  for (const amount of ['0','-1','1.00001','1e3','99999999999','NaN']) {
    assert.equal(plan(input({ baseQuantity: amount })), null, amount)
  }
  assert.equal(plan(input({ selections: [select('A', 1), select('A', 0, '0.1')], baseQuantity: '500.1' })), null)
  assert.equal(plan(input({ selections: [], baseQuantity: '500' })), null)
})

test('evidence planning is pure and never mutates caller-owned inventory records', () => {
  const request = input({ receipt: receipt() })
  const serialized = JSON.stringify(request)
  assert.ok(plan(request))
  assert.equal(JSON.stringify(request), serialized)
  assert.doesNotMatch(readFileSync(path, 'utf8'), /supabase\.rpc\(|fetch\(|UPDATE public\./)
})
