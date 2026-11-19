'use client'

import { useActionState } from 'react'
import { createPortal } from 'react-dom'
import { proceedGuestSubmission, type GuestProceedState, type GuestServiceCode } from '../../app/guest/order/draft/[submissionId]/review/actions'
import { useUnifiedOrder } from './unified-order-workflow'

const initial: GuestProceedState = { status: 'idle', message: '' }
export function UnifiedGuestProceed({ submissionId, service }: { submissionId: string; service: GuestServiceCode }) {
  const workflow = useUnifiedOrder()
  const [state, action, pending] = useActionState(async (previous: GuestProceedState) => {
    workflow?.start()
    // The existing action owns credentials, the lock, response validation and payment redirect.
    const result = await proceedGuestSubmission(submissionId, service, previous)
    // A rejected/malformed lock response cannot prove that no lock was accepted.
    // Re-read through the existing draft/payment routes before allowing edits again.
    return result
  }, initial)
  return <><form action={action}><button disabled={pending} className="min-h-[52px] w-full rounded-lg bg-[#4774f6] px-5 font-bold text-white focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-40">{pending ? 'Locking your order…' : 'Proceed to Payment'}</button>{state.message && <p role="alert" className="mt-3 text-sm text-red-800">{state.message}</p>}</form>{state.status === 'error' && createPortal(<div role="alert" className="fixed inset-0 z-50 grid place-items-center bg-white/90 p-5"><div className="max-w-md rounded-xl border border-slate-200 bg-white p-6 text-center"><p>{state.message}</p><button type="button" onClick={() => window.location.reload()} className="mt-4 min-h-11 rounded-lg border border-slate-300 px-4 font-semibold">Refresh order status</button></div></div>, document.body)}</>
}
