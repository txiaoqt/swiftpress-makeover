import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'

const require = createRequire(import.meta.url)
const loaded = { exports: {} }
const source = readFileSync(new URL('./unit-presentation.ts', import.meta.url), 'utf8')
const code = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
new Function('module', 'exports', 'require', code)(loaded, loaded.exports, require)
const { inventoryOnHandPresentation: present } = loaded.exports
const item = { code: 'a4_bond_paper', baseUnit: 'sheet', reportingUnit: 'ream', unitsPerReportingUnit: 500, quantityOnHand: 49288 }
const papers = ['short_bond_paper', 'long_bond_paper', 'a4_bond_paper', 'a4_c2s_glossy_120_paper',
  'a4_c2s_glossy_150_paper', 'a4_c2s_matte_150_paper', 'a5_c2s_glossy_120_paper',
  'a5_c2s_glossy_150_paper', 'a5_c2s_matte_150_paper']
const tarpInks = ['tarpaulin_black_ink', 'tarpaulin_cyan_ink', 'tarpaulin_magenta_ink', 'tarpaulin_yellow_ink']

test('all 15 approved items show truthful configured equivalents with the complete remainder', () => {
  for (const code of papers) assert.equal(present({ ...item, code }),
    'Unverified package count\n49,288 sheets recorded\nEquivalent to 98 reams + 288 sheets; physical count not verified')
  assert.match(present({ ...item, code: 'lamination_unit', unitsPerReportingUnit: 100, quantityOnHand: 325 }), /3 reams \+ 25 sheets/)
  for (const code of tarpInks) assert.match(present({ ...item, code, baseUnit: 'milliliter', reportingUnit: 'pack', unitsPerReportingUnit: 800, quantityOnHand: 1750 }), /2 packages \+ 150 mL/)
  assert.match(present({ ...item, code: 'tarpaulin_eyelets', baseUnit: 'piece', reportingUnit: 'pack', unitsPerReportingUnit: 100, quantityOnHand: 296 }), /2 packages \+ 96 pieces/)
})

test('runtime conversion changes affect equivalents without establishing physical verification', () => {
  assert.match(present({ ...item, unitsPerReportingUnit: 400 }), /123 reams \+ 88 sheets/)
  assert.match(present({ ...item, quantityOnHand: 1000 }), /Equivalent to 2 reams; physical count not verified$/)
  assert.doesNotMatch(present({ ...item, quantityOnHand: 1000 }), /unopened/)
})

test('all 19 zero balances show only zero Base stock, including absent and unresolved tracking', () => {
  for (const code of [...papers, 'lamination_unit', ...tarpInks, 'tarpaulin_eyelets', 'black_ink', 'cyan_ink', 'magenta_ink', 'yellow_ink']) {
    for (const logicalBottles of [undefined, { status: 'unresolved', version: 0, unopened: null }]) {
      assert.equal(present({ ...item, code, quantityOnHand: 0, logicalBottles }), '0 sheets')
    }
  }
  assert.equal(present({ ...item, code: 'black_ink', baseUnit: 'milliliter', reportingUnit: 'bottle', quantityOnHand: 0 }), '0 mL')
})

test('four standard inks preserve known counts without inferring opened remainders from current capacity', () => {
  for (const code of ['black_ink', 'cyan_ink', 'magenta_ink', 'yellow_ink']) {
    const ink = { ...item, code, baseUnit: 'milliliter', reportingUnit: 'bottle', unitsPerReportingUnit: 75, quantityOnHand: 192.8511 }
    assert.equal(present({ ...ink, logicalBottles: { status: 'verified', version: 7, unopened: 2 } }),
      '2 unopened bottles\nOpened contents unavailable\n192.8511 mL recorded')
    assert.match(present(ink), /^Unverified package count\n192.8511 mL recorded/)
  }
})

test('exact scaled arithmetic preserves four decimals, singular units and large quantities', () => {
  assert.match(present({ ...item, code: 'tarpaulin_black_ink', baseUnit: 'milliliter', reportingUnit: 'pack', unitsPerReportingUnit: 800, quantityOnHand: 800.0001 }), /1 package \+ 0.0001 mL/)
  assert.match(present({ ...item, quantityOnHand: 501 }), /1 ream \+ 1 sheet/)
  assert.match(present({ ...item, quantityOnHand: 9999999999.9999 }), /19,999,999 reams \+ 499.9999 sheets/)
})

