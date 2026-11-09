'use server'

import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { submitTransfer, type TransferActionState } from '../../../../lib/inventory/transfer-actions'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export async function readBranchTransfers() {
  const { supabase } = await requireBranchAdmin()
  const [list, requestCatalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'), supabase.rpc('get_interbranch_stock_request_catalog'),
  ])
  const catalog = requestCatalog.error && ['PGRST202', '42883'].includes(requestCatalog.error.code)
    ? await supabase.rpc('get_interbranch_stock_catalog') : requestCatalog
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  return { transfers: parseTransfers(list.data), catalog: parseTransferCatalog(catalog.data) }
}

export async function branchTransferAction(state: TransferActionState, form: FormData): Promise<TransferActionState> {
  const { supabase } = await requireBranchAdmin()
  return submitTransfer('branch', state, form, async (name, args) => supabase.rpc(name, args))
}
