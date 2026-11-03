/** Actual two-session creation/cleanup test; local disposable target only. */
import assert from 'node:assert/strict';import {spawn} from 'node:child_process';import {readFileSync} from 'node:fs';import {concurrencyFixture,writeEvidence} from '../replay/257_merge_environment.mjs';const {sql,verify,container,database}=concurrencyFixture('payment');
verify();const target=database+'_races_v3';
assert.equal(sql(`SELECT EXISTS(SELECT 1 FROM pg_database WHERE datname='${target}');`),'f','fresh race database required');
sql(`CREATE DATABASE ${target} OWNER postgres TEMPLATE ${database};`);
const query=q=>sql(q,'postgres',target);
query(`COMMENT ON DATABASE ${target} IS 'SWIFTPRESS_RETENTION_PAYMENT_LOCK_RACES_DISPOSABLE';`);
const source=readFileSync(new URL('../database/258_backend_performance_reliability.test.sql',import.meta.url),'utf8');
const fixture=source.slice(source.indexOf('-- Current active'),source.indexOf('CREATE TEMP TABLE backend258_claims'));
assert.ok(fixture.startsWith('-- Current active') && fixture.length>100);
query(`BEGIN;${fixture} COMMIT;`);
assert.equal(query("SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database();"),'SWIFTPRESS_RETENTION_PAYMENT_LOCK_RACES_DISPOSABLE');
assert.match(query("SELECT pg_get_expr(polwithcheck,polrelid) FROM pg_policy WHERE polname='order_submissions_protected_owner_insert_registered';"),/isfinite/);
const branch=query("SELECT branch_id FROM public.order_submissions WHERE id='00000000-0000-4000-8000-000000258101';");
const customer=`SET request.jwt.claims='{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}';SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated;`;
let output='',errors='',readyResolve;const ready=new Promise(r=>readyResolve=r);
const child=spawn('docker',['exec','-i',container,'psql','-U','supabase_admin','-d',target,'-X','-qAt','-v','ON_ERROR_STOP=1','-f','-']);
const done=new Promise((resolve,reject)=>{child.stdout.on('data',s=>{output+=s;const match=output.match(/CREATED:([0-9a-f-]{36})/);if(match)readyResolve(match[1]);});child.stderr.on('data',s=>errors+=s);child.on('error',reject);child.on('exit',c=>c===0?resolve():reject(Error(errors)));});
child.stdin.write(`BEGIN;SET LOCAL statement_timeout='10s';${customer} SELECT 'CREATED:'||public.create_registered_customer_submission('${branch}','photo_print');\n`);
const created=await Promise.race([ready,done.then(()=>{throw Error('creation session ended early')})]);
let second;
try{
 assert.equal(query(`SELECT count(*) FROM public.order_submissions WHERE id='${created}';`),'0','uncommitted creation must not be visible');
 const coordinator=query(`BEGIN; SET LOCAL request.jwt.claims='{"role":"service_role"}';SET LOCAL ROLE service_role; SELECT public.coordinate_file_retention(10);ROLLBACK;`);
 assert.match(coordinator,/disabled/);

 // Existing branch serialization may block another creation. This is a definite
 // rolled-back lock-timeout response, never an ambiguous lost mutation response.
 let blocked='';try{sql(`BEGIN;${customer} SET LOCAL lock_timeout='250ms'; SELECT public.create_registered_customer_submission('${branch}','photo_print'); COMMIT;`,'supabase_admin',target)}catch(e){blocked=e.message;}
 assert.match(blocked,/lock timeout/);
}finally{child.stdin.end('COMMIT;\n');await done;}
// New explicit creation after the held transaction ends.
const r=sql(`BEGIN;${customer}SELECT public.create_registered_customer_submission('${branch}','photo_print');RESET SESSION AUTHORIZATION;COMMIT;`,'supabase_admin',target);
second=r.split(/\r?\n/).find(x=>/^[0-9a-f-]{36}$/.test(x));assert.ok(second);assert.notEqual(second,created);
assert.equal(query(`SELECT count(*) FROM public.order_submissions WHERE id IN('${created}','${second}') AND expires_at=created_at+interval '24 hours' AND status='draft';`),'2');
assert.equal(query(`SELECT count(*) FROM public.payments WHERE submission_id IN('${created}','${second}');`),'0');
assert.equal(query('SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control;'),'t');
const result={sessions:2,uncommittedCreationInvisible:true,disabledCleanupConcurrent:true,existingBranchSerializationVerified:true,distinctExplicitCreations:2,canonicalDeadlines:2,paymentRows:0,cleanupControlsDisabled:true};writeEvidence('260_retention_creation_cleanup.json',result);console.log(result);
