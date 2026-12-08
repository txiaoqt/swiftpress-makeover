import { formatOrderDate } from '../../../lib/presentation/order-date'
import { getFileAvailability } from '../../../lib/files/availability'
import { FileAvailabilityControls } from '../../../components/order/file-availability'
import { readFinancialState } from '../../../lib/payments/mr08-financial-reader'
import { FinancialSummary } from '../../../components/order/financial-summary'
import { FinancialActions } from '../../../components/order/financial-actions'
import { BulkOrderBadge } from '../../../components/order/bulk-order-badge'
import Link from 'next/link'
import { notFound } from 'next/navigation'
import QRCode from 'qrcode'

import { CustomerHeader } from '../../../components/layout/customer-notification-header'
import { CanonicalPdfPreview } from '../../../components/order/canonical-pdf-preview'
import { requireRegisteredCustomer } from '../../../lib/auth/registered-customer'
import { formatPhp } from '../../../lib/order/registered-customer-book-binding-cost'
import { parseCustomerOrderDetail, readableOrderStatus, isRecord } from '../../../lib/order/registered-customer-orders'
import { ClaimTokenCard } from './claim-token-card'
import { coloredPageBusinessLabel, coloredPageContentLabel } from '../../../lib/order/registered-customer-colored-print'
import { photoAddOnLabel } from '../../../lib/order/registered-customer-photo-print'
import { parseTarpaulinArtwork, tarpaulinRevisionUrl } from '../../../lib/order/registered-customer-tarpaulin'
import { SecureArtifactPreview } from '../../../components/order/secure-artifact-preview'
import { TarpaulinInstructions } from '../../../components/order/tarpaulin-instructions'
import { approveTarpaulinRevisionAction, requestTarpaulinRevisionChangesAction } from './tarpaulin-actions'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

function throwOrderDetailLoadError(reason: string, code?: string): never {
  console.error('Registered-Customer order detail load failed', {
    reason,
    code: code ?? null,
  })
  throw new Error('SwiftPress could not load the order details')
}

