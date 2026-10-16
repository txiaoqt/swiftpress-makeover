import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

const root = fileURLToPath(new URL('..', import.meta.url));
const initial = readFileSync(join(root, 'supabase/mr04-packages/corrected-initial/migrations/20261011121001_mr04_interbranch_requests_and_settlement_corrected.sql'), 'utf8');
const correction = readFileSync(join(root, 'supabase/mr04-packages/corrected-initial/migrations/20261011122000_mr04_transfer_security_and_item_lock_correction.sql'), 'utf8');
const functions = [
  ['request_interbranch_stock', '4a1cdfe260f8bb291387031f54974d3e'],
  ['dispatch_interbranch_stock', '279fa0d220753caafae2d9d2585927ef'],
  ['receive_interbranch_stock', '83a6984585260179f1cd1178967c3c36'],
  ['settle_interbranch_stock_exception', '1105c433e28761279abaa132695e992f'],
];

const normalizedHash = (body) => createHash('md5').update(body.replace(/\r\n/g, '\n')).digest('hex');

test('corrected MR-04 guards retain all four expected hashes and normalize both comparisons', () => {
  const guard = "md5(replace(p.prosrc,E'\\r\\n',E'\\n'))";
  assert.equal(correction.split(guard).length - 1, 2);
  const signatureArrays = [...correction.matchAll(/v_sigs text\[\]:=ARRAY\[([^\]]+)\]/g)].map((match) => match[1]);
  const hashArrays = [...correction.matchAll(/v_newbody text\[\]:=ARRAY\[([^\]]+)\]/g)].map((match) => match[1]);
  assert.equal(signatureArrays.length, 2);
  assert.equal(hashArrays.length, 2);
  for (const [name, hash] of functions) {
    for (const signatures of signatureArrays) assert.match(signatures, new RegExp(`public\\.${name}\\(`));
    for (const hashes of hashArrays) assert.ok(hashes.includes(`'${hash}'`));
  }
});

test('each committed protected function accepts LF and equivalent CRLF, but rejects a changed body', () => {
  for (const [name, expected] of functions) {
    const pattern = new RegExp(`CREATE FUNCTION public\\.${name}\\b[\\s\\S]*? AS \\$f\\$([\\s\\S]*?)\\$f\\$;`);
    const match = initial.match(pattern);
    assert.ok(match, `${name} body exists in the corrected initial migration`);
    const lf = match[1].replace(/\r\n/g, '\n');
    assert.equal(normalizedHash(lf), expected, `${name} LF body`);
    assert.equal(normalizedHash(lf.replace(/\n/g, '\r\n')), expected, `${name} CRLF body`);
    assert.match(lf, /\bBEGIN\b/);
    const altered = lf.replace(/\bBEGIN\b/, "BEGIN\n RAISE EXCEPTION 'altered';");
    assert.notEqual(normalizedHash(altered), expected, `${name} altered body`);
  }
});
