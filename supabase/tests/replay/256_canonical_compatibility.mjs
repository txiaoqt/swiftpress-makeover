/** Unchanged focused tests against the genuinely replayed canonical prefix.
 * No fixture, assertion, production role or policy changes.
 */
import assert from 'node:assert/strict'
import { readFileSync,writeFileSync } from 'node:fs'
import { verify,sql } from './256_local_environment.mjs'
verify()
const files={239:'239_managed_receipt_versions_and_reconciliation_readiness.test.sql',243:'243_exclusive_legacy_writer_boundary.test.sql'}
const selected=process.argv[2],delta=process.argv[3]==='--retention'
assert.ok(Object.hasOwn(files,selected) && process.argv.length<5)
assert.ok(!process.argv[3] || delta)
const snapshot=()=>sql(`SELECT jsonb_build_object('orders',(SELECT count(*) FROM public.orders),'profiles',(SELECT count(*) FROM public.profiles),
 'submissions',(SELECT count(*) FROM public.order_submissions),'storage',(SELECT count(*) FROM storage.objects),
 'retention',to_regnamespace('swiftpress_file_retention') IS NOT NULL,
 'memberships',(SELECT md5(jsonb_agg(to_jsonb(m) ORDER BY roleid,member,grantor)::text) FROM pg_auth_members m));`)
const before=snapshot(),state=JSON.parse(before)
for(const k of ['orders','profiles','submissions'])assert.equal(state[k],0)
assert.equal(state.retention,false)
let source=readFileSync(new URL('../database/'+files[selected],import.meta.url),'utf8')
const strip=(s,end)=>s.replace(/^BEGIN;\s*$/m,'').replace(new RegExp(`^${end};\\s*$`,'m'),'')
const migration=delta?strip(readFileSync(new URL('../../migrations/20261201160000_trusted_file_retention.sql',import.meta.url),'utf8'),'COMMIT'):''
let output
try{output=sql(`BEGIN; SET LOCAL swiftpress.cp03a_isolated_tests='on'; ${migration}\n${strip(source,'ROLLBACK')}\nROLLBACK;`)}
finally{assert.equal(snapshot(),before,'Fixture or membership rollback failed')}
const tap=output.split(/\r?\n/).filter(s=>/^(ok \d+|not ok|#|1\.\.)/.test(s))
console.log(tap.join('\n'))
const passed=tap.filter(s=>s.startsWith('ok ')).length,failed=tap.filter(s=>s.startsWith('not ok')).length
const result={selected,retentionDelta:delta,passed,failed,rollbackVerified:true,fixtureAdaptation:null}
writeFileSync(new URL(`../../operations/file-retention-package1/canonical-test-${selected}-${delta?'retention':'baseline'}.json`,import.meta.url),JSON.stringify(result,null,2)+'\n')
assert.ok(tap.includes(`1..${passed+failed}`),'Incomplete TAP')
assert.equal(failed,0,'Focused assertions failed')
