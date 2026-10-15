import { randomUUID } from 'node:crypto'

import { InventoryTransferWorkspace } from '../../../../components/inventory-transfer-workspace'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export default async function BranchInventoryTransfersPage() {
  const { supabase, branchId } = await requireBranchAdmin()
  const [list, catalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'),
    supabase.rpc('get_interbranch_stock_catalog'),
  ])
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  const transfers = parseTransfers(list.data)
  const keys = Object.fromEntries(transfers.flatMap(transfer =>
    ['cancel','dispatch','receive'].map(operation => [`${transfer.id}:${operation}`, randomUUID()])))
  return <InventoryTransferWorkspace role="branch" branchId={branchId} transfers={transfers}
    catalog={parseTransferCatalog(catalog.data)} requestKey={randomUUID()} operationKeys={keys} />
}
