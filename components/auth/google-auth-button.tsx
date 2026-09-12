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
        className="inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-lg border border-slate-300 bg-white px-5 py-2.5 font-semibold text-slate-800 outline-none transition hover:border-slate-400 hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
      >
        <svg
          aria-hidden="true"
          focusable="false"
          viewBox="0 0 18 18"
          width="20"
          height="20"
          className="shrink-0"
        >
          <path
            fill="#4285F4"
            d="M17.64 9.205c0-.638-.057-1.252-.164-1.841H9v3.481h4.844a4.14 4.14 0 01-1.797 2.716v2.258h2.909c1.702-1.567 2.684-3.875 2.684-6.614z"
          />
          <path
            fill="#34A853"
            d="M9 18c2.43 0 4.467-.806 5.956-2.181l-2.909-2.258c-.806.54-1.835.859-3.047.859-2.344 0-4.328-1.585-5.037-3.714H.956v2.332A9 9 0 009 18z"
          />
          <path
            fill="#FBBC05"
            d="M3.963 10.706A5.41 5.41 0 013.682 9c0-.592.102-1.168.281-1.706V4.962H.956A9 9 0 000 9c0 1.452.347 2.827.956 4.038l3.007-2.332z"
          />
          <path
            fill="#EA4335"
            d="M9 3.58c1.321 0 2.507.454 3.441 1.346l2.581-2.581C13.463.892 11.426 0 9 0A9 9 0 00.956 4.962l3.007 2.332C4.672 5.165 6.656 3.58 9 3.58z"
          />
        </svg>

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
