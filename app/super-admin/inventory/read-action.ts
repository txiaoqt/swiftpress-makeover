'use server'

import { getInventoryAdministration } from '../../../lib/super-admin/inventory-administration'

export async function readSuperInventory(branchId: string | null, page: number) {
  return getInventoryAdministration(branchId, page)
}
