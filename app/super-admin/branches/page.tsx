import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { BranchManagementWorkspace } from '../../../components/super-admin/branch-management'
import { getBranchManagement } from '../../../lib/super-admin/branch-management'

export default async function BranchesPage() {
  const { shop_name: shopName } = await getPublicShopBranding()
  const management = await getBranchManagement()
  return <BranchManagementWorkspace shopName={shopName} management={management} />
}
