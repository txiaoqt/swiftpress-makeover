import { GlobalConfigurationManagement } from '../../../components/super-admin/global-configuration-management'
import { getGlobalConfiguration } from '../../../lib/super-admin/global-configuration'

export default async function ConfigurationPage() {
  const configuration = await getGlobalConfiguration()
  return <GlobalConfigurationManagement configuration={configuration} />
}
