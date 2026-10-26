import { cookies } from 'next/headers'
import { NextResponse } from 'next/server'
import { manualPortalCookie,manualPortalHeaders,manualPortalOperation,readManualPortalBody } from '../../../../lib/staff/manual-portal'

export async function POST(request:Request,{params}:{params:Promise<{capabilityId:string}>}) {
  try {
    const {capabilityId}=await params
    const body=await readManualPortalBody(request)
    const token=(await cookies()).get(manualPortalCookie)?.value
    if(!token)throw new Error('Upload access unavailable.')
    return NextResponse.json({ok:true,value:await manualPortalOperation(capabilityId,token,body)},{headers:manualPortalHeaders})
  } catch {return NextResponse.json({ok:false,message:'Upload operation could not be confirmed. Reconcile the upload or ask staff for renewed access.'},{status:403,headers:manualPortalHeaders})}
}
