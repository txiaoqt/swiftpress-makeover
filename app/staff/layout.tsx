import { AdminTabs } from '@/web/admin-tabs'
import { getPublicShopBranding } from '@/lib/public/shop-branding'
import { B3BroadcastRoute } from '../../components/b3-broadcast-route'
import { requireBranchAdmin } from '../../lib/auth/branch-admin'
import { getStaffNotificationRefresh } from '../../lib/notifications/server'
import { BranchAdminShell } from '../../components/staff/branch-admin-shell'
import { getBranchAdminContext } from '../../lib/staff/branch-admin-workspace'
import { branchAdminSignOutAction } from './actions'

export default async function StaffLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const [{ shop_name: shopName }, context, notifications] = await Promise.all([
    getPublicShopBranding(),
    getBranchAdminContext(),
    getStaffNotificationRefresh('branch_admin'),
  ])
  const { supabase, branchId } = await requireBranchAdmin()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify Branch Admin access.')
  return <BranchAdminShell shopName={shopName} context={context} notifications={notifications} signOutAction={branchAdminSignOutAction}>
    <AdminTabs key={claims.claims.sub + ":" + branchId}>
      <B3BroadcastRoute accountId={claims.claims.sub} branchId={branchId} role="branch_admin">{children}</B3BroadcastRoute>
    </AdminTabs>
  </BranchAdminShell>
}
