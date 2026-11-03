/** Disposable canonical reconstruction, not a hosted migration runner.
 * Executes committed historical bytes in the repository's recorded dependency
 * order, then current MR09 release artifacts, then the later root tail.
 * Records only genuinely executed files in this fresh local migration ledger.
 * Never repairs shared or hosted history. Each file retains its
 * own transaction boundaries. Stops on the first SQL error; never edits SQL.
 */
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync, existsSync } from 'node:fs'
import { spawnSync } from 'node:child_process'
import { verify, sql, db } from './256_local_environment.mjs'
import {replayPlan,evidencePath} from './257_merge_environment.mjs'
// This pre-retention consumer uses the source-aligned v4 predecessor only.
// All eight release migrations are deliberately excluded; never scan the root tail.
const plan=replayPlan('baseline')
verify()
assert.equal(sql("SELECT to_regnamespace('swiftpress_file_retention') IS NULL;"),'t',
 'This fixture has entered physical qualification; preserve it instead of resuming canonical installation')
const evidence=evidencePath('canonical-replay-result.json')
const resume=process.argv[2]==='--resume'
assert.ok(process.argv.length===2 || resume && process.argv.length===3)
let result={container:db,database:'postgres',method:'anchored-v4-281-pre-retention-only',
 fullHistoryReplay:false,completed:[],failure:null}
if(resume){
 assert.ok(existsSync(evidence),'Missing prior local replay evidence')
 result=JSON.parse(readFileSync(evidence,'utf8'))
 for(const [i,r]of result.completed.entries())assert.equal(r.sha256,plan[i].sha256,'Changed checkpoint')
}else{
 assert.equal(sql("SELECT count(*) FROM pg_tables WHERE schemaname='public';"),'0','Requires a fresh platform-only database')
 assert.ok(!existsSync(evidence),'Refusing to overwrite replay evidence; use a reviewed resume')
}
sql(`CREATE SCHEMA IF NOT EXISTS supabase_migrations;
 CREATE TABLE IF NOT EXISTS supabase_migrations.schema_migrations(version text PRIMARY KEY,statements text[],name text);`)
const quote = value => "'"+value.replaceAll("'","''")+"'"
function record(p){
 const filename=p.path.split('/').at(-1),version=filename.split('_')[0],body=p.bytes.toString('utf8')
 assert.equal(sql(`SELECT coalesce((SELECT statements[1]=${quote(body)} FROM supabase_migrations.schema_migrations WHERE version=${quote(version)}),true);`),'t','Local history differs from executed source')
 sql(`INSERT INTO supabase_migrations.schema_migrations(version,statements,name) VALUES(${quote(version)},ARRAY[${quote(body)}],${quote(filename)}) ON CONFLICT(version) DO NOTHING;`)
}
// Earlier successful files predate discovery of the missing CLI ledger setup.
// Their exact hashes are checked above; never record the failed migration.
const recorded=new Set(sql('SELECT version FROM supabase_migrations.schema_migrations;').split('\n'))
for(let i=0;i<result.completed.length;i++)if(!recorded.has(plan[i].path.split('/').at(-1).split('_')[0]))record(plan[i])
for(let i=result.completed.length;i<plan.length;i++){
 const p=plan[i]
 if(p.expected && p.sha256!==p.expected){
  result.failure={index:i+1,path:p.path,reason:'SEALED_SOURCE_HASH_MISMATCH',expected:p.expected,actual:p.sha256}
  writeFileSync(evidence,JSON.stringify(result,null,2)+'\n')
  console.error(JSON.stringify(result.failure));process.exitCode=1;break
 }
 const r=spawnSync('docker',['exec','-i',db,'psql','-U','postgres','-d','postgres','-X','-qAt','-v','ON_ERROR_STOP=1','-f','-'],
  {input:p.bytes,encoding:'utf8',timeout:120000,maxBuffer:8*1024*1024})
 if(r.error || r.status!==0){
  result.failure={index:i+1,path:p.path,sha256:p.sha256,exitCode:r.status,error:r.error?.message??r.stderr}
  writeFileSync(evidence,JSON.stringify(result,null,2)+'\n')
  console.error(JSON.stringify(result.failure));process.exitCode=1;break
 }
 record(p)
 result.completed.push({index:i+1,path:p.path,sha256:p.sha256})
 result.failure=null
 result.fullHistoryReplay=i===plan.length-1
 writeFileSync(evidence,JSON.stringify(result,null,2)+'\n')
 if((i+1)%20===0 || i===plan.length-1)console.log(`Committed ${i+1}/${plan.length}: ${p.path}`)
}
