import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { StaffManagementWorkspace } from '../../../components/super-admin/staff-management'
import { getStaffManagement } from '../../../lib/super-admin/staff-management'

export default async function StaffPage() {
  const { shop_name: shopName } = await getPublicShopBranding()
  return <StaffManagementWorkspace shopName={shopName} management={await getStaffManagement()} />
}
