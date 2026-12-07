'use client'

import { useId, useRef, useState, useTransition } from 'react'
import { useRouter } from 'next/navigation'

import { cancelRegisteredCustomerActiveOrderAction } from '../../app/order/draft/[submissionId]/cancel-actions'
import { consumeRegisteredCustomerAnalysisCycle } from '../../lib/order/registered-customer-analysis-cycle'

export function ActiveOrderExit({
  submissionId,
  kind,
  className,
  label,
  cancelAction = cancelRegisteredCustomerActiveOrderAction,
  destination,
}: {
  submissionId: string
  kind: 'main' | 'cancel' | 'choose-service'
  className: string
  label?: string
  cancelAction?: (submissionId: string) => Promise<{ status: string }>
  destination?: string
}) {
  const router = useRouter()
  const dialogRef = useRef<HTMLDialogElement>(null)
  const inFlight = useRef(false)
  const titleId = useId()
  const descriptionId = useId()
  const [pending, startTransition] = useTransition()
  const [message, setMessage] = useState('')

  function cancel() {
    if (inFlight.current) return
    inFlight.current = true
    setMessage('')
    startTransition(async () => {
      try {
        const result = await cancelAction(submissionId)
        if (result.status === 'protected') {
          setMessage('This order can no longer be canceled here. Stay on this page to continue or review its current status.')
          return
        }
        if (result.status === 'unavailable') {
          setMessage('SwiftPress could not safely cancel this order. Please try again.')
          return
        }
        if (result.status !== 'accepted' && result.status !== 'already_canceled') {
          setMessage('SwiftPress could not safely cancel this order. Please try again.')
          return
        }
        consumeRegisteredCustomerAnalysisCycle(submissionId)
        dialogRef.current?.close()
        router.push(destination ?? (kind === 'choose-service' ? '/order/new' : '/dashboard'))
      } catch {
        setMessage('SwiftPress could not safely cancel this order. Please try again.')
      } finally {
        inFlight.current = false
      }
    })
  }

  return (
    <>
      <button type="button" className={className} onClick={() => dialogRef.current?.showModal()}>
        {label ?? (kind === 'main' ? 'Main' : kind === 'cancel' ? 'CANCEL' : 'Choose a Service')}
      </button>
      <dialog ref={dialogRef} aria-labelledby={titleId} aria-describedby={descriptionId} className="m-auto w-[min(92vw,28rem)] rounded-2xl border border-slate-200 bg-white p-0 shadow-xl backdrop:bg-slate-950/40">
        <div className="p-6 sm:p-7">
          <h2 id={titleId} className="text-2xl font-bold text-[#19285f]">Leave this order?</h2>
          <p id={descriptionId} className="mt-3 text-sm leading-6 text-slate-700">Your current order and analysis will be canceled.</p>
          {message ? <p role="alert" className="mt-4 text-sm font-semibold text-red-700">{message}</p> : null}
          <div className="mt-6 flex justify-end gap-3">
            <button type="button" disabled={pending} onClick={() => dialogRef.current?.close()} className="min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-slate-800 disabled:opacity-60">STAY</button>
            <button type="button" disabled={pending} onClick={cancel} className="min-h-11 rounded-lg bg-red-700 px-4 py-2 text-sm font-semibold text-white disabled:opacity-60">LEAVE</button>
          </div>
        </div>
      </dialog>
    </>
  )
}
