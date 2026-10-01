'use client'

import { useRef, useState } from 'react'
import { useRouter } from 'next/navigation'
import { StatusNotice, type StatusNoticeTone } from '@/components/ui/status-notice'

import { proceedBookBindingSubmission } from './actions'

export function ProceedButton({ submissionId, serviceCode }: { submissionId: string; serviceCode: 'bw_print' | 'colored_print' | 'book_binding' | 'photo_print' | 'tarpaulin_printing' }) {
  const router = useRouter()
  const inFlight = useRef(false)
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('info')

  async function proceed() {
    if (inFlight.current) return
    inFlight.current = true
    setMessageTone('info')
    setMessage('Locking your reviewed order…')
    try {
      const result = await proceedBookBindingSubmission(submissionId, serviceCode)
      if (result.status === 'error') {
        setMessageTone('error')
        setMessage(result.message)
        return
      }
      router.push(result.paymentPath)
    } catch {
      setMessageTone('error')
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
      {message ? <StatusNotice tone={messageTone} role={messageTone === 'info' ? 'status' : undefined} className="mt-3 text-center"><span id="proceed-status">{message}</span></StatusNotice> : null}
    </div>
  )
}
