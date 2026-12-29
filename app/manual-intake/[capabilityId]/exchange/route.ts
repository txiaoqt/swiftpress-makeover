import { PortalResponse } from '@/web/edge/runtime.mjs'
import { manualPortalCookie,manualPortalHeaders,manualPortalScope,readManualPortalBody } from '../../../../lib/staff/manual-portal'

export async function POST(request:Request,{params}:{params:Promise<{capabilityId:string}>}) {
  const {capabilityId}=await params
  try {
    const body=await readManualPortalBody(request)
    if(Object.keys(body).join(',')!=='token'||typeof body.token!=='string')throw new Error('Invalid exchange.')
    const scope=await manualPortalScope(capabilityId,body.token)
    const response=PortalResponse.json({ok:true},{headers:manualPortalHeaders})
    response.cookies.set(manualPortalCookie,body.token,{httpOnly:true,secure:true,sameSite:'strict',path:`/manual-intake/${capabilityId}`,expires:new Date(scope.expiresAt)})
    return response
  } catch {return PortalResponse.json({ok:false,message:'Upload access is expired, revoked or unavailable.'},{status:403,headers:manualPortalHeaders})}
}
