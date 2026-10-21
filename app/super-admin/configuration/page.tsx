import { getStandardPricing } from '../../../lib/super-admin/standard-pricing-loader'
import { randomUUID } from 'node:crypto'
import { B3BroadcastRoute } from '../../../components/b3-broadcast-route'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'
import { getPhysicalInventoryConfiguration } from '../../../lib/super-admin/physical-inventory-configuration'
import { GlobalConfigurationManagement } from '../../../components/super-admin/global-configuration-management'
import { getGlobalConfiguration } from '../../../lib/super-admin/global-configuration'

export default async function ConfigurationPage() {
  const [configuration, physicalInventory, standardPricing, { supabase }] = await Promise.all([
    getGlobalConfiguration(), getPhysicalInventoryConfiguration(), getStandardPricing(), requireSuperAdmin(),
  ])
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify configuration access.')
  return <B3BroadcastRoute accountId={claims.claims.sub} role="super_admin">
    <GlobalConfigurationManagement standardPricing={standardPricing} configuration={configuration} physicalInventory={physicalInventory}
      requestIds={{ standard: randomUUID(), tarpaulin: randomUUID() }} />
  </B3BroadcastRoute>
}
