'use server'

import { redirect } from 'next/navigation'
import { requireRegisteredCustomer } from '../../lib/auth/registered-customer'
import {
  isBranchUuid,
  setSelectedBranchId,
} from '../../lib/auth/selected-branch'
import {
  normalizeRegisteredCustomerSubmissionId,
  registeredCustomerDraftPath,
} from '../../lib/order/registered-customer-submission'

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

  const submissionParameterPresent =
    formData.has('submissionId')
  const submissionId =
    normalizeRegisteredCustomerSubmissionId(
      readText(formData, 'submissionId'),
    )

  if (!isBranchUuid(branchId)) {
    return {
      status: 'error',
      message:
        'Select an active SwiftPress branch.',
    }
  }

  if (
    submissionParameterPresent &&
    !submissionId
  ) {
    return {
      status: 'error',
      message:
        'This order setup request is invalid. No branch was changed.',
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

  if (submissionId) {
    const {
      data: changedSubmissionId,
      error: changeError,
    } = await supabase.rpc(
      'change_registered_customer_submission_branch',
      {
        p_submission_id: submissionId,
        p_branch_id: branch.id,
      },
    )

    if (changeError) {
      if (changeError.code === '42501') {
        redirect('/auth/error')
      }

      if (changeError.code === 'P0002') {
        return {
          status: 'error',
          message:
            'This order setup is unavailable or cannot be accessed. No branch was changed.',
        }
      }

      if (changeError.code === '55000') {
        return {
          status: 'error',
          message:
            'This order setup can no longer change branches. Start another order setup if you need to use another branch.',
        }
      }

      return {
        status: 'error',
        message:
          'SwiftPress could not change the order branch. Please try again.',
      }
    }

    if (
      normalizeRegisteredCustomerSubmissionId(
        changedSubmissionId,
      ) !== submissionId
    ) {
      return {
        status: 'error',
        message:
          'SwiftPress could not change the order branch. Please try again.',
      }
    }

    await setSelectedBranchId(branch.id)

    redirect(
      registeredCustomerDraftPath(
        submissionId,
      ),
    )
  }

  await setSelectedBranchId(branch.id)

  redirect('/dashboard')
}
