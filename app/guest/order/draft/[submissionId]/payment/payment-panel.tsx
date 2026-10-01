'use client'
import { useState } from 'react'
import { useRouter } from 'next/navigation'
import { StatusNotice, type StatusNoticeTone } from '@/components/ui/status-notice'
import { formatPhp } from '../../../../../../lib/order/registered-customer-book-binding-cost'
import { selectGuestPayment, type GuestPaymentMethod, type GuestPaymentState } from './actions'

const methods = [
  { code: 'cash', label: 'Cash at Counter', icon: '₱', description: 'Pay cash at your fixed branch.' },
  { code: 'gcash_counter', label: 'GCash at Counter', icon: 'G', description: 'Pay with GCash at the branch counter.' },
  { code: 'gcash_online', label: 'Online GCash', icon: 'G', description: 'Continue to secure PayMongo checkout.' },
] as const

export function GuestPaymentPanel({ submissionId, state }: { submissionId: string; state: GuestPaymentState }) {
  const router = useRouter()
  const [message, setMessage] = useState('')
  const [messageTone, setMessageTone] = useState<StatusNoticeTone>('warning')
  const [busy, setBusy] = useState(false)
  async function choose(method: GuestPaymentMethod) {
    setBusy(true)
    setMessage('')
    try {
      const result = await selectGuestPayment(submissionId, method)
      if (result.status === 'checkout') window.location.assign(result.checkoutUrl)
      else { setMessageTone(result.status === 'error' ? 'error' : 'warning'); setMessage(result.message); router.refresh() }
    } catch { setMessageTone('error'); setMessage('Payment could not be opened. Please refresh the status before trying again.') }
    finally { setBusy(false) }
  }
  return <section className="mx-auto mt-8 max-w-3xl rounded-2xl bg-[#edf0ff] p-6 shadow-sm sm:p-8"><p className="text-center text-sm text-slate-600">Locked order total</p><p className="mt-1 text-center text-3xl font-bold text-[#19285f]">{formatPhp(state.totalAmount)}</p><div className="mt-7 grid gap-4 sm:grid-cols-3">{methods.map((method) => <button key={method.code} type="button" disabled={busy} aria-busy={busy} onClick={() => choose(method.code)} className="flex min-h-44 flex-col items-center justify-center gap-3 rounded-2xl border border-slate-200 bg-white p-5 text-center shadow-sm outline-none transition hover:-translate-y-1 hover:border-blue-500 hover:shadow-md focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-60"><span aria-hidden="true" className="flex size-12 items-center justify-center rounded-full bg-[#dff4ef] text-xl font-bold text-teal-800">{method.icon}</span><strong className="text-[#19285f]">{method.label}</strong><span className="text-sm text-slate-600">{method.description}</span></button>)}</div><p className="mt-5 text-center text-sm text-slate-600">Cash and counter GCash remain pending until branch staff confirms receipt. Online GCash is confirmed only after a verified PayMongo webhook.</p>{message ? <StatusNotice tone={messageTone} className="mt-4 text-center font-semibold">{message}</StatusNotice> : null}</section>
}
