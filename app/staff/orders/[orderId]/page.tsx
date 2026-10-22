import { getFileAvailability } from '../../../../lib/files/availability'
import { FileAvailabilityControls } from '../../../../components/order/file-availability'
import { readFinancialState } from '../../../../lib/payments/mr08-financial-reader'
import { StaffFinancialPanel } from '../../../../components/order/staff-financial-panel'
import { BulkOrderBadge } from '../../../../components/order/bulk-order-badge'
import Link from 'next/link'
import { notFound } from 'next/navigation'

import { CanonicalPdfPreview } from '../../../../components/order/canonical-pdf-preview'
import { TarpaulinInstructions } from '../../../../components/order/tarpaulin-instructions'
import { StatusBadge, TypeBadge } from '../../../../components/staff/branch-order-table'
import { WalkInPaymentConfirmation } from '../../../../components/staff/walk-in-payment-confirmation'
import { WalkInClaimRecovery } from '../../../../components/staff/walk-in-claim-recovery'
import { StandardOrderAction } from '../../../../components/staff/standard-order-action'
import { requireBranchAdmin } from '../../../../lib/auth/branch-admin'
import { photoAddOnLabel, type PhotoAddOnCode } from '../../../../lib/order/registered-customer-photo-print'
import { parseTarpaulinArtwork } from '../../../../lib/order/registered-customer-tarpaulin'
import { formatMoney, formatStaffDate, getBranchOrderDetail, humanize, serviceOperationRoutes } from '../../../../lib/staff/branch-admin-workspace'
import { markStandardOrderReadyAction, startStandardOrderAction } from '../../standard-operations/actions'
import { markTarpaulinReadyAction, startTarpaulinOrderAction } from '../../tarpaulin/actions'
import { getWalkInClaimRecoveryState } from './actions'

type JsonRecord = Record<string, unknown>

function text(record: JsonRecord, key: string) {
  const value = record[key]
  return typeof value === 'string' && value.trim() ? value : null
}
function numeric(record: JsonRecord, key: string) {
  const value = record[key]
  const parsed = typeof value === 'number' ? value : typeof value === 'string' ? Number(value) : Number.NaN
  return Number.isFinite(parsed) ? parsed : null
}
function displayValue(value: unknown): string | null {
  if (typeof value === 'string' && value.trim()) return humanize(value)
  if (typeof value === 'number' && Number.isFinite(value)) return String(value)
  if (typeof value === 'boolean') return value ? 'Yes' : 'No'
  return null
}

function InfoItem({ label, value }: { label: string; value: React.ReactNode }) {
  return <div className="min-w-0"><dt className="text-xs font-bold uppercase tracking-wide text-slate-500">{label}</dt><dd className="mt-1 break-words font-semibold text-slate-900">{value ?? 'Not available'}</dd></div>
}

function Panel({ title, children, className = '' }: { title: string; children: React.ReactNode; className?: string }) {
  return <section className={`min-w-0 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6 ${className}`}><h2 className="break-words text-lg font-extrabold text-[#123f5b]">{title}</h2>{children}</section>
}

function paperStockDisplayName(serviceCode: string, paperSize: string | null, lockedDisplayName: string | null) {
  if (lockedDisplayName !== null) return lockedDisplayName
  if (serviceCode !== 'bw_print' && serviceCode !== 'book_binding') return null
  return paperSize === 'short' ? 'Short Bond Paper'
    : paperSize === 'a4' ? 'A4 Bond Paper'
      : paperSize === 'long' ? 'Long Bond Paper'
        : null
}

function isPhotoAddOnCode(value: unknown): value is PhotoAddOnCode {
  return value === 'with_name' || value === 'formal_attire' || value === 'toga'
}

