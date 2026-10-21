import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const read = path => readFileSync(path, 'utf8').replace(/\r\n/g, '\n')
const mr03 = read('supabase/mr03-packages/successor-drafts/mr03_threshold_selected_unit.sql')
const mr04 = read('supabase/mr04-packages/successor-drafts/mr04_full_approval_only_atomic_decision.sql')
const mr05 = read('supabase/mr05-packages/notification-successor-drafts/mr05_notification_broadcast.sql')
const base05 = read('supabase/mr05-packages/successor-drafts/mr05_private_broadcast_invalidations.sql')
const body = (source, name) => source.match(new RegExp(`CREATE(?: OR REPLACE)? FUNCTION public\\.${name}\\([\\s\\S]*?AS (\\$[a-z]*\\$)([\\s\\S]*?)\\1;`))?.[2]
const md5 = source => createHash('md5').update(source).digest('hex')

test('MR05 prerequisite hashes match the preserved operational source, including tracking functions', () => {
  for (const name of ['swiftpress_mr05_can_subscribe', 'swiftpress_mr05_emit', 'swiftpress_mr05_order_event', 'swiftpress_mr05_queue_event']) {
    assert.ok(body(base05, name), name)
    assert.ok(mr05.includes(md5(body(base05, name))), name)
  }
})
test('MR04 prerequisite hashes bind the historical atomic and notification definitions', () => {
  for (const [file, name] of [
    ['20261011124000_mr04_atomic_fulfiller_decision.sql', 'decide_interbranch_stock'],
    ['20261011123000_mr04_transfer_notification_contract.sql', 'swiftpress_emit_interbranch_transfer_notification'],
  ]) {
    const original = read(`supabase/mr04-packages/corrected-initial/migrations/${file}`)
    assert.ok(mr04.includes(md5(body(original, name))))
  }
})
test('MR03 conversion stays inside the item lock and existing threshold authority', () => {
  assert.match(mr03, /FOR SHARE/)
  assert.match(mr03, /p_unit IS DISTINCT FROM coalesce\(i.reporting_unit,i.base_unit\)/)
  assert.match(mr03, /v_target<>trunc\(v_target\)/)
  assert.match(mr03, /RETURN public.set_super_admin_inventory_minimum_threshold/)
  assert.match(mr03, /REVOKE EXECUTE ON FUNCTION public.set_super_admin_inventory_minimum_threshold/)
  assert.doesNotMatch(mr03, /UPDATE public.branch_inventory|INSERT INTO public.inventory_transactions/)
})
test('MR05 narrow notification policy and helper grant preserve client isolation', () => {
  assert.match(mr05, /ALTER POLICY swiftpress_mr05_emitter_insert/)
  assert.match(mr05, /payload - 'id' - 'feature' - 'event_id' = '\{\}'::jsonb/)
  assert.match(mr05, /GRANT EXECUTE ON FUNCTION public.current_profile_id\(\) TO swiftpress_mr05_broadcast_owner/)
  assert.doesNotMatch(mr05, /GRANT INSERT[^;]*TO (?:PUBLIC|authenticated|anon|service_role)/)
  assert.doesNotMatch(mr05, /RAISE EXCEPTION[^;]*40001/)
})
test('successors preserve temporary role grantor and prior memberships', () => {
  for (const source of [mr03, mr04, mr05, base05,
    read('supabase/mr03-packages/successor-drafts/mr03_units_and_permissions.sql'),
    read('supabase/mr03-packages/successor-drafts/mr03_legacy_restock_item_lock.sql'),
    read('supabase/mr04-packages/successor-drafts/mr04_request_created_notifications.sql')]) {
    assert.match(source, /CREATE TEMP TABLE/)
    assert.match(source, /m\.grantor='postgres'::regrole/)
    assert.match(source, /SET TRUE GRANTED BY postgres/)
    assert.match(source, /ELSIF NOT r.set_option/)
  }
})
