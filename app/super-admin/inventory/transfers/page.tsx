import { InventoryTransferWorkspace } from '../../../../components/inventory-transfer-workspace'
import { requireSuperAdmin } from '../../../../lib/auth/super-admin'
import { parseTransferCatalog, parseTransfers } from '../../../../lib/inventory/transfer-read'

export default async function SuperAdminInventoryTransfersPage() {
  const { supabase } = await requireSuperAdmin()
  const [list, catalog] = await Promise.all([
    supabase.rpc('get_interbranch_stock_requests'),
    supabase.rpc('get_interbranch_stock_catalog'),
  ])
  if (list.error || catalog.error) throw new Error('SwiftPress could not load stock transfers.')
  const transfers = parseTransfers(list.data)
  return <InventoryTransferWorkspace role="super" transfers={transfers}
    catalog={parseTransferCatalog(catalog.data)} operationKeys={{}} />
}
