'use client'

import { useRef, useState } from 'react'
import { useRouter } from 'next/navigation'

import { proceedBookBindingSubmission } from './actions'

export function ProceedButton({ submissionId, serviceCode }: { submissionId: string; serviceCode: 'bw_print' | 'colored_print' | 'book_binding' | 'photo_print' | 'tarpaulin_printing' }) {
  const router = useRouter()
  const inFlight = useRef(false)
  const [message, setMessage] = useState('')

  async function proceed() {
    if (inFlight.current) return
    inFlight.current = true
    setMessage('Locking your reviewed order…')
    try {
      const result = await proceedBookBindingSubmission(submissionId, serviceCode)
      if (result.status === 'error') {
        setMessage(result.message)
        return
      }
      router.push(result.paymentPath)
    } catch {
      setMessage('Your order could not be locked. Please try again.')
    } finally {
      inFlight.current = false
    }
  }

  return (
    <div>
      <button
        type="button"
        onClick={proceed}
        aria-describedby={message ? 'proceed-status' : undefined}
        className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold !text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
      >
        Proceed to Payment
      </button>
      {message ? <p id="proceed-status" role="status" className="mt-3 text-center text-sm text-slate-700">{message}</p> : null}
    </div>
  )
}
