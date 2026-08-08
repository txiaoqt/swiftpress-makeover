'use server'

import { redirect } from 'next/navigation'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import {
  isBranchUuid,
  setSelectedBranchId,
} from '../../lib/auth/selected-branch'

export type BranchSelectionActionState = {
  status: 'idle' | 'error'
  message: string
}

function readText(
  formData: FormData,
  name: string,
) {
  const value = formData.get(name)

  return typeof value === 'string'
    ? value
    : ''
}

export async function selectBranchAction(
  _previousState: BranchSelectionActionState,
  formData: FormData,
): Promise<BranchSelectionActionState> {
  const branchId =
    readText(formData, 'branchId')
      .trim()
      .toLowerCase()

  if (!isBranchUuid(branchId)) {
    return {
      status: 'error',
      message:
        'Select an active SwiftPress branch.',
    }
  }

  const { supabase } =
    await requireRegisteredCustomer()

  const {
    data: branch,
    error: branchError,
  } = await supabase
    .from('public_active_branches')
    .select('id')
    .eq('id', branchId)
    .maybeSingle()

  if (
    branchError ||
    !branch ||
    typeof branch.id !== 'string' ||
    !isBranchUuid(branch.id)
  ) {
    return {
      status: 'error',
      message:
        'That branch is no longer available. Select an active SwiftPress branch.',
    }
  }

  await setSelectedBranchId(branch.id)

  redirect('/branch-selection')
}