import 'server-only'
import type { SupabaseClient } from '@supabase/supabase-js'
import { isMissingFinancialContract, parseFinancialState } from './mr08-financial-state'
export async function readFinancialState(client: SupabaseClient, id: string, by: 'submission'|'order' = 'submission') {
 const {data,error} = await client.rpc(by === 'order' ? 'get_mr08_order_financial_state' : 'get_mr08_payment_state',
  by === 'order' ? {p_order_id:id} : {p_submission_id:id})
 if (isMissingFinancialContract(error)) return null
 if (error) throw new Error('SwiftPress financial information is unavailable. Please refresh or contact the branch.')
 const state = parseFinancialState(data)
 if (!state) throw new Error('SwiftPress received inconsistent financial information.')
 return state
}
