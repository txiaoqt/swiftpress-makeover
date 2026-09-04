import Link from 'next/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { photoAddOnLabel, type PhotoAddOnCode } from '../../../lib/order/registered-customer-photo-print'
import { isRecord, readableOrderStatus } from '../../../lib/order/registered-customer-orders'
import { markPhotoPrintReadyAction, releasePhotoPrintOrderAction, startPhotoPrintOrderAction } from './actions'

type PhotoQueueOrder = {
  id: string; order_reference: string; customer_name: string; status: string; quantity: number
  position: number | null; earliest_ready_at: string | null
  photo_configuration: {
    mode: 'package' | 'loose_print'; option_name: string; dimensions: string; sets_or_pieces: number
    components: Array<{ size_code: string; display_name: string; quantity: number; total_quantity: number }>
    total_physical_pieces: number; material_display_name: string; white_background_required: boolean
    selected_add_ons: PhotoAddOnCode[]; name_to_display: string | null
  }
  file: { id: string; original_file_name: string }
}

function parseQueue(value: unknown): PhotoQueueOrder[] {
  if (!Array.isArray(value)) return []
  return value.filter(isRecord).filter((row) => typeof row.id === 'string' && typeof row.order_reference === 'string' && isRecord(row.photo_configuration) && isRecord(row.file)) as unknown as PhotoQueueOrder[]
}

export default async function PhotoPrintOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_photo_print_queue')
  if (error) throw new Error('SwiftPress could not load the Photo Print queue')
  const orders = parseQueue(data)
  return <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8"><div className="mx-auto max-w-6xl">
    <header className="rounded-2xl bg-[#123f5b] p-6 text-white sm:p-8"><div className="flex flex-wrap items-start justify-between gap-4"><div><p className="text-sm font-bold uppercase tracking-[0.18em] text-blue-200">Assigned branch operations</p><h1 className="mt-2 text-3xl font-bold">Photo Print Orders</h1><p className="mt-2 max-w-3xl text-blue-100">Use the locked human-readable instructions and securely download the original customer photo for production.</p></div><Link href="/staff/inventory" className="rounded-lg border border-blue-200 px-4 py-3 text-sm font-semibold hover:bg-white/10">Inventory</Link></div><nav aria-label="Standard queue service" className="mt-6 grid gap-2 sm:grid-cols-4">{([{ code: 'bw', label: 'B&W Print', href: '/staff/bw-print' }, { code: 'color', label: 'Colored Print', href: '/staff/colored-print' }, { code: 'book', label: 'Book Binding', href: '/staff/book-binding' }, { code: 'photo', label: 'Photo Print', href: '/staff/photo-print' }] as const).map((item) => <Link key={item.code} href={item.href} aria-current={item.code === 'photo' ? 'page' : undefined} className={`rounded-lg border px-4 py-3 text-center text-sm font-semibold ${item.code === 'photo' ? 'border-white bg-white text-[#123f5b]' : 'border-blue-200 hover:bg-white/10'}`}>{item.label}</Link>)}</nav></header>
    <section className="mt-7 space-y-4" aria-labelledby="photo-queue-heading"><h2 id="photo-queue-heading" className="text-2xl font-bold text-[#19285f]">Active orders</h2>
      {orders.length === 0 ? <p className="rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-600">No active Photo Print orders.</p> : orders.map((order) => {
        const photo = order.photo_configuration
        return <article key={order.id} className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6"><div className="flex flex-wrap items-start justify-between gap-4"><div><div className="flex flex-wrap items-center gap-3"><h3 className="text-xl font-bold text-[#19285f]">{order.order_reference}</h3><span className="rounded-full bg-blue-100 px-3 py-1 text-xs font-bold text-blue-900">{readableOrderStatus(order.status)}</span></div><p className="mt-2 text-slate-600">{order.customer_name}{order.position ? ` · Queue #${order.position}` : ''}</p></div>{order.earliest_ready_at ? <p className="text-sm text-slate-500">ETC {new Date(order.earliest_ready_at).toLocaleString('en-PH')}</p> : null}</div>
          <section className="mt-5 rounded-xl bg-[#edf0ff] p-5" aria-label="Production instructions"><h4 className="font-bold text-[#19285f]">Production instructions</h4><dl className="mt-3 grid gap-3 sm:grid-cols-2"><div><dt className="text-sm text-slate-500">{photo.mode === 'package' ? 'Package' : 'Size'}</dt><dd className="font-semibold">{photo.option_name}{photo.mode === 'loose_print' ? ` — ${photo.dimensions}` : ''}</dd></div><div><dt className="text-sm text-slate-500">{photo.mode === 'package' ? 'Sets' : 'Pieces'}</dt><dd className="font-semibold">{photo.sets_or_pieces}</dd></div><div><dt className="text-sm text-slate-500">Material</dt><dd className="font-semibold">{photo.material_display_name}</dd></div>{photo.mode === 'package' ? <div><dt className="text-sm text-slate-500">White Background</dt><dd className="font-semibold">Required</dd></div> : null}</dl>
          {photo.components.length ? <ul className="mt-4 space-y-1 text-sm">{photo.components.map((component) => <li key={component.size_code}><strong>{component.display_name}:</strong> {component.total_quantity} pieces total ({component.quantity} per set)</li>)}<li><strong>Total physical output:</strong> {photo.total_physical_pieces} pieces</li></ul> : null}
          {photo.mode === 'package' ? <div className="mt-4 text-sm"><p><strong>Add-ons:</strong> {photo.selected_add_ons.length ? photo.selected_add_ons.map(photoAddOnLabel).join(', ') : 'None'}</p>{photo.name_to_display !== null ? <p className="mt-1"><strong>Name to Display:</strong> {photo.name_to_display}</p> : null}</div> : null}
          <a href={`/api/photo-original/${order.file.id}?orderId=${order.id}`} className="mt-5 inline-flex min-h-11 items-center rounded-lg bg-white px-4 py-2 font-semibold text-[#315fdc] shadow-sm hover:bg-blue-50">Download Original Photo</a></section>
          <div className="mt-5 border-t border-slate-200 pt-5">{order.status === 'confirmed' ? <form action={startPhotoPrintOrderAction}><input type="hidden" name="order_id" value={order.id} /><button className="min-h-11 rounded-lg bg-[#315fdc] px-5 font-semibold text-white">Start Processing</button></form> : order.status === 'processing' ? <form action={markPhotoPrintReadyAction}><input type="hidden" name="order_id" value={order.id} /><button className="min-h-11 rounded-lg bg-teal-700 px-5 font-semibold text-white">Mark Ready for Claiming</button></form> : order.status === 'ready_for_claiming' ? <form action={releasePhotoPrintOrderAction} className="flex flex-col gap-3 sm:flex-row sm:items-end"><input type="hidden" name="order_id" value={order.id} /><label className="flex-1 text-sm font-semibold">Scan claim QR or enter PIN<input name="claim_token" autoComplete="off" required className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-4 font-mono" /></label><button className="min-h-11 rounded-lg bg-emerald-700 px-5 font-semibold text-white">Verify and Release</button></form> : null}</div>
        </article>
      })}
    </section>
  </div></main>
}
