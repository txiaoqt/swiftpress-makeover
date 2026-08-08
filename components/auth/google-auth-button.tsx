'use client'

import { useState } from 'react'
import { createClient } from '../../lib/supabase/client'
import { getSiteUrl } from '../../lib/supabase/config'

export function GoogleAuthButton() {
  const [pending, setPending] = useState(false)
  const [message, setMessage] = useState('')

  async function handleGoogleAuth() {
    setPending(true)
    setMessage('')

    const supabase = createClient()

    const redirectTo = new URL(
      '/auth/callback',
      getSiteUrl(),
    ).toString()

    const { error } =
      await supabase.auth.signInWithOAuth({
        provider: 'google',
        options: {
          redirectTo,
        },
      })

    if (error) {
      setPending(false)
      setMessage(
        'Unable to continue with Google. Please try again.',
      )
    }
  }

  return (
    <div className="space-y-3">
      <button
        type="button"
        onClick={handleGoogleAuth}
        disabled={pending}
        aria-busy={pending}
        className="inline-flex min-h-12 w-full items-center justify-center rounded-xl border border-slate-300 bg-white px-5 py-3 font-semibold text-slate-800 outline-none transition hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
      >
        {pending
          ? 'Opening Google...'
          : 'Continue with Google'}
      </button>

      {message ? (
        <p
          role="alert"
          aria-live="polite"
          className="text-sm leading-6 text-red-700"
        >
          {message}
        </p>
      ) : null}
    </div>
  )
}