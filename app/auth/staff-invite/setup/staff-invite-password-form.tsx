'use client'

import { useActionState } from 'react'
import { finishStaffInviteAction, setStaffInvitePasswordAction, type StaffInviteState } from './actions'

const initial: StaffInviteState = { status: 'idle', message: '' }

export function StaffInvitePasswordForm({ shopName }: { shopName: string }) {
  const [state, action, pending] = useActionState(setStaffInvitePasswordAction, initial)
  return <main className="min-h-screen bg-slate-50 px-5 py-12"><section className="mx-auto max-w-md rounded-2xl border border-slate-200 bg-white p-8 shadow-sm">
    <p className="text-xl font-bold text-[#17365d]">{shopName}</p><h1 className="mt-6 text-2xl font-bold">Choose your password</h1>
    {state.status === 'success' ? <form action={finishStaffInviteAction} className="mt-6"><p role="status" className="mb-4 rounded-lg border border-emerald-300 bg-emerald-50 p-3 text-sm text-emerald-950">{state.message}</p><button className="min-h-11 w-full rounded-xl bg-teal-700 px-5 font-semibold text-white">Finish and sign in</button></form> :
      <form action={action} className="mt-6 space-y-4">
        <label className="block text-sm font-semibold">Password<input type="password" name="password" autoComplete="new-password" minLength={6} required className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700" /></label>
        <label className="block text-sm font-semibold">Confirm password<input type="password" name="confirmPassword" autoComplete="new-password" minLength={6} required className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700" /></label>
        <button disabled={pending} className="min-h-11 w-full rounded-xl bg-teal-700 px-5 font-semibold text-white disabled:opacity-50">{pending ? 'Saving…' : 'Set password'}</button>
        {state.message && <p role="alert" className="text-sm text-red-700">{state.message}</p>}
      </form>}
  </section></main>
}
