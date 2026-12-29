import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import test from 'node:test'
import React from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import ts from 'typescript'

const require = createRequire(import.meta.url)
function load(relative, dependencies) {
  const testModule = { exports: {} }
  const code = ts.transpileModule(readFileSync(new URL(relative, import.meta.url), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
  }).outputText
  new Function('module', 'exports', 'require', code)(testModule, testModule.exports, name => name in dependencies ? dependencies[name] : require(name))
  return testModule.exports
}
const units = load('../../lib/inventory/unit-presentation.ts', {})
function nodes(tree) {
  if (Array.isArray(tree)) return tree.flatMap(nodes)
  if (!React.isValidElement(tree)) return []
  return [tree, ...nodes(tree.props.children)]
}
function mountedEditor(item, save) {
  const slots = []
  let cursor = 0
  let submit
  const mockReact = { ...React,
    useState(initial) {
      const index = cursor++
      if (!(index in slots)) slots[index] = initial
      return [slots[index], value => { slots[index] = typeof value === 'function' ? value(slots[index]) : value }]
    },
    useActionState(action, initial) {
      const index = cursor++
      if (!(index in slots)) slots[index] = initial
      submit = async form => { slots[index] = await action(slots[index], form) }
      return [slots[index], submit, false]
    },
  }
  const api = load('./physical-inventory-printing.tsx', {
    react: mockReact,
    '../../lib/inventory/unit-presentation': units,
    '../../app/super-admin/configuration/physical-inventory-actions': { updateInventoryPackageAction: save },
  })
  const tree = api.PhysicalInventoryPrinting({ configuration: { items: [item], rules: [], photo_sizes: [], branches: [] }, requestIds: {} })
  let element = nodes(tree).find(node => node.type.name === 'PackageEditor')
  if (!element) {
    const printer = nodes(tree).find(node => node.type.name === 'PrinterInk' && node.props.pool === (item.code.startsWith('tarpaulin_') ? 'tarpaulin' : 'standard'))
    element = nodes(printer.type(printer.props)).find(node => node.type.name === 'PackageEditor')
    slots.length = 0
  }
  assert.ok(element)
  let output
  const render = () => { cursor = 0; output = element.type(element.props); return output }
  const input = name => nodes(output).find(node => node.props.name === name)
  const form = () => {
    const data = new FormData()
    for (const name of ['inventory_item_id', 'expected', 'reporting_unit', 'capacity']) data.set(name, input(name).props.value)
    return data
  }
  render()
  return { render, input, form, submit: form => submit(form), html: () => renderToStaticMarkup(output) }
}
const item = { id: '00000000-0000-4000-8000-000000198001', code: 'tarpaulin_eyelets', display_name: 'Eyelets', base_unit: 'piece', reporting_unit: 'pack', units_per_reporting_unit: 100, is_active: true }

