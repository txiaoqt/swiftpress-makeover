import Link from 'next/link'
import { notFound } from 'next/navigation'

import { SecureArtifactPreview } from '../../../../components/order/secure-artifact-preview'
import { TarpaulinInstructions } from '../../../../components/order/tarpaulin-instructions'
import { StandardOrderAction } from '../../../../components/staff/standard-order-action'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { parseTarpaulinQueue, tarpaulinRevisionUrl, tarpaulinUuid } from '../../../../lib/order/registered-customer-tarpaulin'
import { readableOrderStatus } from '../../../../lib/order/registered-customer-orders'
import { formatStaffDate } from '../../../../lib/staff/branch-admin-workspace'
import { markTarpaulinReadyAction, startTarpaulinOrderAction, uploadTarpaulinRevisionAction } from '../actions'

export default async function TarpaulinOrderPage({ params }: { params: Promise<{ orderId: string }> }) {
  const { orderId } = await params
  if (!tarpaulinUuid.test(orderId)) notFound()
  const { supabase } = await requireBranchAdmin()
  const result = await supabase.rpc('get_branch_tarpaulin_queue')
  const orders = result.error ? null : parseTarpaulinQueue(result.data)
  if (!orders) throw new Error('SwiftPress could not load the Tarpaulin order.')
  const order = orders.find((item) => item.id === orderId)
  if (!order) notFound()
  const artwork = order.artwork
  const inventoryReady = order.inventory.every((item) => item.sufficient)

  return <main className="min-h-screen min-w-0 bg-slate-50 px-4 py-8 sm:px-8"><div className="mx-auto min-w-0 max-w-6xl">
    <Link href="/staff/tarpaulin" className="inline-flex min-h-11 items-center font-bold text-blue-700 hover:underline">← Tarpaulin Queue</Link>
    <header className="mt-3 min-w-0 rounded-2xl bg-[#123f5b] p-6 text-white sm:p-8"><div className="flex flex-wrap items-start justify-between gap-4"><div className="min-w-0"><p className="text-sm font-bold uppercase tracking-[0.16em] text-blue-200">Tarpaulin production</p><h1 className="mt-2 break-all text-3xl font-bold">{order.order_reference}</h1><p className="mt-2 break-words text-blue-100">{order.customer_name}{order.position ? ` · Queue #${order.position}` : ''}</p></div><span className="rounded-full bg-white/10 px-3 py-1 text-sm font-bold">{readableOrderStatus(order.status)}</span></div></header>
    <div className="mt-6 grid min-w-0 gap-5 xl:grid-cols-[minmax(0,1fr)_minmax(18rem,24rem)]">
      <div className="min-w-0 space-y-5">
        <section className="min-w-0 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6"><h2 className="text-xl font-bold text-[#19285f]">Production instructions</h2><div className="mt-4"><TarpaulinInstructions configuration={artwork.configuration} /></div><SecureArtifactPreview fileId={artwork.file_id} fileName={artwork.original_file_name} orderId={order.id} mimeType={artwork.source_mime_type} /></section>
        {artwork.configuration.layout_design ? <section className="min-w-0 rounded-2xl border border-violet-200 bg-violet-50 p-5 shadow-sm"><h2 className="text-xl font-bold text-violet-950">Current revision</h2>{artwork.version && artwork.revision_file_name && artwork.revision_mime_type ? <><p className="mt-2 break-words">Version {artwork.version} · {artwork.revision_file_name} · {artwork.approved_at ? 'Customer approved' : artwork.changes_requested_at ? 'Changes requested' : 'Awaiting customer review'}</p><SecureArtifactPreview fileId={artwork.file_id} fileName={artwork.revision_file_name} mimeType={artwork.revision_mime_type} revisionUrl={tarpaulinRevisionUrl(artwork)} /></> : <p className="mt-2 text-sm">Upload the first production revision for customer review.</p>}{artwork.change_request ? <div className="mt-4 rounded-xl border border-amber-300 bg-amber-50 p-4 text-amber-950"><p className="font-bold">Customer requested changes</p><p className="mt-1 whitespace-pre-wrap break-words text-sm">{artwork.change_request}</p></div> : null}{!artwork.approved_at && order.status === 'confirmed' ? <form action={uploadTarpaulinRevisionAction} className="mt-4 flex flex-col gap-3 sm:flex-row sm:items-end"><input type="hidden" name="order_id" value={order.id} /><input type="hidden" name="expected_version" value={artwork.version} /><label className="min-w-0 flex-1 font-semibold">Validated PDF, PNG, JPG, or JPEG<input name="revision" type="file" accept=".pdf,.png,.jpg,.jpeg,application/pdf,image/png,image/jpeg" required className="mt-2 block min-h-11 w-full min-w-0 rounded-lg bg-white p-2" /></label><button className="min-h-11 rounded-lg bg-violet-700 px-5 font-semibold text-white">{artwork.version ? 'Upload Replacement' : 'Upload Revision'}</button></form> : null}</section> : null}
      </div>
      <aside className="min-w-0 space-y-5">
        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm"><h2 className="font-bold text-[#19285f]">Inventory readiness</h2><ul className="mt-3 space-y-2">{order.inventory.map((item) => <li key={item.code} className={`break-words rounded-lg p-3 text-sm ${item.sufficient ? 'bg-emerald-50 text-emerald-950' : 'bg-red-50 text-red-950'}`}>{item.code}: {item.required_units} required / {item.available_units} available</li>)}</ul></section>
        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm"><h2 className="font-bold text-[#19285f]">Production window</h2><p className="mt-3 text-sm text-slate-700">{order.estimate.status === 'available' && order.estimate.earliest_ready_at ? `${formatStaffDate(order.estimate.earliest_ready_at)} to ${formatStaffDate(order.estimate.latest_ready_at ?? order.estimate.earliest_ready_at)}` : order.estimate.unavailable_reason ?? 'Unavailable'}</p></section>
        <section className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm"><h2 className="font-bold text-[#19285f]">Next action</h2><div className="mt-4">{order.status === 'confirmed' ? artwork.production_ready && inventoryReady ? <StandardOrderAction action={startTarpaulinOrderAction} orderId={order.id} serviceCode="tarpaulin_printing" label="Start Processing" /> : <p className="rounded-lg bg-amber-50 p-4 text-sm text-amber-950">Continue the artwork review or inventory preparation before production can start.</p> : order.status === 'processing' ? <StandardOrderAction action={markTarpaulinReadyAction} orderId={order.id} serviceCode="tarpaulin_printing" label="Mark Ready for Claiming" tone="teal" /> : <Link href="/staff/order-verification" className="inline-flex min-h-11 items-center rounded-lg bg-[#315fdc] px-5 font-bold text-white">Verify &amp; Release</Link>}</div></section>
      </aside>
    </div>
  </div></main>
}