test('missing conversion never invents an equivalent and invalid balances fail closed', () => {
  for (const unitsPerReportingUnit of [0, -1, NaN, Infinity]) {
    assert.equal(present({ ...item, unitsPerReportingUnit }), 'Unverified package count\n49,288 sheets recorded')
  }
  assert.equal(present({ ...item, reportingUnit: null }), 'Unverified package count\n49,288 sheets recorded')
  for (const quantityOnHand of [-1, NaN, Infinity, 1.00001]) assert.throws(() => present({ ...item, quantityOnHand }))
})

test('six physical finishing identities and Base-only items retain their existing presentation', () => {
  for (const code of ['folder_long', 'folder_short', 'expanding_envelope_long', 'expanding_envelope_short',
    'brown_envelope_long', 'brown_envelope_short', 'photo_paper_a4_matte', 'photo_paper_a4_glossy',
    'tarpaulin_vinyl', 'tarpaulin_hem_tape_meter']) assert.equal(present({ ...item, code }), null)
})

const verified = (unit, unopened, full, openedCount, partial) => ({ contract_version: 1, status: 'verified', version: 9,
  unopened, unopened_base: full, opened_count: openedCount, opened_base: partial,
  package_units: unopened + openedCount ? [{ unit, unopened, unopened_base: full, opened_count: openedCount, opened_base: partial }] : [] })
test('verified packages expose actual original-capacity contents, with plural opened aggregates', () => {
  const proof = verified('ream', 98, '49000.0000', 1, '288.0000')
  assert.equal(present({ ...item, logicalPackages: proof }), '98 unopened reams\n+ 288 sheets in opened ream\nTotal: 49,288 sheets')
  const bottles = verified('bottle', 3, '150.0000', 2, '51.0000')
  assert.equal(present({ ...item, code: 'black_ink', baseUnit: 'milliliter', reportingUnit: 'bottle', unitsPerReportingUnit: 83, quantityOnHand: 201, logicalBottles: bottles }),
    '3 unopened bottles\n+ 51 mL across 2 opened bottles\nTotal: 201 mL')
  const mixed = { ...verified('bottle', 1, '50.0000', 0, '0.0000'), unopened: 3, unopened_base: '1650.0000',
    package_units: [verified('bottle', 1, '50.0000', 0, '0.0000').package_units[0], verified('pack', 2, '1600.0000', 0, '0.0000').package_units[0]] }
  assert.match(present({ ...item, code: 'tarpaulin_black_ink', baseUnit: 'milliliter', reportingUnit: 'cartridge', quantityOnHand: 1650, logicalPackages: mixed }), /^1 unopened bottle \+ 2 unopened packages\nTotal: 1,650 mL$/)
})
test('strict versioned evidence rejects malformed totals, duplicate units, stale Base and unsupported identities', () => {
  const { parsePackageAccounting: parse, parseBottleAccounting } = loaded.exports
  const proof = verified('ream', 98, '49000.0000', 1, '288.0000')
  assert.deepEqual(parse(proof, item.code, item.quantityOnHand), proof)
  assert.equal(parse(undefined, item.code, item.quantityOnHand), undefined)
  for (const bad of [null, { ...proof, contract_version: 2 }, { ...proof, opened_base: 288 }, { ...proof, unopened: 99 },
    { ...proof, package_units: [...proof.package_units, ...proof.package_units] }, { ...proof, status: 'unresolved' }, { ...proof, version: -1 }]) {
    assert.throws(() => parse(bad, item.code, item.quantityOnHand))
  }
  assert.throws(() => parse(proof, item.code, 49289))
  assert.throws(() => parse(proof, 'folder_short', 49288))
  assert.throws(() => parseBottleAccounting({ ...verified('bottle', 1, '50.0000', 1, '0.0001'), opened_base: '0.0002' }, 50.0001))
  assert.deepEqual(parseBottleAccounting(verified('bottle', 1, '50.0000', 1, '0.0001'), 50.0001).opened_base, '0.0001')
})
