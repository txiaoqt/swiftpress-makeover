import { randomUUID } from 'node:crypto'

import { InventoryAdministration } from '../../../components/super-admin/inventory-administration'
import { getInventoryAdministration } from '../../../lib/super-admin/inventory-administration'

type Search = { branch?: string | string[]; page?: string | string[] }

export default async function InventoryPage({ searchParams }: { searchParams: Promise<Search> }) {
  const query = await searchParams
  if (Array.isArray(query.branch)) throw new Error('Invalid branch selection.')
  const branchId = typeof query.branch === 'string' && query.branch ? query.branch : null
  const requestedPage = typeof query.page === 'string' && /^\d+$/.test(query.page) ? Number(query.page) : 1
  const page = Number.isSafeInteger(requestedPage) && requestedPage > 0 && requestedPage <= 2147483647 ? requestedPage : 1
  const workspace = await getInventoryAdministration(branchId, page)
  const requestKeys = Object.fromEntries(workspace.inventory.items.map(item => [item.inventory_item_id,
    { restock: randomUUID(), adjustment: randomUUID() }]))
  return <InventoryAdministration workspace={workspace} requestKeys={requestKeys} />
}
