import { randomUUID } from 'node:crypto'

import { InventoryTransferLive } from '../../../../components/inventory-transfer-live'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export default async function BranchInventoryTransfersPage() {
  const { supabase, branchId } = await requireBranchAdmin()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify transfer access.')
  const [list, requestCatalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'),
    supabase.rpc('get_interbranch_stock_request_catalog'),
  ])
  // Application-first compatibility: a missing new RPC may use the old
  // read-only catalog, but requests stay disabled until minimums are known.
  const catalog = requestCatalog.error && ['PGRST202', '42883'].includes(requestCatalog.error.code)
    ? await supabase.rpc('get_interbranch_stock_catalog') : requestCatalog
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  const transfers = parseTransfers(list.data)
  const keys = Object.fromEntries(transfers.flatMap(transfer =>
    ['cancel','decide','receipt','discrepancy'].map(operation => [`${transfer.id}:${operation}`, randomUUID()])))
  return <InventoryTransferLive key={`${claims.claims.sub}:${branchId}`} accountId={claims.claims.sub}
    role="branch" branchId={branchId} transfers={transfers} catalog={parseTransferCatalog(catalog.data)}
    requestKey={randomUUID()} operationKeys={keys} />
}
