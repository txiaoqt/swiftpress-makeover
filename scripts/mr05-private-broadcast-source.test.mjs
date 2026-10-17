import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'

const baseline = readFileSync(new URL('../supabase/migrations/20261005201000_notification_event_generation.sql', import.meta.url), 'utf8').replace(/\r\n/g, '\n')
const migration = readFileSync(new URL('../supabase/mr05-packages/after-corrected-initial/migrations/20261012120000_mr05_private_broadcast_invalidations.sql', import.meta.url), 'utf8').replace(/\r\n/g, '\n')
const emitterAuthority = readFileSync(new URL('../supabase/mr05-packages/after-corrected-initial/migrations/20261012121000_mr05_broadcast_emitter_insert_authority.sql', import.meta.url), 'utf8').replace(/\r\n/g, '\n')
const databaseTest = readFileSync(new URL('../supabase/tests/database/208_mr05_private_broadcast_contract.test.sql', import.meta.url), 'utf8').replace(/\r\n/g, '\n')
const configurationBody = source => source.match(/CREATE(?: OR REPLACE)? FUNCTION public\.swiftpress_notify_configuration_changes\(p_area text,p_before jsonb,p_after jsonb\) RETURNS void[\s\S]*?AS \$f\$([\s\S]*?)\$f\$;/)?.[1]

test('protected configuration observer retains its existing body except the approved invalidation call', () => {
  const original = configurationBody(baseline)
  const updated = configurationBody(migration)
  assert.ok(original)
  assert.ok(updated)
  assert.equal(updated.replace(" PERFORM public.swiftpress_mr05_emit('swiftpress:configuration','configuration',gen_random_uuid()::text);\n", ''), original)
  assert.match(migration, /md5\(replace\(prosrc,E'\\r\\n',E'\\n'\)\)='cd7bc6dcd2b9187a689b5e4eae438433'/)
})

test('four source triggers and private topic policy exist without publishing application tables', () => {
  for (const name of ['inventory', 'transfer', 'order', 'queue']) {
    assert.match(migration, new RegExp(`CREATE TRIGGER mr05_${name}_invalidate\\b`))
  }
  assert.match(migration, /CREATE POLICY swiftpress_mr05_private_broadcast_read ON realtime\.messages/)
  assert.match(migration, /CREATE POLICY swiftpress_mr05_private_broadcast_scope ON realtime\.messages\s+AS RESTRICTIVE\b/)
  assert.match(migration, /CREATE POLICY swiftpress_mr05_no_client_publish ON realtime\.messages\s+AS RESTRICTIVE\b/)
  assert.doesNotMatch(migration, /ALTER PUBLICATION|CREATE PUBLICATION|realtime\.broadcast_changes\(/)
  assert.match(migration, /realtime\.send\(jsonb_build_object\('feature',p_feature,'event_id',p_event_id\),\s*'invalidate',p_topic,true\)/)
})

test('dedicated emitter has scoped insert authority and fixture uses writable Auth confirmation', () => {
  assert.match(emitterAuthority, /GRANT INSERT \(id, payload, event, topic, private, extension\)\s+ON realtime\.messages TO swiftpress_mr05_broadcast_owner/)
  assert.match(emitterAuthority, /CREATE POLICY swiftpress_mr05_emitter_insert ON realtime\.messages\s+FOR INSERT TO swiftpress_mr05_broadcast_owner/)
  assert.match(emitterAuthority, /private IS TRUE[\s\S]*?extension = 'broadcast'[\s\S]*?event = 'invalidate'/)
  assert.doesNotMatch(emitterAuthority, /GRANT INSERT[^;]*TO\s+(?:authenticated|anon|service_role)/)
  assert.match(databaseTest, /INSERT INTO auth\.users\(id,aud,role,email,encrypted_password,email_confirmed_at,/)
  assert.doesNotMatch(databaseTest, /encrypted_password,confirmed_at/)
})
