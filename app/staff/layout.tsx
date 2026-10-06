import { getNotifications } from '../../lib/notifications/server'
import { BranchAdminShell } from '../../components/staff/branch-admin-shell'
import { getBranchAdminContext } from '../../lib/staff/branch-admin-workspace'
import { branchAdminSignOutAction } from './actions'

export default async function StaffLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const context = await getBranchAdminContext()
  const notifications = await getNotifications('branch_admin')
  return <BranchAdminShell context={context} notifications={notifications} signOutAction={branchAdminSignOutAction}>{children}</BranchAdminShell>
}
