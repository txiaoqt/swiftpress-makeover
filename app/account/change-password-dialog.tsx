'use client'

import Image from '@/web/image'
import { useActionState, useEffect, useRef } from 'react'

import {
  requestAuthenticatedPasswordResetAction,
  type ChangePasswordActionState,
} from './actions'

const initialState: ChangePasswordActionState = {
  status: 'idle',
  message: '',
}

export function ChangePasswordDialog({ email, shopName }: { email: string; shopName: string }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const [state, formAction, pending] = useActionState(
    requestAuthenticatedPasswordResetAction,
    initialState,
  )

  useEffect(() => {
    if (state.status === 'success') {
      dialogRef.current?.focus()
    }
  }, [state.status])

  function closeDialog() {
    if (!pending) dialogRef.current?.close()
  }

  return <>
    <button type="button" onClick={() => dialogRef.current?.showModal()} className="mt-4 inline-flex min-h-11 w-full items-center justify-center rounded-lg bg-[#123f5b] px-5 py-2.5 font-semibold text-white outline-none transition-colors hover:bg-[#0d334b] focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2 sm:mt-0 sm:w-auto sm:shrink-0">
      Change password
    </button>

    <dialog ref={dialogRef} tabIndex={-1} aria-labelledby="change-password-heading" aria-describedby="change-password-description" onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(92vw,28rem)] rounded-lg border border-slate-200 bg-white p-0 shadow-xl backdrop:bg-slate-950/40">
      <div className="relative p-6 sm:p-7">
        <button type="button" onClick={closeDialog} disabled={pending} aria-label="Close change password dialog" className="absolute right-3 top-3 flex size-10 items-center justify-center rounded-md text-2xl leading-none text-slate-500 outline-none transition-colors hover:bg-slate-100 hover:text-slate-800 focus-visible:ring-2 focus-visible:ring-[#31559d] disabled:cursor-not-allowed disabled:opacity-50">×</button>

        <div className="flex items-center gap-2 pr-10">
          <Image src="/branding/swiftpress-logo.png" alt="" width={36} height={36} />
          <span className="text-lg font-bold tracking-tight text-[#123f5a]">{shopName}</span>
        </div>

        <h2 id="change-password-heading" className="mt-5 text-2xl font-bold tracking-tight text-slate-950">{state.status === 'success' ? 'Check your email' : 'Change Password'}</h2>
        <p id="change-password-description" className="mt-2 text-sm leading-6 text-slate-600">{state.status === 'success' ? state.message : "We'll send password reset instructions to your account email."}</p>

        {state.status !== 'success' ? <form action={formAction} className="mt-5">
          <label htmlFor="account-password-email" className="text-sm font-semibold text-slate-800">Email address</label>
          <input id="account-password-email" type="email" value={email} readOnly aria-readonly="true" className="mt-1.5 min-h-11 w-full rounded-lg border border-slate-300 bg-slate-50 px-3.5 py-2.5 text-slate-950 outline-none" />
          <p className="mt-2 text-xs leading-5 text-slate-500">Password reset instructions will be sent to this signed-in account.</p>

          {state.status === 'error' ? <p role="alert" aria-live="polite" className="mt-4 rounded-lg border border-red-200 bg-red-50 px-3.5 py-3 text-sm font-medium leading-6 text-red-900">{state.message}</p> : null}

          <div className="mt-6 flex flex-col-reverse gap-3 sm:flex-row sm:justify-end">
            <button type="button" onClick={closeDialog} disabled={pending} className="inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-[#31559d] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50">Cancel</button>
            <button type="submit" disabled={pending} className="inline-flex min-h-11 items-center justify-center rounded-lg bg-blue-950 px-5 py-2.5 text-sm font-semibold text-white outline-none transition-colors hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">{pending ? 'Sending...' : 'Send reset instructions'}</button>
          </div>
        </form> : <button type="button" onClick={closeDialog} className="mt-6 inline-flex min-h-11 w-full items-center justify-center rounded-lg bg-blue-950 px-5 py-2.5 text-sm font-semibold text-white outline-none transition-colors hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2">Close</button>}
      </div>
    </dialog>
  </>
}
