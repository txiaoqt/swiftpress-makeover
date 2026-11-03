// Read-only test preload: pure TS loaders read exact committed HEAD bytes.
// No checkout, source mutation, dependency install or network access.
const fs=require('node:fs'),path=require('node:path'),{execFileSync}=require('node:child_process'),{createHash}=require('node:crypto')
const root=path.resolve(__dirname,'../../..'),original=fs.readFileSync,reads=new Map()
fs.readFileSync=function(file,options){
 const absolute=typeof file==='string'?path.resolve(file):''
 if(absolute.startsWith(root+path.sep)&&!absolute.includes(path.sep+'node_modules'+path.sep)&&absolute.endsWith('.ts')){
  const relative=path.relative(root,absolute).split(path.sep).join('/')
  const body=execFileSync('git',['show','HEAD:'+relative],{cwd:root})
  reads.set(relative,createHash('sha256').update(body).digest('hex'))
  const encoding=typeof options==='string'?options:options?.encoding
  return encoding?body.toString(encoding):body
 }
 return original.apply(this,arguments)
}
process.on('exit',()=>{
 fs.writeFileSync(path.join(root,'supabase/operations/file-retention-package1/merge-manual-app-baseline.json'),JSON.stringify({head:'59791fc8cad3000d087b81c273f60371c7f632fb',source:'git show HEAD exact bytes',files:Object.fromEntries(reads),scope:'Source provenance only; assertion outcomes are recorded separately in the merge handoff'},null,2)+'\n')
})
