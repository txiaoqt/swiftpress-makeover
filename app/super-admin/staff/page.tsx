import { StaffManagementWorkspace } from '../../../components/super-admin/staff-management'
import { getStaffManagement } from '../../../lib/super-admin/staff-management'

export default async function StaffPage() {
  return <StaffManagementWorkspace management={await getStaffManagement()} />
}
