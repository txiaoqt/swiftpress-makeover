/** Display only. PostgreSQL remains the credential/expiry authority. */
export type ManualUploadLink = { capabilityId:string; token:string; expiresAt:string; databaseNow:string }
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
export function manualUploadLinkDisplay(value:ManualUploadLink,origin:string,elapsedMs:number) {
  if(!uuid.test(value.capabilityId)||!/^[0-9a-f]{64}$/.test(value.token)||!Number.isFinite(elapsedMs)||elapsedMs<0)throw new Error('Invalid upload link contract.')
  const base=new URL(origin)
  if(base.origin!==origin||(base.protocol!=='https:'&&!['localhost','127.0.0.1','[::1]'].includes(base.hostname)))throw new Error('Secure upload portal origin required.')
  const lifetime=Date.parse(value.expiresAt)-Date.parse(value.databaseNow)
  if(!Number.isFinite(lifetime)||lifetime>15*60_000)throw new Error('Invalid upload expiry contract.')
  // Subtract the entire request duration conservatively, including time spent
  // before the DB timestamp. Browser clock changes cannot extend this display.
  const remainingMs=lifetime-elapsedMs
  if(remainingMs<=0)return null
  return {url:`${origin}/manual-intake/${value.capabilityId}#${value.token}`,expires:value.expiresAt,remainingMs}
}