test('successful conversion updates fields, summary, and the next expected state in the same mount', async () => {
  const expected = []
  const editor = mountedEditor(item, async (_state, form) => {
    expected.push(JSON.parse(form.get('expected')))
    return { status: 'success', message: 'Saved conversion', savedPackage: { reporting_unit: form.get('reporting_unit'), capacity: Number(form.get('capacity')) } }
  })
  editor.input('capacity').props.onChange({ target: { value: '800' } })
  editor.render()
  await editor.submit(editor.form())
  editor.render()
  assert.match(editor.html(), /1 Package = 800 pieces/)
  assert.match(editor.html(), /Saved conversion/)
  assert.equal(editor.input('capacity').props.value, '800')
  assert.deepEqual(JSON.parse(editor.input('expected').props.value), { reporting_unit: 'pack', capacity: 800 })
  editor.input('capacity').props.onChange({ target: { value: '900' } })
  editor.render()
  await editor.submit(editor.form())
  editor.render()
  assert.deepEqual(expected, [{ reporting_unit: 'pack', capacity: 100 }, { reporting_unit: 'pack', capacity: 800 }])
  assert.match(editor.html(), /1 Package = 900 pieces/)
})
test('failed or stale conversion retains confirmed values and the editable draft', async () => {
  const editor = mountedEditor(item, async () => ({ status: 'error', message: 'Conversion changed; retry' }))
  editor.input('capacity').props.onChange({ target: { value: '800' } })
  editor.render()
  await editor.submit(editor.form())
  editor.render()
  assert.match(editor.html(), /1 Package = 100 pieces/)
  assert.match(editor.html(), /Conversion changed; retry/)
  assert.equal(editor.input('capacity').props.value, '800')
  assert.deepEqual(JSON.parse(editor.input('expected').props.value), { reporting_unit: 'pack', capacity: 100 })
})
for (const pool of ['standard', 'tarpaulin']) test(`${pool} container changes from Bottle to Package without a refresh or stale second save`, async () => {
  const expected = []
  const editor = mountedEditor({ ...item, code: pool === 'standard' ? 'black_ink' : 'tarpaulin_black_ink',
    display_name: 'Black Ink', base_unit: 'milliliter', reporting_unit: 'bottle', units_per_reporting_unit: 800 }, async (_state, form) => {
    expected.push(JSON.parse(form.get('expected')))
    return { status: 'success', message: 'Saved conversion', savedPackage: { reporting_unit: form.get('reporting_unit'), capacity: Number(form.get('capacity')) } }
  })
  editor.input('reporting_unit').props.onChange({ target: { value: 'pack' } })
  editor.render()
  await editor.submit(editor.form())
  editor.render()
  assert.equal(editor.input('reporting_unit').props.value, 'pack')
  assert.equal(editor.input('capacity').props.value, '800')
  assert.match(editor.html(), /1 Package = 800 mL/)
  assert.match(editor.html(), /Package · 800 mL/)
  await editor.submit(editor.form())
  assert.deepEqual(expected, [{ reporting_unit: 'bottle', capacity: 800 }, { reporting_unit: 'pack', capacity: 800 }])
})
test('package action returns exact confirmed values only after a successful protected RPC', async () => {
  for (const error of [null, { code: '40001' }]) {
    const calls = []
    const api = load('../../app/super-admin/configuration/physical-inventory-actions.ts', {
      '@/web/invalidation': { revalidatePath() {} },
      '../../../lib/auth/super-admin': { requireSuperAdmin: async () => ({ supabase: { rpc: async (name, args) => { calls.push({ name, args }); return { error } } } }) },
      '../../../lib/super-admin/physical-inventory-configuration': { getPhysicalInventoryConfiguration: async () => ({ items: [item] }) },
    })
    const form = new FormData()
    for (const [key, value] of Object.entries({ inventory_item_id: item.id, reporting_unit: 'pack', capacity: '800', expected: JSON.stringify({ reporting_unit: 'pack', capacity: 100 }) })) form.set(key, value)
    const result = await api.updateInventoryPackageAction({ status: 'idle', message: '' }, form)
    assert.equal(calls[0].name, 'set_super_admin_inventory_package')
    assert.equal(calls[0].args.p_capacity, '800')
    assert.deepEqual(result.savedPackage, error ? undefined : { reporting_unit: 'pack', capacity: 800 })
    assert.equal(result.status, error ? 'error' : 'success')
  }
})
test('ink defaults remain blank, numeric-only, and grouped without configurable fixed materials', () => {
  const api = load('./physical-inventory-printing.tsx', {
    react: { ...React, useActionState: (_action, initial) => [initial, () => {}, false] },
    '../../lib/inventory/unit-presentation': units,
    '../../app/super-admin/configuration/physical-inventory-actions': {},
  })
  const defaults = { black_ml_per_coverage_equivalent: 0.0144, equal_cmy_ml_per_channel_coverage_equivalent: 0.0087,
    book_binding_medium_ml_per_page: 0.0288, tarpaulin_ml_per_square_foot: 0.175, photo: { loose_3r: 0.02 } }
  const configuration = { version: 1, physical_model_version: 5, defaults, items: [item,
    { ...item, id: 'photo', code: 'a4_matte_photo_paper', display_name: 'Photo Paper', base_unit: 'sheet', reporting_unit: null },
    { ...item, id: 'vinyl', code: 'tarpaulin_vinyl_10oz', display_name: 'Vinyl', base_unit: 'square_foot', reporting_unit: null }],
    rules: [], branches: [], photo_sizes: ['loose_3r'] }
  const html = renderToStaticMarkup(React.createElement(api.PhysicalInventoryPrinting, { configuration, requestIds: {} }))
  assert.match(html, /placeholder="0.0144"[^>]*value=""/)
  assert.doesNotMatch(html, /placeholder="System/)
  assert.match(html, /3R Black ink, mL per piece/)
  assert.match(html, /0.1392 mL/)
  assert.match(html, /Default Ink Tiers/)
  assert.doesNotMatch(html, /<details[^>]*open/)
  for (const title of ['Paper &amp; Print Media','Photo Paper','Lamination','Finishing Materials','Tarpaulin Materials']) assert.ok(html.includes(title))
  assert.doesNotMatch(html, /name="inventory_item_id" value="(?:photo|vinyl)"/)
})
