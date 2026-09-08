import Link from 'next/link'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { parseTarpaulinQueue, tarpaulinRevisionUrl } from '../../../lib/order/registered-customer-tarpaulin'
import { readableOrderStatus } from '../../../lib/order/registered-customer-orders'
import { SecureArtifactPreview } from '../../../components/order/secure-artifact-preview'
import { TarpaulinInstructions } from '../../../components/order/tarpaulin-instructions'
import { markTarpaulinReadyAction, releaseTarpaulinOrderAction, startTarpaulinOrderAction, uploadTarpaulinRevisionAction } from './actions'

export default async function TarpaulinOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const result = await supabase.rpc('get_branch_tarpaulin_queue')
  const orders = result.error ? null : parseTarpaulinQueue(result.data)
  if (!orders) throw new Error('SwiftPress could not load the Tarpaulin queue.')
  return <main className="min-h-screen bg-slate-50 px-5 py-8 sm:px-8"><div className="mx-auto max-w-6xl">
    <header className="rounded-2xl bg-[#123f5b] p-6 text-white sm:p-8"><div className="flex flex-wrap items-start justify-between gap-4"><div><p className="text-sm font-bold uppercase tracking-[0.18em] text-blue-200">Assigned branch operations</p><h1 className="mt-2 text-3xl font-bold">Tarpaulin Queue</h1><p className="mt-2 text-blue-100">Manage the dedicated lane, production artwork, and secure release.</p></div><Link href="/staff/inventory" className="inline-flex min-h-11 shrink-0 items-center justify-center self-start rounded-lg border border-blue-200 px-4 py-2.5 text-sm font-semibold transition hover:border-white/70 hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]">Inventory</Link></div></header>
    <section className="mt-7 space-y-5"><h2 className="text-2xl font-bold text-[#19285f]">Active orders</h2>
      {!orders.length ? <p className="rounded-xl border border-dashed bg-white p-8 text-center text-slate-600">No active Tarpaulin orders.</p> : orders.map((order) => {
        const artwork = order.artwork; const layout = artwork.configuration.layout_design
        const substate = !layout ? 'Print-ready artwork' : artwork.approved_at ? 'Artwork approved — ready for production' : artwork.version ? 'Artwork approval required' : 'Staff preparing revised artwork'
        return <article key={order.id} className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7">
          <div className="flex flex-wrap justify-between gap-4"><div><h3 className="text-xl font-bold text-[#19285f]">{order.order_reference}</h3><p className="mt-1 text-slate-600">{order.customer_name}{order.position ? ` · Queue #${order.position}` : ''}</p></div><div className="text-right"><p className="font-semibold">{readableOrderStatus(order.status)}</p><p className="text-sm text-slate-500">{substate}</p></div></div>
          <section className="mt-5 rounded-xl bg-[#edf0ff] p-5"><h4 className="font-bold text-[#19285f]">Production instructions</h4><div className="mt-4"><TarpaulinInstructions configuration={artwork.configuration} /></div>
            <SecureArtifactPreview fileId={artwork.file_id} fileName={artwork.original_file_name} orderId={order.id} mimeType={artwork.source_mime_type} />
          </section>
          {layout ? <section className="mt-5 rounded-xl border border-violet-200 bg-violet-50 p-5"><h4 className="font-bold text-violet-950">Staff revision</h4>
            {artwork.version && artwork.revision_file_name && artwork.revision_mime_type ? <><p className="mt-2">Version {artwork.version} · {artwork.revision_file_name} · {artwork.approved_at ? 'Customer approved' : 'Awaiting customer approval'}</p><SecureArtifactPreview fileId={artwork.file_id} fileName={artwork.revision_file_name} mimeType={artwork.revision_mime_type} revisionUrl={tarpaulinRevisionUrl(artwork)} /></> : <p className="mt-2 text-sm">Upload the first production revision for customer review.</p>}
            {!artwork.approved_at && order.status === 'confirmed' ? <form action={uploadTarpaulinRevisionAction} className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-end"><input type="hidden" name="order_id" value={order.id} /><input type="hidden" name="expected_version" value={artwork.version} /><label className="flex-1 font-semibold">Validated PDF, PNG, JPG, or JPEG<input name="revision" type="file" accept=".pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg" required className="mt-2 block min-h-11 w-full rounded-lg bg-white p-2" /></label><button className="min-h-11 rounded-lg bg-violet-700 px-5 font-semibold text-white">{artwork.version ? 'Replace Revision' : 'Upload Revision'}</button></form> : null}
          </section> : null}
          <section className="mt-5"><h4 className="font-bold text-[#19285f]">Inventory readiness</h4><ul className="mt-2 grid gap-2 sm:grid-cols-2">{order.inventory.map((i) => <li key={i.code} className={`rounded-lg p-3 text-sm ${i.sufficient ? 'bg-emerald-50 text-emerald-950' : 'bg-red-50 text-red-950'}`}>{i.code}: {i.required_units} required / {i.available_units} available</li>)}</ul></section>
          <p className="mt-4 text-sm text-slate-600">Production window: {order.estimate.status === 'available' && order.estimate.earliest_ready_at ? `${new Date(order.estimate.earliest_ready_at).toLocaleString('en-PH')} to ${new Date(order.estimate.latest_ready_at ?? order.estimate.earliest_ready_at).toLocaleString('en-PH')}` : order.estimate.unavailable_reason ?? 'Unavailable'}</p>
          <div className="mt-5 border-t pt-5">{order.status === 'confirmed' ? <form action={startTarpaulinOrderAction}><input type="hidden" name="order_id" value={order.id} /><button disabled={!artwork.production_ready || order.inventory.some((i) => !i.sufficient)} className="min-h-11 rounded-lg bg-[#315fdc] px-5 font-semibold text-white disabled:opacity-50">Start Processing</button></form> : order.status === 'processing' ? <form action={markTarpaulinReadyAction}><input type="hidden" name="order_id" value={order.id} /><button className="min-h-11 rounded-lg bg-teal-700 px-5 font-semibold text-white">Mark Ready for Claiming</button></form> : order.status === 'ready_for_claiming' ? <form action={releaseTarpaulinOrderAction} className="flex flex-col gap-3 sm:flex-row sm:items-end"><input type="hidden" name="order_id" value={order.id} /><label className="flex-1 font-semibold">Scan claim QR or enter PIN<input name="claim_token" required autoComplete="off" className="mt-2 min-h-11 w-full rounded-lg border px-4 font-mono" /></label><button className="min-h-11 rounded-lg bg-emerald-700 px-5 font-semibold text-white">Verify and Release</button></form> : null}</div>
        </article>
      })}
    </section></div></main>
}
