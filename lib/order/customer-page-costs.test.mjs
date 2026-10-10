import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import ts from 'typescript'

const compile = source => ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
const require = createRequire(import.meta.url)
for (const extension of ['.ts', '.tsx']) require.extensions[extension] = (module, filename) => {
  const source = readFileSync(filename, 'utf8')
  const output = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX } }).outputText
  module._compile(output, filename)
}
const React = require('react')
const { renderToStaticMarkup } = require('react-dom/server')
const { CustomerPageCostTable } = require('../../components/order/customer-page-cost-table.tsx')
const mod = { exports: {} }
new Function('exports', 'module', compile(readFileSync(new URL('./customer-page-costs.ts', import.meta.url), 'utf8')))(mod.exports, mod)
const { consolidateCustomerPageCosts: group, amountCentavos } = mod.exports
const id = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
function fixture(amounts = [1.5, 2], copies = 1, labels = ['Minimum', 'Logo']) {
  const total = amounts.reduce((sum, amount) => sum + amountCentavos(amount) * copies, 0) / 100
  return { quantity: copies, total_pages: 1, total_amount: total, subtotal_amount: total, finishing_amount: 0,
    files: [{ id: id(1), original_file_name: 'same.pdf', file_sequence: 1, page_count: 1 }],
    cost_items: amounts.map((amount, i) => ({ id: i + 1, item_type: 'document_page', description: `same.pdf - Page 1 - ${labels[i]}`, quantity: copies, line_amount: amountCentavos(amount) * copies / 100 })),
    page_cost_contract: { version: 1, pages: [{ file_page_analysis_id: 11, file_id: id(1), page_number: 1, is_blank: false }],
      items: amounts.map((_, i) => ({ cost_item_id: i + 1, file_page_analysis_id: 11, target_file_id: null, target_page_number: null })) } }
}
for (const [name, amounts, labels] of [
  ['Base', [1.5], ['Minimum']],
  ['Base + Logo', [1.5, 2], ['Minimum', 'Logo']],
  ['Visual only', [3], ['Quarter visual - Visual Coverage Pricing']],
  ['Base + Visual', [1.5, 3], ['Minimum', 'Whole visual surcharge']],
  ['Base + Visual + Logo', [1.5, 3, 2], ['Minimum', 'Whole visual surcharge', 'Logo']],
  ['Full Page', [5], ['Full Page']],
  ['fractional centavo accumulation', [0.1, 0.2], ['Minimum', 'Logo']],
]) {
  for (const copies of [1, 2, 3]) test(`${name}, ${copies} copies`, () => {
    const input = fixture(amounts, copies, labels)
    const output = group(input)
    assert.equal(output.state, 'consolidated')
    assert.equal(output.files[0].pages.length, 1)
    assert.equal(output.files[0].pages[0].quantity, copies)
    assert.equal(output.files[0].pages[0].amountCentavos, amountCentavos(input.total_amount))
    assert.equal(output.files[0].pages[0].description, `same.pdf - Page 1 - ${labels.join(' + ')}`)
  })
}

test('Registered and Guest use the shared descriptive table with one Base + Logo row', () => {
  const input = fixture()
  input.files[0].original_file_name = 'Chapters-1-3-Template.docx'
  input.cost_items[0].description = 'Chapters-1-3-Template.docx - Page 1 - Minimum'
  input.cost_items[1].description = 'Chapters-1-3-Template.docx - Page 1 - Logo'
  for (const customer of ['Registered', 'Guest']) {
    const output = group({ ...input, customer })
    assert.equal(output.state, 'consolidated')
    const html = renderToStaticMarkup(React.createElement(CustomerPageCostTable, { costs: output }))
    assert.match(html, /<th scope="col"[^>]*>Description<\/th>/)
    assert.match(html, /Chapters-1-3-Template\.docx - Page 1 - Minimum \+ Logo/)
    assert.equal((html.match(/<tbody[^>]*><tr/g) ?? []).length, 1)
    assert.match(html, /<td[^>]*>1<\/td><td[^>]*>₱3\.50<\/td>/)
  }
})

