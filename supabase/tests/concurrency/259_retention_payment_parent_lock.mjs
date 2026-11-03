/** Permanent local-only concurrency regression. No provider calls or hosted target. */
import assert from 'node:assert/strict'
import {spawn} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {concurrencyFixture,writeEvidence} from '../replay/257_merge_environment.mjs';const {sql,verify,container,database}=concurrencyFixture('payment')
verify()
const target=database+'_races_v2'
const exists=sql(`SELECT EXISTS(SELECT 1 FROM pg_database WHERE datname='${target}');`)==='t'
if(!exists)sql(`CREATE DATABASE ${target} OWNER postgres TEMPLATE ${database};`)
const query=q=>sql(q,'postgres',target)
if(exists)assert.equal(query("SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database();"),'SWIFTPRESS_RETENTION_PAYMENT_LOCK_RACES_DISPOSABLE')
else query(`COMMENT ON DATABASE ${target} IS 'SWIFTPRESS_RETENTION_PAYMENT_LOCK_RACES_DISPOSABLE';`)
const test=readFileSync('supabase/tests/database/258_backend_performance_reliability.test.sql','utf8')
const fixture=test.slice(test.indexOf('-- Current active'),test.indexOf('CREATE TEMP TABLE backend258_claims'))
if(!exists)query(`BEGIN; ${fixture}
INSERT INTO public.order_submissions(id,branch_id,customer_id,service_code,order_type,status,paper_size,quantity,total_pages,
subtotal_amount,total_amount,calculation_snapshot,configuration_locked_at,created_at)
SELECT ('00000000-0000-4000-8000-00000025930'||n)::uuid,branch,'00000000-0000-4000-8000-000000258010','book_binding','registered','payment_pending','a4',10,20,1000.01,1000.01,
'{"locked_total_amount":"1000.01","copies":10,"locked_at":"2026-10-12T01:00:00Z"}',now()-interval '26 hours',
CASE WHEN n=1 THEN now() ELSE now()-interval '25 hours' END FROM backend258_branch CROSS JOIN generate_series(1,2)n;
COMMIT;`)
assert.equal(query("SELECT count(*) FROM public.payments WHERE submission_id IN ('00000000-0000-4000-8000-000000259301','00000000-0000-4000-8000-000000259302');"),'0','fresh synthetic payment fixture required')
function session(input,callback,open=false) {
 const p=spawn('docker',['exec','-i',container,'psql','-U','supabase_admin','-d',target,'-X','-qAt','-v','ON_ERROR_STOP=1','-f','-'])
 let out='',err=''
 const done=new Promise((resolve,reject)=>{p.stdout.on('data',s=>{out+=s;callback?.(out)});p.stderr.on('data',s=>{err+=s});p.on('error',reject);p.on('exit',c=>c===0?resolve(out):reject(Error(err)))})
 if(open)p.stdin.write(input);else p.stdin.end(input)
 done.finish=()=>p.stdin.end('COMMIT;\n');return done
}
const ownerSetup=`CREATE TEMP TABLE init(n int);
DO $g$ DECLARE ns name; BEGIN SELECT nspname INTO ns FROM pg_namespace WHERE oid=pg_my_temp_schema();
EXECUTE format('GRANT USAGE,CREATE ON SCHEMA %I TO swiftpress_function_owner',ns);
EXECUTE format('GRANT USAGE ON SCHEMA %I TO service_role',ns); END $g$;
SET LOCAL ROLE swiftpress_function_owner;`
const service=`RESET ROLE; SET request.jwt.claims='{"role":"service_role"}'; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE service_role;`
const customer=`SET request.jwt.claims='{"role":"authenticated","sub":"00000000-0000-4000-8000-000000258010"}'; SET SESSION AUTHORIZATION authenticator; SET LOCAL ROLE authenticated;`
async function holder(id,expire=false) {
 let signal
 const ready=new Promise(resolve=>{signal=resolve})
 const statement=expire?`UPDATE public.order_submissions SET status='expired' WHERE id='${id}' AND created_at+interval '24 hours'<=clock_timestamp() RETURNING id`
 :`SELECT id FROM public.order_submissions WHERE id='${id}' FOR UPDATE`
 const done=session(`BEGIN; ${ownerSetup}
CREATE FUNCTION pg_temp.hold_parent() RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path=pg_catalog AS $f$ ${statement} $f$;
REVOKE ALL ON FUNCTION pg_temp.hold_parent() FROM PUBLIC; GRANT EXECUTE ON FUNCTION pg_temp.hold_parent() TO service_role;
${service} SELECT pg_temp.hold_parent(); SELECT 'PARENT_HELD';\n`,out=>{if(out.includes('PARENT_HELD'))signal()},true)
 await Promise.race([ready,done.then(()=>{throw Error('holder ended without lock')})]);return {done,finish:done.finish}
}
async function payment(id) {
 const out=await session(`BEGIN;
CREATE FUNCTION pg_temp.try_payment() RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN PERFORM public.get_or_create_registered_customer_paymongo_payment('${id}'); RETURN 'success';
EXCEPTION WHEN OTHERS THEN RETURN SQLSTATE; END $f$;
GRANT EXECUTE ON FUNCTION pg_temp.try_payment() TO authenticated;
${customer} SET LOCAL lock_timeout='250ms'; SELECT 'outcome:'||pg_temp.try_payment();
RESET SESSION AUTHORIZATION; COMMIT;`)
 return out.split(/\r?\n/).find(l=>l.startsWith('outcome:')).slice(8)
}
async function guardLock(id) {
 const out=await session(`BEGIN; ${ownerSetup}
CREATE FUNCTION pg_temp.guard_parent() RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN PERFORM 1 FROM public.order_submissions WHERE id='${id}' FOR UPDATE; RETURN 'locked';
EXCEPTION WHEN OTHERS THEN RETURN SQLSTATE; END $f$;
REVOKE ALL ON FUNCTION pg_temp.guard_parent() FROM PUBLIC; GRANT EXECUTE ON FUNCTION pg_temp.guard_parent() TO authenticated;
RESET ROLE; ${customer} SET LOCAL lock_timeout='250ms'; SELECT 'outcome:'||pg_temp.guard_parent(); RESET SESSION AUTHORIZATION; ROLLBACK;`)
 return out.split(/\r?\n/).find(l=>l.startsWith('outcome:')).slice(8)
}
// A definite response confirms one local preparation; no external checkout call.
const young='00000000-0000-4000-8000-000000259301',old='00000000-0000-4000-8000-000000259302'
const blocking=await holder(young)
let blocked
try {blocked=await payment(young)}finally {blocking.finish();await blocking.done}
assert.equal(blocked,'55P03')
assert.equal(query(`SELECT count(*) FROM public.payments WHERE submission_id='${young}';`),'0')
assert.equal(await payment(young),'success')
assert.equal(query(`SELECT count(*) FROM public.payments WHERE submission_id='${young}';`),'1')
const expiring=await holder(old,true)
let expiryBlocked,guardBlocked
try {expiryBlocked=await payment(old);guardBlocked=await guardLock(old)}finally {expiring.finish();await expiring.done}
assert.equal(expiryBlocked,'55000') // Absolute expiry is known before the financial RPC needs its lock.
assert.equal(guardBlocked,'55P03') // The unchanged trigger's parent-lock operation still serializes.
assert.equal(await payment(old),'55000')
assert.equal(query(`SELECT status FROM public.order_submissions WHERE id='${old}';`),'expired')
assert.equal(query(`SELECT count(*) FROM public.payments WHERE submission_id='${old}';`),'0')
// Treat a committed preparation as a lost reply. Recovery issues only a read.
// No financial mutation is replayed to recover its identity or infer settlement.
const recovery=await session(`BEGIN; ${customer}
SELECT 'recovery:'||jsonb_build_object('attempts',jsonb_array_length(public.get_mr08_payment_state('${young}')->'attempts'),
'settled',public.get_mr08_payment_state('${young}')->'settled')::text; RESET SESSION AUTHORIZATION; COMMIT;`)
const state=JSON.parse(recovery.split(/\r?\n/).find(l=>l.startsWith('recovery:')).slice(9))
assert.equal(state.attempts,1);assert.equal(state.settled,false)
assert.equal(query('SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control;'),'t')
const result={paymentBlockedThenPreparedOnce:blocked,expirationRejectedAlreadyDuePayment:expiryBlocked,expirationSerializedParentLock:guardBlocked,afterExpiry:'55000',
expiredPaymentRows:0,ambiguousRecovery:{readOnly:true,attempts:state.attempts,settled:state.settled},controlsDisabled:true,sessionUser:'authenticator'}
writeEvidence('259_retention_payment_parent_lock.json',result)
console.log(result)
