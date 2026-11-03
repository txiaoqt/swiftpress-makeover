/** Provider-only bootstrap into a new empty labelled disposable database.
 * No application schema/data and no resets of shared or earlier proof databases.
 */
import assert from 'node:assert/strict'
import {writeFileSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {docker,sql,verify} from './257_merge_environment.mjs'
verify()
assert.equal(sql("SELECT count(*) FROM pg_tables WHERE schemaname='public';"),'0')
const evidence=[]
let all='BEGIN; DROP SCHEMA auth,storage,realtime CASCADE;\n'
sql("DO $p$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='supabase_realtime_admin') THEN CREATE ROLE supabase_realtime_admin NOLOGIN; END IF; END $p$;",'supabase_admin')
for(const schema of ['auth','storage','realtime']){
 const raw=docker(['exec','swiftpress-retention-canonical-p1-db','pg_dump','-U','supabase_admin','-d','postgres','--schema-only','--schema='+schema,'--no-publications','--no-subscriptions'])
 const application=b=>b.includes('swiftpress') && !b.includes('Type: ACL;') || schema!=='realtime' && b.includes('public.')
  || schema==='storage' && b.includes('Type: POLICY;')
 const blocks=raw.split(/(?=--\n-- Name:)/),skipped=blocks.filter(application)
 // Provider Realtime legitimately mentions public generically; filtering every
 // public reference would remove apply_rls itself. Exclude app-specific blocks.
 const provider=blocks.filter(b=>!application(b)).map(b=>b.includes('Type: ACL;')
  ? b.split('\n').filter(line=>!line.includes('swiftpress')).join('\n'):b).join('')
 all+=provider+'\n'
 evidence.push({schema,excludedApplicationBlocks:skipped.length,sha256:createHash('sha256').update(provider).digest('hex')})
}
sql(all+'\nCOMMIT;','supabase_admin')
// Historical MR05 source installs narrow provider grants as postgres. A raw
// provider dump does not reproduce the hosted installer's grant options.
sql(`GRANT USAGE ON SCHEMA realtime TO postgres WITH GRANT OPTION;
 GRANT INSERT(id,payload,event,topic,private,extension),SELECT ON realtime.messages TO postgres WITH GRANT OPTION;
 GRANT EXECUTE ON FUNCTION realtime.topic() TO postgres WITH GRANT OPTION;`,'supabase_admin')
writeFileSync(new URL('../../operations/file-retention-package1/merge-platform-result.json',import.meta.url),JSON.stringify({source:'owned canonical local provider schemas only',dataCopied:false,applicationSchemaCopied:false,schemas:evidence},null,2)+'\n')
console.log('Fresh provider-only platform initialized.')
