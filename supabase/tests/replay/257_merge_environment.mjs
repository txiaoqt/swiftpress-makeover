/** Separate disposable merge verification. Never touches the physical-proof DB. */
import assert from 'node:assert/strict'
import {readFileSync,writeFileSync} from 'node:fs'
import {resolve,isAbsolute,relative} from 'node:path'
import {fileURLToPath} from 'node:url'
import {createHash} from 'node:crypto'
import {spawnSync} from 'node:child_process'
export const db=process.env.SWIFTPRESS_LOCAL_REPLAY_CONTAINER ?? 'swiftpress-retention-merge-p1-db'
assert.ok(['swiftpress-retention-merge-p1-db','swiftpress-consolidated-176-20261103','swiftpress-consolidated-176-20261104','swiftpress-complete-preflight-176-20261104'].includes(db), 'Unapproved local container')
export function docker(args,input){
 const r=spawnSync('docker',args,{input,encoding:'utf8',timeout:120000,maxBuffer:16*1024*1024})
 if(r.error)throw r.error
 assert.equal(r.status,0,r.stderr);return r.stdout.trim()
}
export function sql(input,user='postgres',target='postgres'){
 assert.ok(/^(postgres|consolidated_(payment|cancellation|pre_retention|pre165100|pre165200))(_races(_v[23])?)?$/.test(target), 'Unapproved disposable database')
 return docker(['exec','-i',db,'psql','-U',user,'-d',target,'-X','-qAt','-v','ON_ERROR_STOP=1','-f','-'],input)
}
export function verify(){
 const x=JSON.parse(docker(['inspect','--format','{{json .}}',db]))
 assert.equal(x.Config.Labels['swiftpress.package'],db==='swiftpress-retention-merge-p1-db'?'trusted-file-cleaner-p1-merge':'consolidated-correction-20261103')
 assert.ok(!x.HostConfig.PortBindings || Object.keys(x.HostConfig.PortBindings).length===0)
 assert.equal(x.HostConfig.NetworkMode,'none')
 assert.equal(sql("SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database();"),'SWIFTPRESS_RETENTION_P1_MERGE_DISPOSABLE')
}

/** External results keep excluded evidence immutable. No repository output default. */
export function evidencePath(name) {
 const folder=process.env.SWIFTPRESS_LOCAL_AUDIT_DIR
 assert.ok(folder && isAbsolute(folder), 'Explicit absolute external audit directory required')
 assert.ok(/^[a-z0-9_.-]+$/i.test(name))
 const path=resolve(folder,name),root=fileURLToPath(new URL('../../../',import.meta.url)),rel=relative(root,path)
 assert.ok(rel.startsWith('..') || isAbsolute(rel), 'Evidence must remain outside integration worktree')
 return path
}
export function writeEvidence(name,value){writeFileSync(evidencePath(name),JSON.stringify(value,null,2)+'\n')}
export function concurrencyFixture(kind){
 assert.ok(['payment','cancellation'].includes(kind))
 const database='consolidated_'+kind
 const localSql=(input,user='postgres',target=database)=>sql(input,user,target)
 return {container:db,database,sql:localSql,verify(){
  verify()
  assert.equal(localSql("SELECT shobj_description(oid,'pg_database') FROM pg_database WHERE datname=current_database();"),kind==='payment'?'SWIFTPRESS_RETENTION_PAYMENT_LOCK_CORRECTION_DISPOSABLE':'SWIFTPRESS_CANCELLATION_DISPOSABLE')
  assert.equal(localSql('SELECT NOT maintenance_enabled AND NOT deletion_enabled FROM swiftpress_file_retention.control;'),'t')
 }}
}
export const releaseMigrations=[
 "20261201160000_trusted_file_retention.sql",
 "20261201161000_manual_absolute_deadline_authority.sql",
 "20261201162000_backend_performance_reliability.sql",
 "20261201163000_retention_registered_payment_parent_lock.sql",
 "20261201164000_retention_registered_creation_deadline_compatibility.sql",
 "20261201165000_retention_cancellation_logical_closure.sql",
 "20261201165100_retention_cancellation_worker_retirement.sql",
 "20261201165200_retention_legacy_removal_quarantine.sql"
]
const historicalPins={
 "mr09-drafts/release/mr09-release-manifest.v1.json": "d49e92d685bf3ca174fe5b7e0ff63935b554b80e9d14d1e8a82cdcfa68deb5d6",
 "mr09-drafts/release/review-revisions/mr09-release-package.v4.candidate.json": "e0cd3806553f227eedc83df4d2e1919c4ca51f66bf0c94b58b7f7dc2540a9746",
 "mr09-drafts/release/mr09-release-package.v3.json": "56a09dec2d8d7c9cbbcc7307b2e993d900cad7519bfbbe2dcbe63c4fd2b25356",
 "supabase/operations/file-retention-package1/merge-replay-result.json": "4c3497f36bc0f334dd434e6938e672842954d8d6a53c6748cb66a1883d0f2105"
}
const root=new URL('../../../',import.meta.url)
const sha=bytes=>createHash('sha256').update(bytes).digest('hex')
export function historicalRead(path){
 const folder=process.env.SWIFTPRESS_HISTORICAL_EVIDENCE_ROOT
 assert.ok(folder && isAbsolute(folder),'Explicit external historical evidence root required')
 assert.ok(!path.includes('..') && !isAbsolute(path))
 const bytes=readFileSync(resolve(folder,path))
 if(historicalPins[path])assert.equal(sha(bytes),historicalPins[path],'Historical evidence anchor: '+path)
 return bytes
}
export function replayPlan(phase='baseline'){
 assert.ok(['baseline','release'].includes(phase))
 const old=JSON.parse(historicalRead('mr09-drafts/release/mr09-release-manifest.v1.json'))
 const candidate=JSON.parse(historicalRead('mr09-drafts/release/review-revisions/mr09-release-package.v4.candidate.json'))
 assert.equal(candidate.status,'LOCAL_VERIFICATION_CANDIDATE_REQUIRES_HUMAN_REVIEW')
 const sealed=JSON.parse(historicalRead('supabase/operations/file-retention-package1/merge-replay-result.json')).completed
 assert.equal(sealed.length,281)
 const canonical=old.canonical_dependency_order.map(r=>({path:r.path,sha256:r.source_sha256}))
 const forward=candidate.mr09_forward_order.map(r=>({path:r.artifact,sha256:r.sha256}))
 const expected=[...canonical,...forward]
 for(const [i,p] of expected.entries())assert.equal(p.path,sealed[i].path,'Historical dependency order')
 const baseline=sealed.map((p,i)=>{
  assert.ok(!releaseMigrations.includes(p.path.split('/').at(-1)), 'Release migration in baseline')
  const expectedHash=expected[i]?.sha256 ?? p.sha256
  let bytes=p.path.startsWith('mr09-drafts/')?historicalRead(p.path):readFileSync(new URL(p.path,root))
  if(sha(bytes)!==expectedHash)bytes=Buffer.from(bytes.toString('utf8').replaceAll('\r\n','\n'))
  assert.equal(sha(bytes),expectedHash,p.path)
  return {path:p.path,sha256:sha(bytes),bytes}
 })
 assert.ok(baseline.at(-1).path.includes('20261201152000_'))
 return phase==='baseline'?baseline:releaseMigrations.map(name=>{const path='supabase/migrations/'+name,bytes=readFileSync(new URL(path,root));return {path,bytes,sha256:sha(bytes)}})
}
