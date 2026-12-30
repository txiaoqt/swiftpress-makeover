import { redirect } from '@/web/nav'
import { requireRegisteredCustomer } from './registered-customer'
import { createPublicClient } from '../supabase/public'
import {
  getSelectedBranchId,
  isBranchUuid,
} from './selected-branch'

type RegisteredCustomerBranch = {
  id: string
  name: string
  address: string
}

function isNonBlankText(
  value: unknown,
): value is string {
  return (
    typeof value === 'string' &&
    value.trim().length > 0
  )
}

export async function requireRegisteredCustomerBranch() {
  // The public branch projection can load concurrently with the role check.
  // Wait for both so recovery and account redirects still take precedence.
  const [{ supabase, customerId }, result] = await Promise.all([
    requireRegisteredCustomer(),
    getSelectedBranchId().then(id => id ? createPublicClient()
      .from('public_active_branches')
      .select('id, name, address')
      .eq('id', id)
      .maybeSingle() : null),
  ])
  if (!result) redirect('/branch-selection')
  const { data: branch, error: branchError } = result

  if (branchError) {
    throw new Error(
      'SwiftPress could not verify the selected branch.',
    )
  }

  if (!branch) {
    redirect('/branch-selection')
  }

  if (
    typeof branch.id !== 'string' ||
    !isBranchUuid(branch.id) ||
    !isNonBlankText(branch.name) ||
    !isNonBlankText(branch.address)
  ) {
    throw new Error(
      'SwiftPress received invalid branch information.',
    )
  }

  const verifiedBranch: RegisteredCustomerBranch = {
    id: branch.id.toLowerCase(),
    name: branch.name.trim(),
    address: branch.address.trim(),
  }

  return {
    supabase,
    customerId,
    branch: verifiedBranch,
  }
}