export default async function OrderDetailPage({
  params,
  searchParams,
}: {
  params: Promise<{ orderId: string }>
  searchParams: Promise<{ confirmed?: string }>
}) {
  const { orderId } = await params
  const query = await searchParams
  if (!uuidPattern.test(orderId)) notFound()
  const { supabase } = await requireRegisteredCustomer()
  const { data, error } = await supabase.rpc('get_registered_customer_order_detail', { p_order_id: orderId })
  if (error?.code === 'P0002') notFound()
  if (error) throwOrderDetailLoadError('rpc_error', error.code)
  const order = parseCustomerOrderDetail(data)
  if (!order) throwOrderDetailLoadError('response_contract_rejected')

  const [fileAvailability, financial] = await Promise.all([
    getFileAvailability(order.files.map((file) => file.id)),
    readFinancialState(supabase,orderId,'order'),
  ])

  let claim: { token: string; qrDataUrl: string } | null = null
  if (order.status === 'ready_for_claiming' && (!financial || financial.settled && !financial.closed_at)) {
    const { data: tokenData, error: tokenError } = await supabase.rpc('get_registered_customer_claim_token', { p_order_id: orderId })
    if (!tokenError && isRecord(tokenData) && typeof tokenData.token === 'string') {
      claim = {
        token: tokenData.token,
        qrDataUrl: await QRCode.toDataURL(JSON.stringify({ order_id: order.id, token: tokenData.token }), { margin: 1, width: 256, errorCorrectionLevel: 'M' }),
      }
    }
  }

  const stages = ['confirmed', 'processing', 'ready_for_claiming', 'completed']
  const currentIndex = stages.indexOf(order.status)
  const photo = order.photo_configuration
  const tarpaulin = order.tarpaulin_configuration
  const artworkResponse = tarpaulin && !financial?.closed_at ? await supabase.rpc('get_tarpaulin_order_artwork', { p_order_id: order.id }) : null
  const artwork = artworkResponse && !artworkResponse.error ? parseTarpaulinArtwork(artworkResponse.data) : null
  if (tarpaulin && !financial?.closed_at && !artwork) throwOrderDetailLoadError('tarpaulin_artwork_contract_rejected', artworkResponse?.error?.code)

  return (
    <>
      <CustomerHeader variant="dashboard" />
      <main className="min-h-screen bg-white px-5 py-8 sm:px-8">
        <div className="mx-auto max-w-7xl">
          <Link href="/orders" className="inline-flex min-h-11 items-center text-sm font-semibold text-[#315fdc] hover:underline">← Return to Orders</Link>
          {query.confirmed === '1' ? <section role="status" className="mt-4 rounded-2xl border border-emerald-200 bg-emerald-50 p-5 text-emerald-950"><h2 className="text-xl font-bold">Order successfully placed.</h2><p className="mt-1">Your verified GCash payment was recorded and the order is now Confirmed in the {tarpaulin ? 'Tarpaulin' : 'Standard'} queue.</p></section> : null}
          <div className="mt-4 flex flex-wrap items-center gap-4"><h1 className="min-w-0 text-3xl font-bold text-[#19285f] [overflow-wrap:anywhere] sm:text-5xl">{order.order_reference}</h1><BulkOrderBadge type="registered" service={order.service_code} quantity={order.quantity}/><span className={`rounded-full px-3 py-1 text-xs font-bold ${financial?.closed_at ? 'bg-red-100 text-red-950' : order.status === 'pending' ? 'bg-amber-100 text-amber-950' : order.status === 'confirmed' || order.status === 'processing' ? 'bg-blue-100 text-blue-950' : order.status === 'ready_for_claiming' ? 'bg-emerald-100 text-emerald-950' : order.status === 'completed' ? 'bg-slate-200 text-slate-800' : ['cancelled', 'rejected', 'failed'].includes(order.status) ? 'bg-red-100 text-red-950' : 'bg-slate-200 text-slate-800'}`}>{financial?.closed_at ? 'Cancelled — Not Fulfilled' : readableOrderStatus(order.status)}</span></div>
          <p className="mt-2 text-lg text-slate-500">{photo ? `${order.service_display_name} · ${photo.option_name} · ${photo.sets_or_pieces} ${photo.quantity_label.toLowerCase()} · ${photo.total_physical_pieces} pieces` : tarpaulin ? `${order.service_display_name} · ${tarpaulin.requested_width_ft} × ${tarpaulin.requested_height_ft} ft · ${tarpaulin.quantity} piece(s)` : `${order.service_display_name} · ${order.total_pages} source pages${typeof order.printable_pages === 'number' ? ` · ${order.printable_pages} printable` : ''} · ${order.quantity} copies`}</p>

          <p className="mt-2 text-sm text-slate-500">Created (Philippine time): <time dateTime={order.created_at}>{formatOrderDate(order.created_at)}</time></p>
          {financial ? <><FinancialSummary state={financial}/><FinancialActions state={financial} role="customer"/></> : null}
          <div className="mt-7 space-y-5">
            <div className="grid gap-5 lg:grid-cols-2">
              <section className="rounded-2xl border border-slate-200 p-5 shadow-sm sm:p-7">
                <h2 className="text-xl font-bold">Order Status</h2>
                <ol className="mt-6 grid grid-cols-4 gap-2">
                  {!financial?.closed_at && stages.map((stage, index) => <li key={stage} className="text-center"><span className={`mx-auto flex size-8 items-center justify-center rounded-full text-sm font-bold text-white ${index <= currentIndex ? 'bg-[#315fdc]' : 'bg-slate-300'}`}>{index < currentIndex ? '✓' : index + 1}</span><p className="mt-2 text-xs text-slate-600">{readableOrderStatus(stage)}</p></li>)}
                </ol>
                <div className={`mt-7 rounded-xl border p-4 ${order.estimate?.earliest_ready_at ? 'border-blue-200 bg-blue-50 text-blue-950' : order.status === 'ready_for_claiming' || order.status === 'completed' ? 'border-slate-200 bg-slate-50 text-slate-700' : order.estimate?.unavailable_reason ? 'border-amber-300 bg-amber-50 text-amber-950' : 'border-slate-200 bg-slate-50 text-slate-700'}`}><p className="text-sm text-slate-500">Estimated completion</p><p className="mt-1 font-semibold">{financial?.closed_at ? 'Cancelled — Not Fulfilled; no future production or release.' : order.estimate?.earliest_ready_at ? `${new Date(order.estimate.earliest_ready_at).toLocaleString('en-PH', { timeZone: 'Asia/Manila' })}${order.estimate.latest_ready_at && order.estimate.latest_ready_at !== order.estimate.earliest_ready_at ? ` to ${new Date(order.estimate.latest_ready_at).toLocaleString('en-PH', { timeZone: 'Asia/Manila' })}` : ''}` : order.status === 'ready_for_claiming' || order.status === 'completed' ? 'Production complete' : order.estimate?.unavailable_reason ?? 'Estimate unavailable'}</p></div>
              </section>

              <section className="rounded-2xl border border-slate-200 p-5 shadow-sm sm:p-7">
                <h2 className="text-xl font-bold">Cost Summary</h2>
                <dl className="mt-5 space-y-3"><div className="flex justify-between gap-4"><dt>Service</dt><dd className="text-right font-bold">{order.service_display_name}</dd></div><div className="flex justify-between gap-4"><dt>Shop Branch</dt><dd className="min-w-0 text-right font-bold [overflow-wrap:anywhere]">{order.branch_name}</dd></div>{photo ? <><div className="flex justify-between"><dt>{photo.mode === 'package' ? 'Package' : 'Size'}</dt><dd className="font-bold">{photo.option_name}</dd></div><div className="flex justify-between"><dt>{photo.quantity_label}</dt><dd className="font-bold">{photo.sets_or_pieces}</dd></div><div className="flex justify-between"><dt>Total Pieces</dt><dd className="font-bold">{photo.total_physical_pieces}</dd></div><div className="flex justify-between"><dt>Material</dt><dd className="font-bold">{photo.material_display_name}</dd></div>{photo.mode === 'package' ? <div className="flex justify-between"><dt>White Background</dt><dd className="font-bold">Required</dd></div> : null}</> : tarpaulin ? <><div className="flex justify-between"><dt>Size</dt><dd className="font-bold">{tarpaulin.requested_width_ft} × {tarpaulin.requested_height_ft} ft</dd></div><div className="flex justify-between"><dt>Material</dt><dd className="font-bold">{tarpaulin.material_name_snapshot}</dd></div><div className="flex justify-between"><dt>Quantity</dt><dd className="font-bold">{tarpaulin.quantity}</dd></div></> : <><div className="flex justify-between"><dt>Source Pages</dt><dd className="font-bold">{order.total_pages}</dd></div>{typeof order.printable_pages === 'number' ? <div className="flex justify-between"><dt>Printable Pages</dt><dd className="font-bold">{order.printable_pages}{order.blank_pages ? ` (${order.blank_pages} blank skipped)` : ''}</dd></div> : null}<div className="flex justify-between"><dt>Paper Size</dt><dd className="font-bold uppercase">{order.paper_size}</dd></div>{order.paper_stock_display_name ? <div className="flex justify-between"><dt>Paper Stock</dt><dd className="font-bold">{order.paper_stock_display_name}</dd></div> : null}</>}<div className="flex justify-between border-t pt-4 text-xl"><dt className="font-bold">Total</dt><dd className="font-bold text-[#19285f]">{formatPhp(Number(order.total_amount))}</dd></div></dl>
              </section>
            </div>

            <div className="grid min-w-0 gap-5 lg:grid-cols-[minmax(0,2fr)_minmax(16rem,1fr)]">
              <section className="min-w-0 rounded-2xl border border-slate-200 p-5 shadow-sm sm:p-7">
                <h2 className="text-xl font-bold">Order Contents</h2>
                <div className="mt-4 space-y-3">{order.files.map((file) => <div key={file.id} className="rounded-xl bg-[#edf0ff] p-4"><p className="font-semibold [overflow-wrap:anywhere]">{file.original_file_name}</p>{photo ? <FileAvailabilityControls state={fileAvailability.get(file.id)}><a href={`/api/photo-original/${file.id}?orderId=${order.id}`} className="mt-3 inline-flex min-h-11 items-center text-sm font-semibold text-[#315fdc] hover:underline">Download Original Photo</a></FileAvailabilityControls> : tarpaulin && artwork ? <FileAvailabilityControls state={fileAvailability.get(file.id)}><SecureArtifactPreview fileId={file.id} fileName={file.original_file_name} orderId={order.id} mimeType={artwork.source_mime_type} /></FileAvailabilityControls> : <><p className="mt-1 text-sm text-slate-500">{file.page_count} pages</p><FileAvailabilityControls state={fileAvailability.get(file.id)}><CanonicalPdfPreview fileId={file.id} fileName={file.original_file_name} orderId={order.id} /></FileAvailabilityControls></>}</div>)}</div>
                {photo?.mode === 'package' ? <div className="mt-4 rounded-xl border border-slate-200 p-4 text-sm"><p><strong>Package inclusion:</strong> {photo.components.map((item) => `${item.total_quantity} pieces of ${item.display_name}`).join(', ')}</p><p className="mt-2"><strong>Add-ons:</strong> {photo.selected_add_ons.length ? photo.selected_add_ons.map(photoAddOnLabel).join(', ') : 'None'}</p>{photo.name_to_display !== null ? <p className="mt-2"><strong>Name to Display:</strong> {photo.name_to_display}</p> : null}</div> : null}
                {tarpaulin ? <div className="mt-4 rounded-xl border border-slate-200 bg-white p-4"><TarpaulinInstructions configuration={tarpaulin} /></div> : null}
              </section>

              {claim ? <ClaimTokenCard token={claim.token} qrDataUrl={claim.qrDataUrl} /> : <section className="rounded-2xl border border-slate-200 bg-slate-50 p-7"><h2 className="text-xl font-bold">Claim Token</h2><p className="mt-4 text-slate-700">{financial?.closed_at ? 'This order is Cancelled — Not Fulfilled. Claiming is unavailable.' : order.status === 'completed' ? 'This order has been claimed and its credential is invalid.' : financial?.arrangement === 'installments' ? 'Your claim credential becomes available only when this order is Ready for Claiming and fully settled.' : 'Your claim token will appear here once the order is ready for pickup.'}</p></section>}
            </div>
            {tarpaulin?.layout_design && artwork ? <section className={`rounded-2xl border p-5 shadow-sm sm:p-7 ${artwork.approved_at ? 'border-blue-200 bg-blue-50 text-blue-950' : 'border-amber-300 bg-amber-50 text-amber-950'}`}><h2 className="text-xl font-bold">Revised production artwork</h2>
              {artwork.version && artwork.revision_file_name && artwork.revision_mime_type ? <><p className="mt-2">Version {artwork.version} · {artwork.approved_at ? 'Approved' : artwork.changes_requested_at ? 'Changes requested' : 'Review this revision before production can start.'}</p><FileAvailabilityControls state={fileAvailability.get(artwork.file_id)}><SecureArtifactPreview fileId={artwork.file_id} fileName={artwork.revision_file_name} mimeType={artwork.revision_mime_type} revisionUrl={tarpaulinRevisionUrl(artwork)} /></FileAvailabilityControls>
                {artwork.change_request ? <div className="mt-4 rounded-xl border border-amber-200 bg-amber-50 p-4 text-amber-950"><p className="font-bold">Your requested changes</p><p className="mt-1 whitespace-pre-wrap break-words text-sm">{artwork.change_request}</p></div> : null}
                {!artwork.approved_at && !artwork.changes_requested_at && artwork.revision_sha256_hex && order.status === 'confirmed' ? <div className="mt-4 flex flex-col gap-4 lg:flex-row lg:items-start"><form action={approveTarpaulinRevisionAction}><input type="hidden" name="order_id" value={order.id} /><input type="hidden" name="expected_version" value={artwork.version} /><input type="hidden" name="expected_sha256_hex" value={artwork.revision_sha256_hex} /><button className="min-h-12 rounded-xl bg-violet-700 px-5 font-semibold text-white focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-violet-500 focus-visible:ring-offset-2">Approve Revised Artwork</button></form><details className="w-full max-w-xl rounded-xl border border-amber-300 bg-white p-4"><summary className="order-disclosure cursor-pointer font-bold text-amber-900">Request Changes</summary><form action={requestTarpaulinRevisionChangesAction} className="mt-4"><input type="hidden" name="order_id" value={order.id} /><input type="hidden" name="expected_version" value={artwork.version} /><input type="hidden" name="expected_sha256_hex" value={artwork.revision_sha256_hex} /><label className="block text-sm font-semibold text-slate-900">Tell the shop what should be changed before you approve this artwork.<textarea name="change_request" required maxLength={1000} rows={5} className="mt-2 w-full rounded-lg border border-slate-300 p-3 focus:border-amber-600 focus:outline-none focus:ring-2 focus:ring-amber-200" /></label><button className="mt-3 min-h-11 rounded-lg border border-amber-700 bg-amber-50 px-4 font-bold text-amber-900 hover:bg-amber-100">Send Change Request</button></form></details></div> : null}</> : <p className="mt-3 text-amber-950">Staff is preparing revised artwork. Production remains blocked until you review and approve it.</p>}
            </section> : null}
          </div>
          {order.service_code === 'bw_print' && order.page_analyses.length > 0 ? <details className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7"><summary className="order-disclosure min-h-11 cursor-pointer content-center rounded-md px-2 text-xl font-bold text-[#19285f]">Per-page Analysis</summary><p className="mt-3 text-sm text-slate-600">This is the trusted analysis snapshot accepted before payment.</p><div className="mt-4 overflow-x-auto"><table className="w-full min-w-[720px] text-left text-sm"><thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">Page</th><th className="px-4 py-3">Analysis</th><th className="px-4 py-3">{order.page_analyses.every((page) => page.analysis_payload.algorithm_version === 'bw-printable-visual-v8') ? 'Base Price Coverage' : 'Coverage'}</th><th className="px-4 py-3">Visual</th><th className="px-4 py-3">Logo</th></tr></thead><tbody className="divide-y">{order.page_analyses.map((page) => <tr key={`${page.file_id}-${page.page_number}`}><td className="px-4 py-3">File {page.file_sequence} · Page {page.page_number}</td><td className="px-4 py-3">{page.analysis_payload.is_blank ? 'Blank' : page.analysis_payload.visual_only ? 'Scanned/Image-only' : page.tier_name}</td><td className="px-4 py-3">{Number(page.analysis_payload.commercial_coverage_pct ?? page.black_coverage_pct).toFixed(2)}%</td><td className="px-4 py-3">{page.analysis_payload.visual_content_state === 'DETECTED' ? `Visual surcharge applied (${Number(page.analysis_payload.visual_content_union_pct).toFixed(2)}%)` : 'No visual surcharge'}</td><td className="px-4 py-3">{page.analysis_payload.logo_state === 'DETECTED' ? page.analysis_payload.visual_only && page.analysis_payload.algorithm_version === 'bw-printable-visual-v8' ? 'Logo included in base price' : 'Logo surcharge applied' : 'No logo surcharge'}</td></tr>)}</tbody></table></div></details> : null}
          {order.service_code === 'colored_print' && order.page_analyses.length > 0 ? <details className="mt-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-7"><summary className="order-disclosure min-h-11 cursor-pointer content-center rounded-md px-2 text-xl font-bold text-[#19285f]">Per-page Analysis</summary><p className="mt-3 text-sm text-slate-600">This is the trusted pricing analysis snapshot accepted before payment.</p><div className="mt-4 overflow-x-auto"><table className="w-full min-w-[620px] text-left text-sm"><thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">Page</th><th className="px-4 py-3">Analysis</th><th className="px-4 py-3">Color Coverage</th><th className="px-4 py-3">Pricing</th></tr></thead><tbody className="divide-y">{order.page_analyses.map((page) => { const classification = page.analysis_payload.page_classification ?? (page.analysis_payload.is_blank ? 'BLANK' : 'ACTUAL_COLOR'); const pricingCoverage = Number(page.analysis_payload.colored_pricing_coverage_pct ?? page.colored_pricing_coverage_pct ?? page.analysis_payload.colored_coverage_pct ?? page.colored_coverage_pct ?? 0); const label = coloredPageBusinessLabel({ page_classification: classification, colored_pricing_coverage_pct: pricingCoverage, commercial_pricing_mode: page.analysis_payload.commercial_pricing_mode }); return <tr key={`${page.file_id}-${page.page_number}`}><td className="px-4 py-3">File {page.file_sequence} · Page {page.page_number}</td><td className="px-4 py-3 font-semibold text-[#19285f]">{label}</td><td className="px-4 py-3">{coloredPageContentLabel({page_classification:classification,colored_pricing_coverage_pct:pricingCoverage})}</td><td className="px-4 py-3">{page.analysis_payload.commercial_pricing_mode === 'bw_text' ? 'B&W Base Pricing' : page.analysis_payload.commercial_pricing_mode === 'colored_visual' ? 'Colored Pricing' : classification === 'BLANK' ? 'No production charge' : classification === 'SCANNED' ? 'Fixed ₱8.00 per page' : classification === 'MONOCHROME' ? 'B&W pricing' : 'Colored base tier only'}</td></tr> })}</tbody></table></div></details> : null}
        </div>
      </main>
    </>
  )
}
