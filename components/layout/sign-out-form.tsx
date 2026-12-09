'use client'

import Link from 'next/link'
import { unstable_rethrow } from 'next/navigation'
import { useActionState, useRef } from 'react'
import type { SignOutResult } from '../../lib/auth/sign-out-result'

export function SignOutForm({ action, activeSubmissionId, className, label = 'Log Out', onSubmit }: {
  action: (form: FormData) => Promise<SignOutResult>
  activeSubmissionId?: string
  className: string
  label?: string
  onSubmit?: () => void
}) {
  const inFlight = useRef(false)
  const [result, submit, pending] = useActionState(async (_previous: SignOutResult, form: FormData): Promise<SignOutResult> => {
    try {
      return await action(form)
    } catch (error) {
      unstable_rethrow(error)
      return { message: 'Sign-out could not be confirmed. Please try again.' }
    } finally {
      inFlight.current = false
    }
  }, undefined)

  return <form action={submit} aria-busy={pending} onSubmit={(event) => {
    if (inFlight.current) { event.preventDefault(); return }
    inFlight.current = true
    onSubmit?.()
  }}>
    {activeSubmissionId ? <input type="hidden" name="activeSubmissionId" value={activeSubmissionId} /> : null}
    {result?.message ? <p role="alert" className="px-3 py-2 text-sm text-red-700">{result.message}{result.signInAgain ? <> <Link prefetch={false} className="underline" href="/login">Sign in again</Link></> : null}</p> : null}
    <button type="submit" disabled={pending} className={`${className} disabled:cursor-wait disabled:opacity-60`}>{pending ? 'Signing out…' : label}</button>
  </form>
}
