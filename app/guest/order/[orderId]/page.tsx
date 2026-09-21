import { notFound } from 'next/navigation'
import QRCode from 'qrcode'
import { ClaimTokenCard } from '../../../orders/[orderId]/claim-token-card'
import { readGuestClaimCredential, readGuestOrderTracking } from './actions'
import { guestDisplayLabel } from '../../../../lib/guest/presentation'
import { TrackingRefresh } from './tracking-refresh'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const labels = { pending: 'Pending payment confirmation', confirmed: 'Confirmed', processing: 'Processing', ready_for_claiming: 'Ready for Claiming', completed: 'Completed' }
const money = new Intl.NumberFormat('en-PH', { style: 'currency', currency: 'PHP' })
const date = (value: string | null) => value ? new Intl.DateTimeFormat('en-PH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Manila' }).format(new Date(value)) : 'Not yet available'

export default async function GuestTrackingPage({ params }: { params: Promise<{ orderId: string }> }) {
  const { orderId } = await params
  if (!uuid.test(orderId)) notFound()
  const order = await readGuestOrderTracking(orderId)
  if (!order) notFound()
  const credential = order.status === 'ready_for_claiming' ? await readGuestClaimCredential(orderId) : null
  const claim = credential ? { token: credential.token, qrDataUrl: await QRCode.toDataURL(JSON.stringify({ order_id: credential.orderId, token: credential.token }), { margin: 1, width: 256, errorCorrectionLevel: 'M' }) } : null
  return <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><div className="mx-auto w-full max-w-5xl space-y-6"><header className="text-center"><p className="text-sm font-semibold uppercase tracking-[0.14em] text-[#315fdc]">Guest order tracking</p><h1 className="mt-2 text-4xl font-bold text-[#19285f]">{order.orderReference}</h1><p className="mt-2 text-slate-600">{order.serviceName} - {order.branchName}</p></header><section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-7"><div className="flex flex-wrap items-center justify-between gap-4"><div><p className="text-sm text-slate-500">Current status</p><p className="mt-1 text-2xl font-bold text-[#19285f]">{labels[order.status]}</p></div><TrackingRefresh complete={order.status === 'completed'} /></div><div className="mt-6 grid gap-4 border-t border-slate-200 pt-5 sm:grid-cols-2"><p><span className="block text-sm text-slate-500">Quantity</span>{order.quantity}</p><p><span className="block text-sm text-slate-500">Total</span>{money.format(order.totalAmount)}</p><p><span className="block text-sm text-slate-500">Branch</span>{order.branchAddress}</p><p><span className="block text-sm text-slate-500">Estimated ready time</span>{order.estimate?.status === 'available' ? `${date(order.estimate.earliestReadyAt)} - ${date(order.estimate.latestReadyAt)}` : 'Being calculated; please check again shortly'}</p></div></section>{claim ? <ClaimTokenCard token={claim.token} qrDataUrl={claim.qrDataUrl} /> : order.status === 'ready_for_claiming' ? <section className="rounded-2xl border border-amber-200 bg-amber-50 p-6"><h2 className="text-xl font-bold text-amber-950">Claim credential unavailable</h2><p className="mt-2 text-amber-900">Please ask branch staff for assistance. SwiftPress will not create or replace a credential from this page.</p></section> : null}<section className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-7"><h2 className="text-xl font-bold text-[#19285f]">Progress</h2><ol className="mt-4 space-y-4">{order.history.map((entry, index) => <li key={`${entry.changedAt}-${index}`} className="border-l-2 border-teal-600 pl-4"><p className="font-semibold text-slate-900">{labels[entry.toStatus as keyof typeof labels] ?? guestDisplayLabel(entry.toStatus)}</p><p className="text-sm text-slate-500">{date(entry.changedAt)}</p></li>)}</ol></section><p className="text-sm text-slate-600">Keep your order reference and this device available when coordinating with the branch. Displaying a credential does not release the order; authorized staff must verify it.</p></div></main>
}
