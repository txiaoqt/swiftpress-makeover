'use server'

import { redirect } from 'next/navigation'
import { readGuestCredentials } from '../../../../../../lib/auth/guest-session'
import { parseBookBindingCostPreview } from '../../../../../../lib/order/registered-customer-book-binding-cost'
import { parseBwCostPreview } from '../../../../../../lib/order/registered-customer-bw-print'
import { parseColoredCostPreview } from '../../../../../../lib/order/registered-customer-colored-print'
import { parsePhotoCostPreview } from '../../../../../../lib/order/registered-customer-photo-print'
import { createAdminClient } from '../../../../../../lib/supabase/admin'

export type GuestProceedState={status:'idle'|'error'|'success';message:string}
export type GuestServiceCode='book_binding'|'bw_print'|'colored_print'|'photo_print'
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export async function proceedGuestSubmission(submissionId:string,serviceCode:GuestServiceCode,state:GuestProceedState):Promise<GuestProceedState>{
  void state
  if(!uuid.test(submissionId))return{status:'error',message:'This Guest order is unavailable.'}
  const credentials=await readGuestCredentials();if(!credentials)redirect('/guest/session-ended')
  const admin=createAdminClient()
  const rpc=serviceCode==='bw_print'?'proceed_guest_bw_print_submission':serviceCode==='colored_print'?'proceed_guest_colored_print_submission':serviceCode==='photo_print'?'proceed_guest_photo_print_submission':'proceed_guest_book_binding_submission'
  const{data,error}=await admin.rpc(rpc,{p_session_id:credentials.sessionId,p_access_token:credentials.token,p_submission_id:submissionId})
  if(error?.code==='28000')redirect('/guest/session-ended')
  if(error?.message.includes('no printable content'))return{status:'error',message:'No printable content was detected in the uploaded document.'}
  const preview=error?null:serviceCode==='bw_print'?parseBwCostPreview(data):serviceCode==='colored_print'?parseColoredCostPreview(data):serviceCode==='photo_print'?parsePhotoCostPreview(data):parseBookBindingCostPreview(data)
  if(!preview||preview.submission_id!==submissionId||preview.status!=='payment_pending'||!preview.is_locked)return{status:'error',message:'Your order could not be locked. Refresh and try again.'}
  redirect(`/guest/order/draft/${submissionId}/payment`)
}
