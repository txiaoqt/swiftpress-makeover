'use server'

import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import { submitTransfer, type TransferActionState } from '../../../../lib/inventory/transfer-actions'

export async function superTransferAction(state: TransferActionState, form: FormData): Promise<TransferActionState> {
  const { supabase } = await requireSuperAdmin()
  return submitTransfer('super', state, form, async (name, args) => supabase.rpc(name, args))
}
