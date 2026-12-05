import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import ts from 'typescript'

const files = [
  'components/multi-item-stock-request-form.tsx',
  'components/inventory-transfer-workspace.tsx',
  'components/super-admin/supplier-procurement.tsx',
  'components/super-admin/inventory-administration.tsx',
  'lib/inventory/transfer-read.ts',
  'lib/inventory/transfer-actions.ts',
  'app/staff/inventory/transfers/page.tsx',
  'app/staff/inventory/transfers/actions.ts',
]
const read = file => readFileSync(new URL('../' + file, import.meta.url), 'utf8')

test('controlled corrections TypeScript/TSX parses without syntax diagnostics', () => {
  for (const file of files) {
    const output = ts.transpileModule(read(file), {
      fileName: file,
      reportDiagnostics: true,
      compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.ESNext,
        jsx: ts.JsxEmit.Preserve },
    })
    const errors = (output.diagnostics ?? []).filter(d => d.category === ts.DiagnosticCategory.Error)
    assert.deepEqual(errors.map(d => ts.flattenDiagnosticMessageText(d.messageText, '\n')), [], file)
  }
})

test('multi-item requests use a single batch RPC with per-item unit and minimum validation', () => {
  const ui = read('components/multi-item-stock-request-form.tsx')
  const server = read('lib/inventory/transfer-actions.ts')
  assert.match(ui, /Add Another Item/)
  assert.match(ui, /Minimum request:/)
  assert.match(ui, /Reason \/ Remarks \(required\)/)
  assert.match(ui, /Request Stock/)
  assert.match(ui, /new Set\(lines\.map\(line => line\.itemId\)\)/)
  assert.match(server, /request_interbranch_stock_batch/)
  assert.match(server, /const seen = new Set<string>/)
  assert.match(server, /The multi-item request result could not be confirmed/)
})

