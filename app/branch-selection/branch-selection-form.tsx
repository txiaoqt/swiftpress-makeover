'use client'

import { useActionState } from 'react'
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

const initialState: BranchSelectionActionState = {
  status: 'idle',
  message: '',
}

export function BranchSelectionForm({
  branches,
  selectedBranchId,
  submissionId,
}: BranchSelectionFormProps) {
  const [state, formAction, pending] =
    useActionState(
      selectBranchAction,
      initialState,
    )

  return (
    <form
      action={formAction}
      className="mt-8 space-y-6"
    >
      {submissionId ? (
        <input
          type="hidden"
          name="submissionId"
          value={submissionId}
        />
      ) : null}

      <fieldset>
        <legend className="text-base font-semibold text-slate-950">
          Available branches
        </legend>

        <p className="mt-1 text-sm leading-6 text-slate-600">
          Choose the branch that will handle your
          {submissionId
            ? ' current order setup.'
            : ' current order.'}
        </p>

        <div className="mt-4 space-y-3">
          {branches.map((branch) => {
            const inputId =
              `branch-${branch.id}`

            return (
              <label
                key={branch.id}
                htmlFor={inputId}
                className="flex cursor-pointer gap-3 rounded-xl border border-slate-200 bg-white p-4 transition hover:border-teal-600 has-[:checked]:border-teal-700 has-[:checked]:ring-2 has-[:checked]:ring-teal-700/20"
              >
                <input
                  id={inputId}
                  type="radio"
                  name="branchId"
                  value={branch.id}
                  defaultChecked={
                    branch.id ===
                    selectedBranchId
                  }
                  required
                  disabled={pending}
                  className="mt-1 h-4 w-4 accent-teal-700"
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

      {state.status === 'error' ? (
        <p
          role="alert"
          aria-live="polite"
          className="rounded-xl bg-red-50 px-4 py-3 text-sm leading-6 text-red-800"
        >
          {state.message}
        </p>
      ) : null}

      <button
        type="submit"
        disabled={pending}
        aria-disabled={pending}
        className="inline-flex min-h-12 w-full items-center justify-center rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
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