test('rendered Visual + Logo row retains each authoritative charge label', () => {
  const output = group(fixture([1.5, 3, 2], 1, ['Minimum', 'Whole visual surcharge', 'Logo']))
  const html = renderToStaticMarkup(React.createElement(CustomerPageCostTable, { costs: output }))
  assert.match(html, /same\.pdf - Page 1 - Minimum \+ Whole visual surcharge \+ Logo/)
  assert.match(html, /₱6\.50/)
  assert.equal((html.match(/<tbody[^>]*><tr/g) ?? []).length, 1)
})
test('identical filenames stay separate; files/pages sort by authoritative sequence', () => {
  const input = fixture([1.5])
  input.files.unshift({ id: id(2), original_file_name: 'same.pdf', file_sequence: 2, page_count: 2 })
  input.total_pages = 3
  input.page_cost_contract.pages.unshift({ file_page_analysis_id: 13, file_id: id(2), page_number: 2, is_blank: true }, { file_page_analysis_id: 12, file_id: id(2), page_number: 1, is_blank: false })
  input.cost_items.push({ id: 2, item_type: 'document_page', description: 'same.pdf - Page 1 - Quarter', quantity: 1, line_amount: 3 })
  input.page_cost_contract.items.push({ cost_item_id: 2, file_page_analysis_id: 12, target_file_id: null, target_page_number: null })
  input.subtotal_amount = input.total_amount = 4.5
  const output = group(input)
  assert.equal(output.state, 'consolidated')
  assert.deepEqual(output.files.map(file => file.id), [id(1), id(2)])
  assert.deepEqual(output.files[1].pages.map(page => [page.pageNumber, page.amountCentavos]), [[1, 300], [2, 0]])
  assert.deepEqual(output.files[1].pages.map(page => page.description), ['same.pdf - Page 1 - Quarter', 'same.pdf - Page 2 - Blank'])
  assert.equal(output.files[0].pages[0].description, 'same.pdf - Page 1 - Minimum')
})

test('different pages of one file retain separate charge labels and amounts', () => {
  const input = fixture()
  input.files[0].page_count = 2
  input.total_pages = 2
  input.page_cost_contract.pages.push({ file_page_analysis_id: 12, file_id: id(1), page_number: 2, is_blank: false })
  input.cost_items.push({ id: 3, item_type: 'document_page', description: 'same.pdf - Page 2 - Half', quantity: 1, line_amount: 4 })
  input.page_cost_contract.items.push({ cost_item_id: 3, file_page_analysis_id: 12, target_file_id: null, target_page_number: null })
  input.subtotal_amount = input.total_amount = 7.5
  const output = group(input)
  assert.deepEqual(output.files[0].pages.map(page => [page.description, page.amountCentavos]), [
    ['same.pdf - Page 1 - Minimum + Logo', 350], ['same.pdf - Page 2 - Half', 400],
  ])
})
test('page-targeted finishing consolidates; order/file-wide finishing stays separate', () => {
  const input = fixture([1.5])
  input.cost_items.push({ id: 2, item_type: 'lamination', description: 'Lamination - page 1', quantity: 1, line_amount: 10 }, { id: 3, item_type: 'folder_short', description: 'Folder', quantity: 2, line_amount: 12 })
  input.page_cost_contract.items.push({ cost_item_id: 2, file_page_analysis_id: null, target_file_id: id(1), target_page_number: 1 }, { cost_item_id: 3, file_page_analysis_id: null, target_file_id: null, target_page_number: null })
  input.finishing_amount = 22; input.total_amount = 23.5
  const output = group(input)
  assert.equal(output.files[0].pages[0].amountCentavos, 1150)
  assert.equal(output.files[0].pages[0].description, 'same.pdf - Page 1 - Minimum + Laminated')
  assert.equal(output.otherCharges[0].amountCentavos, 1200)
  assert.equal(output.otherCharges[0].description, 'Folder')
  assert.equal(output.otherCharges[0].quantity, 2)
  input.page_cost_contract.items[2].target_file_id = id(1)
  assert.equal(group(input).otherCharges.length, 1)
})

