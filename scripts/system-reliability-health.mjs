import {pathToFileURL} from 'node:url'
import {inspectReliabilityEnvironment} from './system-reliability-preflight.mjs'

// Read-only runtime qualification: no orders, payments, uploads or broker delivery.
export async function inspectReliabilityRuntime(env, transport=fetch) {
 const configuration=inspectReliabilityEnvironment(env)
 const checks=[]
 for(const [service,urlName,keyName] of [['analyzer','SWIFTPRESS_FILE_ANALYZER_URL','SWIFTPRESS_AFA_SHARED_SECRET'],['validator','SWIFTPRESS_FILE_VALIDATOR_URL','SWIFTPRESS_VALIDATOR_SHARED_SECRET']]){
  if(!env[urlName]||!env[keyName]){checks.push({service,state:'configuration_missing'});continue}
  try{
   const url=new URL('/readyz',env[urlName]);if(url.username||url.password||!['https:','http:'].includes(url.protocol))throw Error('shape')
   const response=await transport(url,{headers:{Authorization:'Bearer '+env[keyName]},redirect:'error',cache:'no-store',signal:AbortSignal.timeout(20000)})
   const data=await response.json().catch(()=>null)
   checks.push({service,state:response.ok&&data?.status==='ready'?'ready':'unavailable',httpStatus:response.status})
  }catch{checks.push({service,state:'unavailable'})}
 }
 if(env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED==='true'){
  try{
   const origin=new URL(env.NEXT_PUBLIC_SITE_URL).origin,url=new URL('/v1/draft-uploads/00000000-0000-4000-8000-000000000000',env.SWIFTPRESS_DRAFT_UPLOAD_ORIGIN)
   const response=await transport(url,{method:'OPTIONS',headers:{Origin:origin,'Access-Control-Request-Method':'PUT','Access-Control-Request-Headers':'authorization,content-type'},redirect:'error',signal:AbortSignal.timeout(10000)})
   const headers=response.headers,allowed=headers.get('access-control-allow-origin')===origin&&headers.get('access-control-allow-methods')?.split(/,\s*/).includes('PUT')
   checks.push({service:'managed_upload_cors',state:response.ok&&allowed?'ready':'unavailable',httpStatus:response.status})
  }catch{checks.push({service:'managed_upload_cors',state:'unavailable'})}
 }
 return{configuration,checks,runtimeChecksPassed:configuration.configurationCheckPassed&&checks.every(c=>c.state==='ready'),scope:'Read-only readiness and CORS checks; not end-to-end, load, payment or physical-device acceptance'}
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){const result=await inspectReliabilityRuntime(process.env);console.log(JSON.stringify(result,null,2));process.exitCode=result.runtimeChecksPassed?0:1}
