import { Suspense, type ReactNode } from 'react'
import { createHash } from 'node:crypto'
import { requireBranchAdmin } from '@/lib/auth/branch-admin'
import { requireRegisteredCustomer } from '@/lib/auth/registered-customer'
import { requireSuperAdmin } from '@/lib/auth/super-admin'
import { ScreenPreview, ScreenScope, type ScreenKey } from './screen-preview'

type Role = 'super_admin' | 'branch_admin' | 'customer'
type Params = Record<string, string | string[] | undefined>

async function identity(role: Role): Promise<[string, string | null]> {
  if (role === 'customer') return [(await requireRegisteredCustomer()).customerId, null]
  if (role === 'super_admin') return [(await requireSuperAdmin()).profileId, null]
  const { profileId, branchId } = await requireBranchAdmin()
  return [profileId, branchId]
}

// These guards are request-memoized and shared with the authoritative page reads.
// The preview is only reachable after successful authentication on this navigation.
export async function ProtectedScreen({ role, title, filters, children }: {
  role: Role; title: string; filters?: Promise<Params>; children: ReactNode
}) {
  const [[profile, branch], params] = await Promise.all([identity(role), filters])
  const filtersJson = JSON.stringify(Object.entries(params ?? {}).sort(([a], [b]) => a.localeCompare(b)))
  const key = createHash('sha256').update(filtersJson).digest('hex')
  const scope: ScreenKey = ['screen', role, profile, branch, title, key]
  return (
    <ScreenScope scope={scope}>
      <Suspense key={JSON.stringify(scope)} fallback={<ScreenPreview scope={scope} />}>
        {children}
      </Suspense>
    </ScreenScope>
  )
}