function PhotoProductionConfiguration({ configuration }: { configuration: JsonRecord }) {
  const mode = configuration.mode === 'package' || configuration.mode === 'loose_print' ? configuration.mode : null
  const optionName = text(configuration, 'option_name')
  const dimensions = text(configuration, 'dimensions')
  const setsOrPieces = numeric(configuration, 'sets_or_pieces')
  const material = text(configuration, 'material_display_name')
  const totalPhysicalPieces = numeric(configuration, 'total_physical_pieces')
  const components = Array.isArray(configuration.components)
    ? configuration.components.flatMap((value) => {
        if (typeof value !== 'object' || value === null || Array.isArray(value)) return []
        const component = value as JsonRecord
        const displayName = text(component, 'display_name')
        const totalQuantity = numeric(component, 'total_quantity')
        return displayName && totalQuantity !== null ? [{ displayName, totalQuantity }] : []
      })
    : []
  const addOns = Array.isArray(configuration.selected_add_ons)
    ? configuration.selected_add_ons.filter(isPhotoAddOnCode)
    : []
  const nameToDisplay = text(configuration, 'name_to_display')

  return <div className="mt-6 border-t border-slate-200 pt-5"><h3 className="font-bold text-[#19285f]">Production configuration</h3>
    <dl className="mt-3 grid gap-4 sm:grid-cols-2">
      {mode ? <InfoItem label="Mode" value={mode === 'package' ? 'Package' : 'Loose Photo Print'}/> : null}
      {optionName ? <InfoItem label="Option" value={optionName}/> : null}
      {dimensions ? <InfoItem label="Dimensions" value={dimensions}/> : null}
      {setsOrPieces !== null ? <InfoItem label={mode === 'package' ? 'Sets' : 'Pieces'} value={setsOrPieces}/> : null}
      {material ? <InfoItem label="Material" value={material}/> : null}
      {totalPhysicalPieces !== null ? <InfoItem label="Total physical output" value={`${totalPhysicalPieces} pieces`}/> : null}
      {mode === 'package' && configuration.white_background_required === true ? <InfoItem label="White Background" value="Required and included"/> : null}
    </dl>
    {components.length ? <div className="mt-4"><p className="font-semibold">Package components</p><ul className="mt-2 space-y-1 text-sm text-slate-700">{components.map((component) => <li key={component.displayName}><strong>{component.displayName}:</strong> {component.totalQuantity} pieces total</li>)}</ul></div> : null}
    {mode === 'package' ? <div className="mt-4 text-sm"><p><strong>Add-ons:</strong> {addOns.length ? addOns.map(photoAddOnLabel).join(', ') : 'None'}</p>{nameToDisplay ? <p className="mt-1"><strong>Name to Display:</strong> {nameToDisplay}</p> : null}</div> : null}
  </div>
}

