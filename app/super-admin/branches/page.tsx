import { BranchManagementWorkspace } from '../../../components/super-admin/branch-management'
import { getBranchManagement } from '../../../lib/super-admin/branch-management'

export default async function BranchesPage() {
  const management = await getBranchManagement()
  return <BranchManagementWorkspace management={management} />
}
