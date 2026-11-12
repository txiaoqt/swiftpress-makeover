import { randomUUID } from 'node:crypto'

import { InventoryTransferLive } from '../../../../components/inventory-transfer-live'
import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export default async function SuperAdminInventoryTransfersPage() {
  const { supabase } = await requireSuperAdmin()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify transfer access.')
  const [list, catalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'),
    supabase.rpc('get_interbranch_stock_catalog'),
  ])
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  const transfers = parseTransfers(list.data)
  const operationKeys = Object.fromEntries(transfers
    .filter(transfer => transfer.status === 'dispatched' && transfer.in_transit_base > 0)
    .map(transfer => [`${transfer.id}:return`, randomUUID()]))
  return <InventoryTransferLive key={claims.claims.sub} accountId={claims.claims.sub}
    role="super" transfers={transfers} catalog={parseTransferCatalog(catalog.data)}
    operationKeys={operationKeys} />
}