export default async function BranchOrderDetailsPage({ params }: { params: Promise<{ orderId: string }> }) {
  const { orderId } = await params
  const order = await getBranchOrderDetail(orderId)
  if (!order) notFound()
  const fileAvailability = await getFileAvailability(order.files.map((file) => file.id))
  const {supabase} = await requireBranchAdmin()
  const financial = await readFinancialState(supabase,orderId,'order')
  const cancelled = Boolean(order.closedAt || financial?.closed_at)
  const tarpaulinArtwork = order.serviceCode === 'tarpaulin_printing'
    ? await (async () => {
        const { supabase } = await requireBranchAdmin()
        const result = await supabase.rpc('get_tarpaulin_order_artwork', { p_order_id: order.id })
        return result.error ? null : parseTarpaulinArtwork(result.data)
      })()
    : null
  const fileAccessAvailable = order.status !== 'pending'
  const hasDocumentSummary = order.serviceCode !== 'photo_print' && order.serviceCode !== 'tarpaulin_printing'
  const displayedPaperStock = paperStockDisplayName(order.serviceCode, order.paperSize, order.paperStockDisplayName)
  const canConfirmPayment = !cancelled && order.orderType === 'walk_in' && order.status === 'pending' && order.payment?.status === 'pending' &&
    (order.payment.method === 'cash' || order.payment.method === 'gcash_counter') && order.payment.amount === order.totalAmount
  const standard = order.serviceCode !== 'tarpaulin_printing'
  const claimRecovery = order.orderType === 'walk_in' && standard &&
    !cancelled && (!financial || financial.settled) && order.status === 'ready_for_claiming' && order.payment?.status === 'successful'
    ? await getWalkInClaimRecoveryState(order.id) : null
  return <main className="min-w-0 px-4 py-7 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-7xl">
    <Link href="/staff/orders" className="inline-flex min-h-10 items-center rounded-lg px-2 font-bold text-blue-600 hover:bg-blue-50"><span aria-hidden="true" className="mr-2">←</span>Return to Orders</Link>
    <header className="mt-3 min-w-0 rounded-2xl border border-slate-300 bg-white p-6 shadow-sm">
      <div className="grid min-w-0 gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(10rem,auto)_minmax(13rem,auto)] lg:gap-0">
        <div className="min-w-0 lg:pr-6"><div className="flex min-w-0 flex-wrap items-center gap-3"><h1 className="break-all text-2xl font-extrabold text-[#19285f] sm:text-3xl">{order.orderReference}</h1><TypeBadge type={order.orderType}/></div><p className="mt-2 break-words text-sm text-slate-600">{order.customerDisplayName} · {order.serviceDisplayName} · Submitted {formatStaffDate(order.createdAt)}</p></div>
        <div className="border-t border-slate-200 pt-6 lg:border-l lg:border-t-0 lg:px-6 lg:pt-0"><p className="text-xs font-bold uppercase tracking-wide text-slate-500">Current status</p><div className="mt-2"><StatusBadge status={cancelled ? 'cancelled_not_fulfilled' : order.status}/><BulkOrderBadge type={order.orderType} service={order.serviceCode} quantity={order.quantity}/></div></div>
        <div className="flex min-w-0 flex-wrap items-center gap-3 border-t border-slate-200 pt-6 lg:border-l lg:border-t-0 lg:pl-6 lg:pt-0">{cancelled ? null : order.status === 'confirmed' && standard && order.standardQueue?.canStartNow ? <StandardOrderAction action={startStandardOrderAction} orderId={order.id} serviceCode={order.serviceCode} label="Start Processing" /> : order.status === 'confirmed' && standard ? <p className="self-center rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm font-semibold text-amber-950">{order.standardQueue?.startBlockReason === 'capacity_full' ? 'Waiting for a Standard production slot.' : 'Waiting for earlier eligible order(s).'}</p> : order.status === 'processing' && standard ? <StandardOrderAction action={markStandardOrderReadyAction} orderId={order.id} serviceCode={order.serviceCode} label="Mark Ready for Claiming" tone="teal" /> : order.status === 'confirmed' && tarpaulinArtwork?.production_ready ? <StandardOrderAction action={startTarpaulinOrderAction} orderId={order.id} serviceCode="tarpaulin_printing" label="Start Processing" /> : order.status === 'processing' && order.serviceCode === 'tarpaulin_printing' ? <StandardOrderAction action={markTarpaulinReadyAction} orderId={order.id} serviceCode="tarpaulin_printing" label="Mark Ready for Claiming" tone="teal" /> : order.status === 'ready_for_claiming' && (!financial || financial.settled) ? <Link href="/staff/order-verification" className="inline-flex min-h-11 items-center rounded-lg bg-[#315fdc] px-4 text-sm font-bold text-white">Verify &amp; Release</Link> : order.status === 'confirmed' && order.serviceCode === 'tarpaulin_printing' ? <Link href={`/staff/tarpaulin/${order.id}`} className="inline-flex min-h-11 items-center rounded-lg bg-amber-100 px-4 text-sm font-bold text-amber-950">Continue Tarpaulin Preparation</Link> : null}{!cancelled ? <Link href={order.serviceCode === 'tarpaulin_printing' ? `/staff/tarpaulin/${order.id}` : serviceOperationRoutes[order.serviceCode]} className="inline-flex min-h-10 items-center self-center rounded-lg border border-blue-400 px-3 text-sm font-bold text-blue-700 hover:bg-blue-50">Service Workspace <span aria-hidden="true" className="ml-2">→</span></Link> : null}</div>
      </div>
    </header>

    <div className="mt-6 grid min-w-0 gap-5 xl:grid-cols-[minmax(0,1.35fr)_minmax(18rem,.85fr)]">
      {financial ? <StaffFinancialPanel state={financial}/> : null}
      <div className="space-y-5"><Panel title="Order Summary"><dl className="mt-4 grid gap-5 sm:grid-cols-2 lg:grid-cols-3"><InfoItem label="Service" value={order.serviceDisplayName}/>{order.standardQueue ? <InfoItem label="Standard Queue" value={`Queue #${order.standardQueue.effectivePosition}`}/> : null}<InfoItem label="Customer" value={order.customerDisplayName}/><InfoItem label="Quantity" value={order.quantity}/>{hasDocumentSummary ? <><InfoItem label="Source pages" value={order.totalPages}/><InfoItem label="Printable pages" value={order.printablePages}/><InfoItem label="Blank pages" value={order.blankPages}/><InfoItem label="Paper size" value={order.paperSize ? order.paperSize.toUpperCase() : null}/><InfoItem label="Paper stock" value={displayedPaperStock}/></> : null}<InfoItem label="Assigned branch" value={order.branchName}/></dl>
        {order.serviceCode === 'photo_print' && order.photoConfiguration ? <PhotoProductionConfiguration configuration={order.photoConfiguration}/> : order.serviceCode === 'tarpaulin_printing' && tarpaulinArtwork ? <div className="mt-6 border-t border-slate-200 pt-5"><h3 className="font-bold text-[#19285f]">Production configuration</h3><div className="mt-3"><TarpaulinInstructions configuration={tarpaulinArtwork.configuration}/></div></div> : null}
      </Panel>
      <Panel title="Cost Summary"><p className="mt-2 text-sm text-slate-600">Persisted, authoritative pricing snapshot. No prices are recalculated here.</p>{order.costItems.length ? <div className="mt-4 overflow-x-auto"><table className="w-full min-w-[560px] text-left text-sm"><thead className="border-b border-slate-300 text-xs uppercase text-slate-500"><tr><th className="py-2 pr-4">Item</th><th className="px-4 py-2 text-right">Quantity</th><th className="px-4 py-2 text-right">Unit</th><th className="py-2 pl-4 text-right">Amount</th></tr></thead><tbody className="divide-y divide-slate-100">{order.costItems.map((item, index) => { const quantity = numeric(item, 'quantity'); const unit = numeric(item, 'unit_amount'); const line = numeric(item, 'line_amount'); return <tr key={`${text(item, 'description') ?? 'item'}-${index}`}><td className="py-3 pr-4">{text(item, 'description') ?? 'Cost item'}</td><td className="px-4 py-3 text-right">{quantity ?? '—'}</td><td className="px-4 py-3 text-right">{unit === null ? '—' : formatMoney(unit)}</td><td className="py-3 pl-4 text-right font-semibold">{line === null ? '—' : formatMoney(line)}</td></tr>})}</tbody></table></div> : <p className="mt-4 rounded-lg bg-slate-50 p-4 text-sm text-slate-600">Itemized cost lines are not available in this order snapshot.</p>}<div className="mt-5 flex items-center justify-between border-t-2 border-slate-300 pt-4"><span className="font-bold">Authoritative total</span><strong className="text-2xl text-[#1f3177]">{formatMoney(order.totalAmount)}</strong></div></Panel>
      {order.pageAnalyses.length ? <Panel title="Trusted Per-page Analysis"><p className="mt-2 text-sm text-slate-600">Accepted production analysis from the locked order snapshot.</p><div className="mt-4 overflow-x-auto"><table className="w-full min-w-[620px] text-left text-sm"><thead className="bg-[#dce5ff] text-xs uppercase text-[#19285f]"><tr><th className="px-3 py-2">Page</th><th className="px-3 py-2">Classification</th><th className="px-3 py-2">Tier</th><th className="px-3 py-2">Coverage</th></tr></thead><tbody className="divide-y">{order.pageAnalyses.map((page, index) => { const payload = typeof page.analysis_payload === 'object' && page.analysis_payload && !Array.isArray(page.analysis_payload) ? page.analysis_payload as JsonRecord : {}; const coverage = numeric(payload, 'colored_pricing_coverage_pct') ?? numeric(payload, 'commercial_coverage_pct') ?? numeric(page, 'black_coverage_pct'); return <tr key={index}><td className="px-3 py-3">{numeric(page, 'page_number') ?? index + 1}</td><td className="px-3 py-3">{displayValue(payload.page_classification) ?? (payload.is_blank === true ? 'Blank' : 'Printable')}</td><td className="px-3 py-3">{text(page, 'tier_name') ?? displayValue(payload.pricing_family) ?? '—'}</td><td className="px-3 py-3">{coverage === null ? '—' : `${coverage.toFixed(2)}%`}</td></tr>})}</tbody></table></div></Panel> : null}
      <Panel title="Production Files"><p className="mt-2 text-sm text-slate-600">Only existing authorized production-file boundaries are used.</p>{!fileAccessAvailable ? <p className="mt-4 rounded-lg border border-slate-200 bg-slate-50 p-4 text-sm text-slate-700">Production files are not available while this order is Pending. File access permissions have not been expanded.</p> : order.files.length === 0 ? <p className="mt-4 rounded-lg bg-slate-50 p-4 text-sm text-slate-600">No production file is available.</p> : order.serviceCode === 'photo_print' ? order.files.map((file) => <div key={file.id} className="mt-4 rounded-xl border border-slate-200 p-4"><p className="break-all font-semibold">{file.originalFileName}</p><FileAvailabilityControls state={fileAvailability.get(file.id)}><a href={`/api/photo-original/${file.id}?orderId=${order.id}`} className="mt-3 inline-flex min-h-11 items-center rounded-lg border border-blue-500 px-4 font-bold text-blue-600 hover:bg-blue-50">Open protected original photo</a></FileAvailabilityControls></div>) : order.serviceCode === 'tarpaulin_printing' ? <div className="mt-4 rounded-lg border border-blue-200 bg-blue-50 p-4 text-sm text-blue-950">Tarpaulin artwork and any approved revision remain available through the dedicated service workspace. <Link href="/staff/tarpaulin" className="font-bold text-blue-700 underline">Open Tarpaulin Operations</Link>.</div> : order.files.map((file) => <FileAvailabilityControls key={file.id} state={fileAvailability.get(file.id)}><CanonicalPdfPreview fileId={file.id} fileName={file.originalFileName} orderId={order.id} variant="staff" /></FileAvailabilityControls>)}</Panel></div>

      <aside className="space-y-5">{claimRecovery && claimRecovery.orderReference === order.orderReference && claimRecovery.serviceCode === order.serviceCode ? <WalkInClaimRecovery orderId={order.id} orderReference={order.orderReference} generationNumber={claimRecovery.generationNumber} /> : null}<Panel title={order.serviceCode === 'tarpaulin_printing' ? 'Production Window' : 'Estimated Completion'}>{cancelled ? <p className="mt-4 text-sm text-slate-700">Cancelled — Not Fulfilled. No further production or claiming is available.</p> : order.estimate?.status === 'available' ? <dl className="mt-4 space-y-4"><InfoItem label="Earliest ready" value={formatStaffDate(order.estimate.earliestReadyAt)}/><InfoItem label="Latest ready" value={formatStaffDate(order.estimate.latestReadyAt)}/>{order.serviceCode !== 'tarpaulin_printing' ? <><InfoItem label="Queue wait" value={`${Math.round(order.estimate.queueWaitSeconds / 60)} minutes`}/><InfoItem label="Job duration" value={`${Math.round(order.estimate.jobDurationSeconds / 60)} minutes`}/></> : null}</dl> : <p className={`mt-4 rounded-lg border p-4 text-sm ${order.estimate?.unavailableReason ? 'border-amber-300 bg-amber-50 text-amber-950' : 'border-slate-200 bg-slate-50 text-slate-700'}`}>{order.estimate?.unavailableReason ? humanize(order.estimate.unavailableReason) : 'No current estimate is available.'}</p>}</Panel>
      <Panel title="Payment Information"><p className="mt-2 text-xs font-semibold uppercase tracking-wide text-slate-500">Most recent payment record</p>{order.payment ? <><dl className="mt-4 space-y-4"><InfoItem label="Method" value={humanize(order.payment.method)}/><InfoItem label="Status" value={humanize(order.payment.status)}/><InfoItem label="Receipt amount" value={formatMoney(order.payment.amount)}/><InfoItem label="Paid" value={order.payment.paidAt ? formatStaffDate(order.payment.paidAt) : 'Not paid'}/></dl>{canConfirmPayment ? <WalkInPaymentConfirmation orderId={order.id} orderReference={order.orderReference} amount={formatMoney(order.totalAmount)} method={order.payment.method as 'cash' | 'gcash_counter'}/> : null}</> : <p className="mt-4 text-sm text-slate-600">No persisted payment summary is available.</p>}</Panel>
      <Panel title="Status Timeline">{order.history.length ? <ol className="mt-5 space-y-5 border-l-2 border-slate-200 pl-5">{order.history.map((entry, index) => <li key={`${entry.changedAt}-${index}`} className="relative"><span aria-hidden="true" className="absolute -left-[1.65rem] top-1 size-3 rounded-full border-2 border-white bg-[#315fdc] ring-2 ring-blue-100"/><p className="font-bold text-[#19285f]">{humanize(entry.toStatus)}</p><time className="mt-1 block text-xs text-slate-500">{formatStaffDate(entry.changedAt)}</time>{entry.reason ? <p className="mt-1 text-sm text-slate-600">{entry.reason}</p> : null}</li>)}</ol> : <p className="mt-4 text-sm text-slate-600">No status history is available.</p>}</Panel></aside>
    </div>
  </div></main>
}