test('Registered and Guest render page lamination as Laminated without repeating the page number', () => {
  const input = fixture()
  input.files[0].original_file_name = 'Chapters-1-3-Template.docx'
  input.cost_items[0].description = 'Chapters-1-3-Template.docx - Page 1 - Minimum'
  input.cost_items[1].description = 'Chapters-1-3-Template.docx - Page 1 - Logo'
  input.cost_items.push({ id: 3, item_type: 'lamination', description: 'Lamination - page 1', quantity: 1, line_amount: 10 })
  input.page_cost_contract.items.push({ cost_item_id: 3, file_page_analysis_id: null, target_file_id: id(1), target_page_number: 1 })
  input.finishing_amount = 10; input.total_amount = 13.5
  for (const customer of ['Registered', 'Guest']) {
    const output = group({ ...input, customer })
    assert.equal(output.state, 'consolidated')
    assert.deepEqual(output.files[0].pages.map(page => [page.description, page.quantity, page.amountCentavos]),
      [['Chapters-1-3-Template.docx - Page 1 - Minimum + Logo + Laminated', 1, 1350]])
    assert.equal(input.cost_items[2].description, 'Lamination - page 1')
    const html = renderToStaticMarkup(React.createElement(CustomerPageCostTable, { costs: output }))
    assert.match(html, /Chapters-1-3-Template\.docx - Page 1 - Minimum \+ Logo \+ Laminated/)
    assert.doesNotMatch(html, /Lamination - page 1/)
    assert.equal((html.match(/<tbody[^>]*><tr/g) ?? []).length, 1)
    assert.match(html, /₱13\.50/)
  }
})

test('non-page lamination retains its original description', () => {
  const input = fixture([1.5], 1, ['Minimum'])
  input.cost_items.push({ id: 2, item_type: 'lamination', description: 'Lamination - page 1', quantity: 1, line_amount: 10 })
  input.page_cost_contract.items.push({ cost_item_id: 2, file_page_analysis_id: null, target_file_id: id(1), target_page_number: null })
  input.finishing_amount = 10; input.total_amount = 11.5
  const output = group(input)
  assert.equal(output.files[0].pages[0].description, 'same.pdf - Page 1 - Minimum')
  assert.equal(output.otherCharges[0].description, 'Lamination - page 1')
  assert.equal(output.otherCharges[0].amountCentavos, 1000)
})
test('missing capability safely retains legacy detail and exact total', () => {
  const input = fixture(); delete input.page_cost_contract
  assert.equal(group(input).state, 'legacy')
  input.total_amount = 1
  assert.equal(group(input).state, 'invalid')
})
for (const [name, corrupt] of Object.entries({
  nullContract: x => x.page_cost_contract = null,
  unknownVersion: x => x.page_cost_contract.version = 2,
  missingPage: x => x.page_cost_contract.pages = [],
  duplicatePageId: x => x.page_cost_contract.pages.push(x.page_cost_contract.pages[0]),
  duplicateFile: x => x.files.push(x.files[0]),
  duplicateCost: x => x.cost_items.push(x.cost_items[0]),
  duplicateMapping: x => x.page_cost_contract.items.push(x.page_cost_contract.items[0]),
  missingMapping: x => x.page_cost_contract.items.pop(),
  unownedFile: x => x.page_cost_contract.pages[0].file_id = id(99),
  unknownPage: x => x.page_cost_contract.items[0].file_page_analysis_id = 99,
  missingPageIdentity: x => x.page_cost_contract.items[0].file_page_analysis_id = null,
  missingIdentityField: x => delete x.page_cost_contract.items[0].file_page_analysis_id,
  contradictoryTarget: x => { x.page_cost_contract.items[0].target_file_id = id(1); x.page_cost_contract.items[0].target_page_number = 2 },
  pageWithoutFile: x => x.page_cost_contract.items[0].target_page_number = 1,
  fakeCopyCount: x => x.cost_items[0].quantity = 2,
  pricedBlank: x => x.page_cost_contract.pages[0].is_blank = true,
  malformedBlank: x => x.page_cost_contract.pages[0].is_blank = null,
  missingNonblankCharge: x => { x.cost_items = []; x.page_cost_contract.items = []; x.total_amount = x.subtotal_amount = 0 },
  contradictoryTotal: x => x.total_amount = 2,
  fractionalCentavo: x => x.cost_items[0].line_amount = 1.501,
  overflow: x => x.cost_items[0].line_amount = '9999999999999999.99',
})) test(`fails closed: ${name}`, () => { const input = fixture(); corrupt(input); assert.equal(group(input).state, 'invalid') })
for (const service of ['bw_print', 'colored_print']) for (const status of ['draft', 'payment_pending']) test(`${service} ${status} Registered/Guest parity`, () => {
  assert.equal(group({ ...fixture(), service: { code: service }, status, is_locked: status === 'payment_pending' }).files[0].pages[0].amountCentavos, 350)
})
test('fixed decimal amounts reject invalid precision and preserve trailing zeroes', () => {
  assert.equal(amountCentavos('3.5000'), 350)
  assert.equal(amountCentavos('0.01'), 1)
  assert.equal(amountCentavos('0.001'), null)
  assert.equal(amountCentavos(Infinity), null)
})
