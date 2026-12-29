import { randomUUID } from 'node:crypto'
import { DirectoryWorkspace } from '@/components/super-admin/staff-query-workspace'
import { requireSuperAdmin } from '@/lib/auth/super-admin'

export default async function StaffPage() {
  const { profileId } = await requireSuperAdmin()
  return <DirectoryWorkspace directory="staff" profileId={profileId} revision={randomUUID()} />
}
