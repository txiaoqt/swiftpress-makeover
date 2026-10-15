'use server'

import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { submitTransfer, type TransferActionState } from '../../../../lib/inventory/transfer-actions'

export async function branchTransferAction(state: TransferActionState, form: FormData): Promise<TransferActionState> {
  const { supabase } = await requireBranchAdmin()
  return submitTransfer('branch', state, form, async (name, args) => supabase.rpc(name, args))
}