test('supplier procurement remains manual, editable, and branch scoped', () => {
  const form = read('components/super-admin/supplier-procurement.tsx')
  const inventory = read('components/super-admin/inventory-administration.tsx')
  assert.match(form, /Contact Supplier/)
  assert.match(form, /Open in Gmail/)
  assert.match(form, /https:\/\/mail\.google\.com\/mail\//)
  assert.match(form, /const requested = items\.filter/)
  assert.doesNotMatch(form, /&to=/)
  assert.doesNotMatch(form, /fetch\(|supabase\.rpc\(/)
  assert.match(inventory, /stockFilter/)
  assert.match(inventory, /scrollIntoView/)
  assert.match(inventory, /procurementOpen && <div[\s\S]*?<SupplierProcurement[\s\S]*?selectedBranchId=\{selectedBranch\}/)
})

test('Tarpaulin compatibility migration is additive and does not rewrite historical snapshots', () => {
  const sql = read('supabase/migrations/20261201175000_three_controlled_corrections.sql')
  assert.match(sql, /swiftpress_tarpaulin_inventory_preview/)
  assert.match(sql, /tarpaulin_physical_provisional/)
  assert.match(sql, /tarpaulin_hem_tape_meter/)
  assert.match(sql, /0\.3048/)
  assert.match(sql, /swiftpress_transfer_batches\.lines/)
  assert.doesNotMatch(sql, /UPDATE\s+public\.orders\s+SET\s+pricing_snapshot/i)
  assert.doesNotMatch(sql, /UPDATE\s+public\.branch_inventory\s+SET\s+quantity_on_hand/i)
  assert.doesNotMatch(sql, /ERRCODE='40001'/)
})

test('three-corrections migration preserves installer role boundaries and minimum unit safety', () => {
  const sql = read('supabase/migrations/20261201175000_three_controlled_corrections.sql')
  assert.match(sql, /GRANT REFERENCES\(id\) ON public\.interbranch_stock_requests TO swiftpress_transfer_owner/)
  assert.match(sql, /REVOKE REFERENCES\(id\) ON public\.interbranch_stock_requests FROM swiftpress_transfer_owner/)
  assert.match(sql, /REVOKE USAGE, CREATE ON SCHEMA swiftpress_transfer_batches FROM postgres/)
  assert.match(sql, /IF NEW\.requested_base<v_required\*v_reporting_conversion THEN/)
  assert.match(sql, /FROM public\.interbranch_stock_requests r\$before\$/)
  assert.match(sql, /SET LOCAL ROLE swiftpress_registered_order_owner;\s*DO \$queue_patch\$/)
  assert.doesNotMatch(sql, /ALTER TABLE swiftpress_transfer_batches\.(requests|lines) OWNER/)
})

test('grants RPC execute before owner transfer and checks protected RPC privileges', () => {
  const sql = read('supabase/migrations/20261201175000_three_controlled_corrections.sql')
  const grantBeforeOwner = [
    ['GRANT EXECUTE ON FUNCTION public.get_interbranch_stock_request_catalog() TO authenticated;',
      'ALTER FUNCTION public.get_interbranch_stock_request_catalog()'],
    ['GRANT EXECUTE ON FUNCTION public.request_interbranch_stock_batch(uuid,jsonb,uuid,text) TO authenticated;',
      'ALTER FUNCTION public.request_interbranch_stock_batch(uuid,jsonb,uuid,text)'],
  ]
  for (const [grant, ownerChange] of grantBeforeOwner) {
    assert.ok(sql.includes(grant), grant)
    assert.ok(sql.indexOf(grant) < sql.indexOf(ownerChange), ownerChange)
  }
  assert.ok(sql.includes("NOT has_function_privilege('authenticated'"))
  assert.ok(sql.includes("NOT has_function_privilege('swiftpress_registered_order_owner'"))
})

test('migration installer grants and queue predecessor guard remain protected', () => {
  const sql = read('supabase/migrations/20261201175000_three_controlled_corrections.sql')
  const tap = read('supabase/tests/database/278_three_controlled_corrections.test.sql')
  assert.ok(sql.indexOf('GRANT swiftpress_transfer_owner TO postgres') >= 0)
  assert.ok(sql.indexOf('GRANT swiftpress_transfer_owner TO postgres') <
    sql.indexOf('CREATE SCHEMA swiftpress_transfer_batches'))
  assert.match(sql, /REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres/)
  assert.match(sql, /REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres/)
  assert.match(sql, /Tarpaulin queue predecessor differs semantically/)
  assert.match(sql, /regexp_replace\(candidate,'\[\[:space:\]\]\+','','g'\)/)
  assert.match(sql, /i\.units_per_reporting_unit=trunc\(i\.units_per_reporting_unit\)/)
  // Catch both the malformed opener and a mismatched closer in source.
  assert.doesNotMatch(tap, /throws_ok\(\$SELECT\b/)
  assert.equal((tap.match(/throws_ok\(\$\$SELECT/g) ?? []).length, 4)
  assert.equal((tap.match(/\)\$\$,\s*'(?:22023|PT409|23505)'/g) ?? []).length, 4)
})

test('Tarpaulin QA Vault prerequisite is guarded and creates a real encrypted PIN', () => {
  const tap = read('supabase/tests/database/194_tarpaulin_integration_correction.test.sql')
  assert.match(tap, /DO \$qa194_vault\$/)
  assert.match(tap, /EXCEPTION WHEN SQLSTATE '22000'/)
  assert.match(tap, /pgsodium_crypto_aead_det_decrypt_by_id/)
  assert.match(tap, /IF v_repair THEN[\s\S]*EXISTS\(SELECT 1 FROM public\.claim_tokens/)
  assert.match(tap, /extensions\.gen_random_bytes\(32\)/)
  assert.match(tap, /PERFORM vault\.create_secret\(/)
  assert.match(tap, /GET DIAGNOSTICS v_deleted = ROW_COUNT/)
  assert.match(tap, /Ready transition creates one active encrypted customer PIN/)
  assert.match(tap, /ROLLBACK;\s*$/)
  assert.doesNotMatch(tap, /ALTER FUNCTION public\.swiftpress_claim_token_encryption_key|DISABLE TRIGGER retention_absolute|SET row_security=off/)
})

