import { randomUUID } from 'node:crypto'
import { getPhysicalInventoryConfiguration } from '../../../lib/super-admin/physical-inventory-configuration'
import { GlobalConfigurationManagement } from '../../../components/super-admin/global-configuration-management'
import { getGlobalConfiguration } from '../../../lib/super-admin/global-configuration'

export default async function ConfigurationPage() {
  const [configuration, physicalInventory] = await Promise.all([getGlobalConfiguration(), getPhysicalInventoryConfiguration()])
  return <GlobalConfigurationManagement configuration={configuration} physicalInventory={physicalInventory} requestIds={{ standard: randomUUID(), tarpaulin: randomUUID() }} />
}
