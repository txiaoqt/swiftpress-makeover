import { randomUUID } from 'node:crypto'

import { InventoryTransferLive } from '../../../../components/inventory-transfer-live'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export default async function BranchInventoryTransfersPage() {
  const { supabase, branchId } = await requireBranchAdmin()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify transfer access.')
  const [list, catalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'),
    supabase.rpc('get_interbranch_stock_catalog'),
  ])
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  const transfers = parseTransfers(list.data)
  const keys = Object.fromEntries(transfers.flatMap(transfer =>
    ['cancel','decide'].map(operation => [`${transfer.id}:${operation}`, randomUUID()])))
  return <InventoryTransferLive key={`${claims.claims.sub}:${branchId}`} accountId={claims.claims.sub}
    role="branch" branchId={branchId} transfers={transfers} catalog={parseTransferCatalog(catalog.data)}
    requestKey={randomUUID()} operationKeys={keys} />
}
