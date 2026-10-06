import { getNotifications } from '../../lib/notifications/server'
import { SuperAdminShell } from '../../components/super-admin/super-admin-shell'
import { getBranchManagement } from '../../lib/super-admin/branch-management'
import { superAdminSignOutAction } from './actions'

export default async function SuperAdminLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const management = await getBranchManagement()
  const notifications = await getNotifications('super_admin')
  return <SuperAdminShell displayName={management.display_name} notifications={notifications} signOutAction={superAdminSignOutAction}>{children}</SuperAdminShell>
}
