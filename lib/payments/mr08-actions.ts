'use server'
import { revalidatePath } from 'next/cache'
import { createClient } from '../supabase/server'
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i
async function run(rpc:string,args:Record<string,unknown>,orderId:string) {
 if (!uuid.test(orderId)) return {ok:false,message:'This order action is unavailable.'}
 const client=await createClient()
 const {error}=await client.rpc(rpc,args)
 if (error) return {ok:false,message:error.code==='PGRST202'||error.code==='42883'
  ? 'This operation is temporarily unavailable.'
  : 'The action could not be completed. Verify authorization, documented approval and resolution of every earlier PayMongo attempt, then refresh.'}
 revalidatePath('/staff/orders/'+orderId);revalidatePath('/orders/'+orderId);revalidatePath('/super-admin')
 return {ok:true,message:'The protected order action was recorded.'}
}
export async function collectCounterBalance(orderId:string,method:'cash'|'gcash_counter',requestId:string) {
 if (!uuid.test(requestId)) return {ok:false,message:'The collection request is invalid.'}
 return run('collect_mr08_counter_balance',{p_order_id:orderId,p_method:method,p_request_id:requestId},orderId)
}
export async function resolveProviderAttempt(orderId:string,paymentId:string,reference:string,confirmed:boolean) {
 if (!uuid.test(paymentId)) return {ok:false,message:'The payment attempt is invalid.'}
 return run('resolve_mr08_paymongo_attempt',{p_payment_id:paymentId,p_resolution_reference:reference,p_all_attempts_noncollectible:confirmed},orderId)
}
export async function closeOrder(orderId:string,reference:string,safeStop:boolean) {
 return run('close_mr08_order',{p_order_id:orderId,p_approval_reference:reference,p_confirm_physical_safe_stop:safeStop},orderId)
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
