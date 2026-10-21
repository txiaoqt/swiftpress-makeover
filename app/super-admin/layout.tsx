import { B3BroadcastRoute } from '../../components/b3-broadcast-route'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { getStaffNotificationRefresh } from '../../lib/notifications/server'
import { SuperAdminShell } from '../../components/super-admin/super-admin-shell'
import { getBranchManagement } from '../../lib/super-admin/branch-management'
import { superAdminSignOutAction } from './actions'

export default async function SuperAdminLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const [{ shop_name: shopName }, management, notifications] = await Promise.all([
    getPublicShopBranding(),
    getBranchManagement(),
    getStaffNotificationRefresh('super_admin'),
  ])
  return <SuperAdminShell shopName={shopName} displayName={management.display_name} notifications={notifications} signOutAction={superAdminSignOutAction}><B3BroadcastRoute accountId={notifications.scope.profileId} role="super_admin" operationalOnly>{children}</B3BroadcastRoute></SuperAdminShell>
}
