import {execFileSync,spawnSync} from 'node:child_process'
import {mkdirSync,openSync,closeSync,readFileSync,writeFileSync} from 'node:fs'
const files=[...new Set(execFileSync('git',['ls-files','--cached','--others','--exclude-standard','-z'],{encoding:'utf8'}).split('\0').filter(p=>/\.test\.(mjs|cjs|ts)$/.test(p)))].sort()
const integration='lib/files/abandoned-draft-eventual-retry.test.mjs'
const unitOnly=process.argv.includes('--unit-only'),deferred=unitOnly?[integration]:[]
const selected=files.filter(p=>!deferred.includes(p))
mkdirSync('qa-local-evidence/system-reliability-correction',{recursive:true})
const file='qa-local-evidence/system-reliability-correction/current-regressions.tap',fd=openSync(file,'w')
const result=spawnSync(process.execPath,['--test','--test-reporter=tap','--test-concurrency=2',...selected],{stdio:['ignore',fd,fd],windowsHide:true})
closeSync(fd)
const tap=readFileSync(file,'utf8'),summary={scope:unitOnly?'Complete Node unit inventory; guarded database integration reported separately':'Complete Node inventory including explicit disposable database integration',files:selected.length,deferredIntegrationFiles:deferred,exit:result.status,summary:tap.split('\n').filter(l=>/^# (tests|pass|fail|skipped|cancelled)/.test(l)),failures:tap.split('\n').filter(l=>/^\s*not ok/.test(l)).map(l=>l.slice(0,250))}
if(result.status!==0){
 const lines=tap.split('\n')
 summary.failureDetails=lines.flatMap((line,i)=>/^\s*not ok/.test(line)?[lines.slice(i,i+40).join('\n')]:[])
}
writeFileSync('qa-local-evidence/system-reliability-correction/current-regressions.json',JSON.stringify(summary,null,2)+'\n')
console.log(JSON.stringify(summary,null,2));process.exitCode=result.status??1
