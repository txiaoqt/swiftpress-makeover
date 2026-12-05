import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const source = readFileSync(new URL('./registered-customer-photo-print.ts', import.meta.url), 'utf8')
const transpiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText
const cjsModule = { exports: {} }
new Function('exports', 'module', transpiled)(cjsModule.exports, cjsModule)
const contract = cjsModule.exports
const id = '00000000-0000-4000-8000-000000000075'

const option = {
  code: 'package_2x2', category: 'package', display_name: '2×2 Photo Package', description: '4 pieces',
  included_quantity: 4, default_material: 'matte',
  configuration: { dimensions: '2 × 2 in', components: [{ size_code: '2x2', display_name: '2×2', quantity: 4 }], add_ons: { with_name: { display_name: 'With Name', amount: '10.00', etc_seconds: 240 }, formal_attire: { display_name: 'Formal Attire', amount: '20.00', etc_seconds: 240 }, toga: { display_name: 'Toga', amount: '70.00', etc_seconds: 240 } } },
  rates: [{ material: null, amount: '50.00' }],
}

test('Photo configuration accepts the protected Package contract', () => {
  const parsed = contract.parsePhotoConfiguration({
    submission_id: id, service_code: 'photo_print', selected_option_code: 'package_2x2', selected_material: null,
    quantity: 3, selected_add_ons: ['with_name'], name_to_display: 'Juan Dela Cruz', options: [option],
    file: { id, original_file_name: 'portrait.jpg', mime_type: 'image/jpeg', validation_status: 'valid' },
  })
  assert.equal(parsed.name_to_display, 'Juan Dela Cruz')
  assert.equal(parsed.options[0].rates[0].amount, 50)
  assert.deepEqual(Object.fromEntries(Object.entries(parsed.options[0].configuration.add_ons).map(([code, addOn]) => [code, addOn.amount])), { with_name: 10, formal_attire: 20, toga: 70 })
})

test('Photo configuration rejects invalid material and add-on codes', () => {
  const base = { submission_id: id, service_code: 'photo_print', selected_option_code: null, selected_material: null, quantity: 1, selected_add_ons: [], name_to_display: null, options: [option], file: null }
  assert.equal(contract.parsePhotoConfiguration({ ...base, selected_material: 'silk' }), null)
  assert.equal(contract.parsePhotoConfiguration({ ...base, selected_add_ons: ['white_background'] }), null)
  assert.equal(contract.parsePhotoConfiguration({ ...base, selected_add_ons: ['formal_attire', 'toga'] }), null)
  assert.equal(contract.parsePhotoConfiguration({ ...base, selected_add_ons: ['with_name', 'formal_attire', 'toga'] }), null)
  assert.notEqual(contract.parsePhotoConfiguration({ ...base, selected_add_ons: ['with_name', 'formal_attire'] }), null)
  assert.notEqual(contract.parsePhotoConfiguration({ ...base, selected_add_ons: ['with_name', 'toga'] }), null)
})

test('Photo cost preview keeps exact production facts and rejects document-shaped data', () => {
  const preview = {
    submission_id: id, status: 'draft', is_locked: false,
    branch: { id, name: 'Branch', address: 'Address' }, service: { code: 'photo_print', display_name: 'Photo Print' },
    photo_configuration: { mode: 'package', option_code: 'package_2x2', option_name: '2×2 Photo Package', dimensions: '2 × 2 in', sets_or_pieces: 3, quantity_label: 'Sets', included_quantity_per_set: 4, components: [{ size_code: '2x2', display_name: '2×2', quantity: 4, total_quantity: 12 }], total_physical_pieces: 12, material: 'matte', material_display_name: 'Matte Photo Paper', white_background_required: true, selected_add_ons: ['formal_attire'], name_to_display: null, base_unit_amount: '50.00', etc_seconds: 1200 },
    files: [{ id, file_sequence: 1, original_file_name: 'portrait.jpg', mime_type: 'image/jpeg' }],
    cost_items: [{ id: 1, description: 'base', quantity: 3, unit_amount: '50.00', line_amount: '150.00' }],
    subtotal_amount: '150.00', addon_amount: '20.00', total_amount: '170.00', uses_provisional_configuration: false,
  }
  assert.equal(contract.parsePhotoCostPreview(preview).total_amount, 170)
  assert.equal(contract.parsePhotoCostPreview({ ...preview, photo_configuration: { ...preview.photo_configuration, mode: 'document' } }), null)
})


test('Photo rate projection rejects negative numeric rates and add-on amounts', () => {
  const base = { submission_id: id, service_code: 'photo_print', selected_option_code: null,
    selected_material: null, quantity: 1, selected_add_ons: [], name_to_display: null, file: null }
  assert.equal(contract.parsePhotoConfiguration({ ...base, options: [{ ...option, rates: [{ material: null, amount: -1 }] }] }), null)
  assert.equal(contract.parsePhotoConfiguration({ ...base, options: [{ ...option, configuration: { ...option.configuration,
    add_ons: { ...option.configuration.add_ons, with_name: { display_name: 'With Name', amount: -1, etc_seconds: 240 } } } }] }), null)
})
