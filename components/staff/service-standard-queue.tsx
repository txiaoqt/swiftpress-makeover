import Link from 'next/link'

import { readableOrderStatus } from '../../lib/order/registered-customer-orders'
import { CanonicalPdfPreview } from '../order/canonical-pdf-preview'

export type StandardQueueOrder = {
  id: string
  order_reference: string
  customer_name: string
  status: string
  quantity: number
  total_pages: number
  printable_pages?: number | null
  blank_pages?: number | null
  paper_size?: string
  paper_stock_display_name?: string | null
  position: number | null
  earliest_ready_at: string | null
  canonical_files?: Array<{ id: string; original_file_name: string }>
}

type QueueAction = (formData: FormData) => Promise<void>

export function ServiceStandardQueue({ serviceName, serviceCode, description, orders, startAction, readyAction, releaseAction }: {
  serviceName: string
  serviceCode: 'bw_print' | 'colored_print' | 'book_binding' | 'photo_print'
  description: string
  orders: StandardQueueOrder[]
  startAction: QueueAction
  readyAction: QueueAction
  releaseAction: QueueAction
}) {
  return <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8"><div className="mx-auto max-w-6xl">
    <header className="rounded-2xl bg-[#123f5b] p-6 text-white sm:p-8"><div className="flex flex-wrap items-start justify-between gap-4"><div><p className="text-sm font-bold uppercase tracking-[0.18em] text-blue-200">Assigned branch operations</p><h1 className="mt-2 text-3xl font-bold">Orders</h1><p className="mt-2 max-w-3xl text-blue-100">{description}</p></div><Link href="/staff/inventory" className="rounded-lg border border-blue-200 px-4 py-3 text-sm font-semibold hover:bg-white/10">Inventory</Link></div><nav aria-label="Standard queue service" className="mt-6 grid gap-2 sm:grid-cols-4">{([{ code: 'bw_print', label: 'B&W Print', href: '/staff/bw-print' }, { code: 'colored_print', label: 'Colored Print', href: '/staff/colored-print' }, { code: 'book_binding', label: 'Book Binding', href: '/staff/book-binding' }, { code: 'photo_print', label: 'Photo Print', href: '/staff/photo-print' }] as const).map((item) => <Link key={item.code} href={item.href} aria-current={item.code === serviceCode ? 'page' : undefined} className={`rounded-lg border px-4 py-3 text-center text-sm font-semibold transition focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b] ${item.code === serviceCode ? 'border-teal-200 bg-[#dff3f0] shadow-sm' : 'border-blue-200 bg-white/5 hover:border-white/70 hover:bg-white/15'}`}><span className={item.code === serviceCode ? 'text-[#123f5b]' : 'text-white'}>{item.label}</span></Link>)}</nav></header>
    <section className="mt-7 space-y-4" aria-labelledby="standard-queue-heading"><h2 id="standard-queue-heading" className="text-2xl font-bold text-[#19285f]">Active orders</h2>
      {orders.length === 0 ? <p className="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-600">No active {serviceName} orders.</p> : orders.map((order) => <article key={order.id} className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6"><div className="flex flex-wrap items-start justify-between gap-4"><div><div className="flex flex-wrap items-center gap-3"><h3 className="text-xl font-bold text-[#19285f]">{order.order_reference}</h3><span className="rounded-full bg-blue-100 px-3 py-1 text-xs font-bold text-blue-900">{readableOrderStatus(order.status)}</span></div><p className="mt-2 text-slate-600">{order.customer_name} - {typeof order.printable_pages === 'number' ? `Source pages: ${order.total_pages} - Printable pages: ${order.printable_pages} - Blank pages skipped: ${order.blank_pages ?? 0}` : order.printable_pages === null ? `Source pages: ${order.total_pages} - Production page count unavailable — do not print` : `${order.total_pages} pages`} - {order.quantity} copies{order.paper_size ? ` - ${order.paper_size.toUpperCase()}` : ''}{order.paper_stock_display_name ? ` - ${order.paper_stock_display_name}` : ''}{order.position ? ` - Queue #${order.position}` : ''}</p></div>{order.earliest_ready_at ? <p className="text-sm text-slate-500">ETC {new Date(order.earliest_ready_at).toLocaleString('en-PH')}</p> : null}</div>
        <div className="mt-5 border-t border-slate-200 pt-5"><div className="mb-4 space-y-4">{order.canonical_files?.map((file) => <CanonicalPdfPreview key={file.id} fileId={file.id} fileName={file.original_file_name} orderId={order.id} variant="staff" />)}</div>{order.status === 'confirmed' ? <form action={startAction}><input type="hidden" name="order_id" value={order.id} /><button className="min-h-11 rounded-lg bg-[#315fdc] px-5 font-semibold text-white hover:bg-[#243b81]">Start Processing</button></form> : order.status === 'processing' ? <form action={readyAction}><input type="hidden" name="order_id" value={order.id} /><button className="min-h-11 rounded-lg bg-teal-700 px-5 font-semibold text-white hover:bg-teal-800">Mark Ready for Claiming</button></form> : order.status === 'ready_for_claiming' ? <form action={releaseAction} className="flex flex-col gap-3 sm:flex-row sm:items-end"><input type="hidden" name="order_id" value={order.id} /><label className="flex-1 text-sm font-semibold text-slate-800">Scan claim QR or enter PIN<input name="claim_token" autoComplete="off" required placeholder="QR payload or 6-8 digit PIN" className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-4 font-mono" /></label><button className="min-h-11 rounded-lg bg-emerald-700 px-5 font-semibold text-white hover:bg-emerald-800">Verify and Release</button></form> : null}</div>
      </article>)}
    </section>
  </div></main>
}
