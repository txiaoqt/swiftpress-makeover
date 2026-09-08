import { BranchAdminShell } from '../../components/staff/branch-admin-shell'
import { getBranchAdminContext } from '../../lib/staff/branch-admin-workspace'
import { branchAdminSignOutAction } from './actions'

export default async function StaffLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const context = await getBranchAdminContext()
  return <BranchAdminShell context={context} signOutAction={branchAdminSignOutAction}>{children}</BranchAdminShell>
}
