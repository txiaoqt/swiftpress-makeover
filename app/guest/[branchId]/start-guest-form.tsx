'use client'

import { useActionState } from 'react'

import { startGuestSessionAction, type StartGuestActionState } from './actions'

const initialState: StartGuestActionState = { status: 'idle', message: '' }

export function StartGuestForm({ branchId }: { branchId: string }) {
  const action = startGuestSessionAction.bind(null, branchId)
  const [state, formAction, pending] = useActionState(action, initialState)

  return (
    <form action={formAction} className="mt-8" aria-busy={pending}>
      {state.status === 'error' ? (
        <p role="alert" className="mb-4 rounded-xl border border-red-200 bg-red-50 p-4 text-sm text-red-900">
          {state.message}
        </p>
      ) : null}
      <button type="submit" disabled={pending} className="min-h-12 w-full rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-wait disabled:opacity-60">
        {pending ? 'Starting secure session…' : 'Start Guest order'}
      </button>
    </form>
  )
}
