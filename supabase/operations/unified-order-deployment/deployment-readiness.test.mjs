import test from 'node:test'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import { createRequire } from 'node:module'
import vm from 'node:vm'

test('observed hosted1.96.4 stays unavailable until qualified; no DELETE fallback', async () => {
  const ts = createRequire(import.meta.url)('typescript'), exports = {}, calls = []
  const file = new URL('../../../lib/files/abandoned-draft-versioned-storage.ts', import.meta.url)
  vm.runInNewContext(ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
  }).outputText, { exports, URL, TextDecoder, Uint8Array, Date })
  const port = exports.versionedStorageRemoval('https://provider.example.invalid', 'synthetic-key', async (url, options) => {
    calls.push({ url, method: options.method })
    return new Response('1.96.4', { headers: { 'content-length': '6' } })
  })
  assert.equal(await port.available(), false)
  await assert.rejects(port.remove({}), /unavailable/i)
  assert.equal(calls.length, 1)
  assert.equal(calls[0].method, 'GET')
})

test('compatibility prerequisite leaves historical migration guards and history operations intact', () => {
  const source = fs.readFileSync(new URL('./01_exact_predecessor_line_endings.sql', import.meta.url), 'utf8')
  assert.match(source, /Exact deployment predecessor\/security differs/)
  assert.match(source, /md5\(replace\(definition/)
  assert.doesNotMatch(source, /(?:INSERT|UPDATE|DELETE)\s+(?:INTO\s+|FROM\s+)?supabase_migrations/i)
  assert.doesNotMatch(source, /(?:ALTER|CREATE)\s+ROLE[^;]*\bBYPASSRLS\b|DISABLE\s+(?:ROW\s+LEVEL\s+SECURITY|TRIGGER)/i)
  assert.match(source, /REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres/)
  assert.match(source, /REVOKE swiftpress_file_removal_owner FROM postgres GRANTED BY postgres/)
})
