/** Supplies only the missing provider Realtime schema to the fresh local DB.
 * No public/application schema or rows are copied. App-specific schema blocks
 * are excluded; canonical migrations must install their own policies/grants.
 */
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { writeFileSync } from 'node:fs'
import { docker,verify,sql } from './256_local_environment.mjs'
verify()
assert.equal(sql("SELECT count(*) FROM pg_tables WHERE schemaname='realtime';"),'0')
const source='supabase_db_swiftpress-pr19-schema-qa-20261101'
const raw=docker(['exec',source,'pg_dump','-U','supabase_admin','-d','postgres','--schema-only','--schema=realtime',
 '--no-publications','--no-subscriptions'])
const blocks=raw.split(/(?=--\n-- Name:)/)
const skipped=blocks.filter(b=>b.includes('swiftpress'))
let provider=blocks.filter(b=>!b.includes('swiftpress')).join('')
provider=provider.replace('CREATE SCHEMA realtime;','-- Initial image already supplied empty realtime schema.')
sql("DO $p$ BEGIN IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='supabase_realtime_admin') THEN CREATE ROLE supabase_realtime_admin NOLOGIN; END IF; END $p$;",'supabase_admin')
sql(provider,'supabase_admin')
const evidence={source,scope:'Realtime provider schema only; no data and no SwiftPress schema blocks',
 sha256:createHash('sha256').update(provider).digest('hex'),applicationBlocksExcluded:skipped.length}
writeFileSync(new URL('../../operations/file-retention-package1/realtime-platform-result.json',import.meta.url),JSON.stringify(evidence,null,2)+'\n')
console.log(evidence)
