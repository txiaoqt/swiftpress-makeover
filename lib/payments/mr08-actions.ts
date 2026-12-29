'use server'
import { revalidatePath } from '@/web/invalidation'
import { createClient } from '../supabase/server'
import { readFinancialState } from './mr08-financial-reader'
import { parseFinancialState } from './mr08-financial-state'
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
async function run(rpc:string,args:Record<string,unknown>,orderId:string) {
 if (!uuid.test(orderId)) return {ok:false,message:'This order action is unavailable.'}
 const client=await createClient()
 const {error}=await client.rpc(rpc,args)
 if (error) return {ok:false,message:error.code==='PGRST202'||error.code==='42883'
  ? 'This operation is temporarily unavailable.'
  : error.code==='PT409' ? 'The order changed or its cancellation evidence conflicts. Refresh the order before trying again.' : 'The action could not be completed. Please check the order before trying again.'}
 revalidatePath('/staff/orders/'+orderId);revalidatePath('/staff/orders');revalidatePath('/staff/reports');revalidatePath('/orders/'+orderId);revalidatePath('/orders');revalidatePath('/super-admin')
 return {ok:true,message:'The protected order action was recorded.'}
}
export async function collectCounterBalance(orderId:string,method:'cash'|'gcash_counter',requestId:string) {
 const unavailable={ok:false,state:null,message:'Payment was not recorded. Please check the order before trying again.'}
 if (!uuid.test(orderId) || !uuid.test(requestId) || !['cash','gcash_counter'].includes(method)) return unavailable
 try {
  const client=await createClient()
  const {data:{user},error:authError}=await client.auth.getUser()
  if(authError || !user) return unavailable
  const {data,error}=await client.rpc('collect_mr08_counter_balance',{p_order_id:orderId,p_method:method,p_request_id:requestId})
  if(error) {
   // A stale browser may lose to an online receipt or another counter request.
   const current=await readFinancialState(client,orderId,'order')
   if(current?.order_id===orderId && current.settled) {
    revalidatePath('/staff/orders/'+orderId);revalidatePath('/orders/'+orderId);revalidatePath('/super-admin')
    return {ok:false,state:current,message:'This balance has already been paid.'}
   }
   return unavailable
  }
  const state=parseFinancialState(data)
  if(!state || state.order_id!==orderId || !state.settled) return {...unavailable,message:'Payment could not be verified. Please check the order before trying again.'}
  revalidatePath('/staff/orders/'+orderId);revalidatePath('/orders/'+orderId);revalidatePath('/super-admin')
  return {ok:true,state,message:'Payment recorded successfully.'}
 } catch { return {...unavailable,message:'Payment could not be verified. Please check the order before trying again.'} }
}
export async function resolveProviderAttempt(orderId:string,paymentId:string,reference:string,confirmed:boolean) {
 if (!uuid.test(paymentId)) return {ok:false,message:'The payment attempt is invalid.'}
 return run('resolve_mr08_paymongo_attempt',{p_payment_id:paymentId,p_resolution_reference:reference,p_all_attempts_noncollectible:confirmed},orderId)
}
export async function closeOrder(orderId:string,reason:string,safeStop:boolean) {
 if(typeof reason !== 'string' || reason.trim().length<1 || reason.trim().length>500 || typeof safeStop !== 'boolean') return {ok:false,message:'Enter a cancellation reason of up to 500 characters.'}
 return run('close_mr08_order_with_reason',{p_order_id:orderId,p_reason:reason.trim(),p_confirm_physical_safe_stop:safeStop},orderId)
}
export async function refreshOrderSettlement(orderId:string) {
 if (!uuid.test(orderId)) return {ok:false as const,state:null,message:'This order is unavailable.'}
 try {
  const client=await createClient()
  const {data:{user},error}=await client.auth.getUser()
  if(error || !user) return {ok:false as const,state:null,message:'Sign in again to check settlement.'}
  const state=await readFinancialState(client,orderId,'order')
  if(!state || state.order_id!==orderId) return {ok:false as const,state:null,message:'Settlement information is temporarily unavailable.'}
  revalidatePath('/orders/'+orderId);revalidatePath('/staff/orders/'+orderId)
  return {ok:true as const,state,message:''}
 } catch { return {ok:false as const,state:null,message:'Settlement could not be verified. Please try again.'} }
}

export async function readSuperAdminOrderFinancialState(reference:string) {
 const {requireSuperAdmin}=await import('../auth/super-admin')
 const {parseFinancialState,isMissingFinancialContract}=await import('./mr08-financial-state')
 const {supabase}=await requireSuperAdmin()
 if (!reference.trim() || reference.length>100) return {state:null,message:'Enter the original order reference.'}
 const {data,error}=await supabase.rpc('get_mr08_super_admin_order_financial_state',{p_order_reference:reference})
 if (isMissingFinancialContract(error)) return {state:null,message:'Order financial monitoring is temporarily unavailable.'}
 const state=error?null:parseFinancialState(data)
 return state?{state,message:''}:{state:null,message:'The order financial state could not be verified.'}
}
