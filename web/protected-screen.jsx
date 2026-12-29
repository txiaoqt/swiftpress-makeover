import { requireSuperAdmin } from '@/lib/auth/super-admin'
import { requireBranchAdmin } from '@/lib/auth/branch-admin'
import { requireRegisteredCustomer } from '@/lib/auth/registered-customer'
import { ScreenScope } from '@/components/layout/screen-preview'

export async function ProtectedScreen({ role, title, filters, children }) {
  if (!['customer', 'super_admin', 'branch_admin'].includes(role)) throw Error('Unsupported access scope')
  const [user, params] = await Promise.all([
    role === 'customer'
      ? requireRegisteredCustomer()
      : role === 'super_admin'
      ? requireSuperAdmin()
      : requireBranchAdmin(),
    filters,
  ])
  const key = JSON.stringify(Object.entries(params ?? {}).sort(([a], [b]) => a.localeCompare(b)))
  return (
    <ScreenScope
      scope={['screen', role, user.customerId ?? user.profileId, user.branchId ?? null, title, key]}
    >
      {children}
    </ScreenScope>
  )
}
