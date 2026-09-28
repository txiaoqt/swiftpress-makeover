import { SuperAdminShell } from '../../components/super-admin/super-admin-shell'
import { getBranchManagement } from '../../lib/super-admin/branch-management'
import { superAdminSignOutAction } from './actions'

export default async function SuperAdminLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  const management = await getBranchManagement()
  return <SuperAdminShell displayName={management.display_name} signOutAction={superAdminSignOutAction}>{children}</SuperAdminShell>
}
