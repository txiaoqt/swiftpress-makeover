'use client'

import { useActionState } from 'react'
import { unstable_rethrow } from 'next/navigation'
import {
  selectBranchAction,
  type BranchSelectionActionState,
} from './actions'

type BranchOption = {
  id: string
  name: string
  address: string
}

type BranchSelectionFormProps = {
  branches: BranchOption[]
  selectedBranchId: string | null
  submissionId: string | null
}

type FormState = {
  result: BranchSelectionActionState
  selectedBranchId: string | null
  attempt: number
}

async function submitBranch(
  state: FormState,
  data: FormData,
): Promise<FormState> {
  const branchId = data.get('branchId')
  let result: BranchSelectionActionState
  try {
    result = await selectBranchAction(state.result, data)
  } catch (error) {
    unstable_rethrow(error)
    result = {
      status: 'error',
      message: 'SwiftPress could not finish saving your branch. Please try again.',
    }
  }
  return {
    result,
    selectedBranchId: typeof branchId === 'string' ? branchId : state.selectedBranchId,
    attempt: state.attempt + 1,
  }
}

export function BranchSelectionForm({
  branches,
  selectedBranchId,
  submissionId,
}: BranchSelectionFormProps) {
  const [state, formAction, pending] =
    useActionState<FormState, FormData>(
      submitBranch,
      { result: { status: 'idle', message: '' }, selectedBranchId, attempt: 0 },
    )

  return (
    <form
      action={formAction}
      className="mt-7 space-y-6"
    >
      {submissionId ? (
        <input
          type="hidden"
          name="submissionId"
          value={submissionId}
        />
      ) : null}

      <fieldset key={state.attempt}>
        <legend className="text-lg font-semibold tracking-tight text-slate-950">
          Available branches
        </legend>

        {submissionId ? (
          <p className="mt-1 text-sm leading-6 text-slate-600">
            Choose the branch that will handle your current order setup.
          </p>
        ) : null}

        <div className="mt-4 grid gap-3">
          {branches.map((branch) => {
            const inputId =
              `branch-${branch.id}`

            return (
              <label
                key={branch.id}
                htmlFor={inputId}
                className="flex cursor-pointer items-start gap-3 rounded-lg border border-slate-200 bg-white p-4 transition-colors hover:border-blue-400 hover:bg-slate-50 has-[:checked]:border-blue-700 has-[:checked]:bg-blue-50 has-[:checked]:ring-2 has-[:checked]:ring-blue-700/15 has-[:disabled]:cursor-not-allowed has-[:disabled]:opacity-60 has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-blue-600 has-[:focus-visible]:ring-offset-2"
              >
                <input
                  id={inputId}
                  type="radio"
                  name="branchId"
                  value={branch.id}
                  defaultChecked={branch.id === state.selectedBranchId}
                  required
                  disabled={pending}
                  className="mt-1 h-4 w-4 shrink-0 accent-blue-700"
                />

                <span>
                  <span className="block font-semibold text-slate-950">
                    {branch.name}
                  </span>

                  <span className="mt-1 block text-sm leading-6 text-slate-600">
                    {branch.address}
                  </span>
                </span>
              </label>
            )
          })}
        </div>
      </fieldset>

      {state.result.status === 'error' ? (
        <p
          role="alert"
          aria-live="polite"
          className="rounded-lg border border-red-200 bg-red-50 px-3.5 py-3 text-sm leading-6 text-red-800"
        >
          {state.result.message}
        </p>
      ) : null}

      <button
        type="submit"
        disabled={pending}
        aria-disabled={pending}
        className="inline-flex min-h-11 w-full items-center justify-center rounded-lg bg-blue-950 px-6 py-2.5 font-semibold text-white outline-none transition-colors hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:w-auto"
      >
        {pending
          ? 'Saving branch...'
          : submissionId
            ? 'Change order branch'
            : 'Use this branch'}
      </button>
    </form>
  )
}
