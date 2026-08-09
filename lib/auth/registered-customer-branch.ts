import { redirect } from 'next/navigation'
import { requireRegisteredCustomer } from './registered-customer'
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
  const {
    supabase,
    customerId,
  } = await requireRegisteredCustomer()

  const selectedBranchId =
    await getSelectedBranchId()

  if (!selectedBranchId) {
    redirect('/branch-selection')
  }

  const {
    data: branch,
    error: branchError,
  } = await supabase
    .from('public_active_branches')
    .select('id, name, address')
    .eq('id', selectedBranchId)
    .maybeSingle()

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