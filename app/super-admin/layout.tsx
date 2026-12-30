import { AdminTabs } from '@/web/admin-tabs'
import { B3BroadcastRoute } from '../../components/b3-broadcast-route'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { getStaffNotificationRefresh } from '../../lib/notifications/server'
import { SuperAdminShell } from '../../components/super-admin/super-admin-shell'
import { getBranchManagementForRender } from '../../lib/super-admin/branch-management'
import { superAdminSignOutAction } from './actions'
import { AdminQueryProvider } from '@/components/super-admin/admin-query-provider'

export default async function SuperAdminLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const [{ shop_name: shopName }, management, notifications] = await Promise.all([
    getPublicShopBranding(),
    getBranchManagementForRender(),
    getStaffNotificationRefresh('super_admin'),
  ])
  const { profileId } = notifications.scope
  return (
    <AdminQueryProvider key={profileId} profileId={profileId} shopName={shopName}>
      <SuperAdminShell shopName={shopName} displayName={management.display_name} notifications={notifications} signOutAction={superAdminSignOutAction}>
        <AdminTabs key={profileId}>
          <B3BroadcastRoute accountId={profileId} role="super_admin" operationalOnly>{children}</B3BroadcastRoute>
        </AdminTabs>
      </SuperAdminShell>
    </AdminQueryProvider>
  )
}
