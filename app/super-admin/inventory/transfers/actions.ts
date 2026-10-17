'use server'

import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import { submitTransfer, type TransferActionState } from '../../../../lib/inventory/transfer-actions'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export async function readSuperTransfers() {
  const { supabase } = await requireSuperAdmin()
  const [list, catalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'), supabase.rpc('get_interbranch_stock_catalog'),
  ])
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  return { transfers: parseTransfers(list.data), catalog: parseTransferCatalog(catalog.data) }
}

export async function superTransferAction(state: TransferActionState, form: FormData): Promise<TransferActionState> {
  const { supabase } = await requireSuperAdmin()
  return submitTransfer('super', state, form, async (name, args) => supabase.rpc(name, args))
}
