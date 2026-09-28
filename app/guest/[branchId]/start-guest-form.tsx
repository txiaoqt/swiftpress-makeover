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
        <p role="alert" className="mb-4 rounded-lg border border-red-200 bg-red-50 p-4 text-sm leading-6 text-red-900">
          {state.message}
        </p>
      ) : null}
      <button type="submit" disabled={pending} className="inline-flex min-h-12 w-full items-center justify-center gap-2 rounded-lg bg-blue-950 px-5 py-3 font-semibold text-white outline-none transition-colors hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2 disabled:cursor-wait disabled:opacity-60">
        {pending ? 'Starting secure session…' : 'Start Guest Order'}
        {!pending ? <span aria-hidden="true" className="text-lg leading-none">→</span> : null}
      </button>
    </form>
  )
}
