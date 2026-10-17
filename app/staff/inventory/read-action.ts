'use server'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { parseBranchInventory } from '../../../lib/staff/branch-inventory-read'

export async function readBranchInventory() {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_inventory')
  if (error) throw new Error('SwiftPress could not load assigned-branch inventory.')
  return parseBranchInventory(data)
}
