import 'server-only'
import type { SupabaseClient } from '@supabase/supabase-js'
import { isMissingFinancialContract, parseFinancialState } from './mr08-financial-state'
import { reportRpcFailure } from '../backend/rpc-failure'
export async function readFinancialState(client: SupabaseClient, id: string, by: 'submission'|'order' = 'submission') {
 const operation = by === 'order' ? 'get_mr08_order_financial_state' : 'get_mr08_payment_state'
 let result
 try {
  result = await client.rpc(operation, by === 'order' ? {p_order_id:id} : {p_submission_id:id})
 } catch (error) {
  reportRpcFailure(operation,error)
  throw new Error('SwiftPress financial information is unavailable. Refresh to check the current payment state before trying again, or contact the branch.')
 }
 const {data,error} = result
 if (isMissingFinancialContract(error)) return null
 if (error) {
  reportRpcFailure(operation,error)
  throw new Error('SwiftPress financial information is unavailable. Refresh to check the current payment state before trying again, or contact the branch.')
 }
 const state = parseFinancialState(data)
 if (!state) {
  console.error('SwiftPress protected read failed', {operation,category:'invalid_response_contract'})
  throw new Error('SwiftPress received inconsistent financial information. Refresh or contact the branch before continuing.')
 }
 return state
}
