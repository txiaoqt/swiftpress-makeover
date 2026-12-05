import { consolidateCustomerPageCosts } from '../../../../../../lib/order/customer-page-costs'
import { CustomerPageCostTable } from '../../../../../../components/order/customer-page-cost-table'
import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'
import { readGuestCredentials } from '../../../../../../lib/auth/guest-session'
import { formatPhp, parseBookBindingCostPreview } from '../../../../../../lib/order/registered-customer-book-binding-cost'
import { parseBwCostPreview } from '../../../../../../lib/order/registered-customer-bw-print'
import { parseColoredCostPreview } from '../../../../../../lib/order/registered-customer-colored-print'
import { parsePhotoCostPreview } from '../../../../../../lib/order/registered-customer-photo-print'
import { createAdminClient } from '../../../../../../lib/supabase/admin'
import { GuestWorkflowProgress } from '../../../../workflow-progress'
import { GuestCanonicalPreview } from '../../../../canonical-preview'
import { GuestProceedButton } from './proceed-button'

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
type ServiceCode = 'book_binding'|'bw_print'|'colored_print'|'photo_print'

export default async function GuestReviewPage({ params }: { params: Promise<{ submissionId: string }> }) {
  const { submissionId } = await params
  if (!uuid.test(submissionId)) notFound()
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  const admin = createAdminClient()
  const args = { p_session_id: credentials.sessionId, p_access_token: credentials.token, p_submission_id: submissionId }
  const submission = await admin.rpc('get_guest_submission', args)
  if (submission.error?.code === '28000') redirect('/guest/session-ended')
  if (submission.error?.code === 'P0002') notFound()
  if (submission.error) throw new Error('SwiftPress could not load the Guest draft. Please retry.')
  if (!submission.data || typeof submission.data !== 'object' || Array.isArray(submission.data)) throw new Error('SwiftPress received an invalid Guest draft response.')
  const service = (submission.data as Record<string, unknown>).service_code as ServiceCode
  if (!['book_binding','bw_print','colored_print','photo_print'].includes(service)) notFound()
  const rpc = service === 'bw_print' ? 'get_guest_bw_print_cost_preview' : service === 'colored_print' ? 'get_guest_colored_print_cost_preview' : service === 'photo_print' ? 'get_guest_photo_print_cost_preview' : 'get_guest_book_binding_cost_preview'
  const response = await admin.rpc(rpc, args)
  if (response.error?.code === '28000') redirect('/guest/session-ended')
  if (response.error?.code === 'P0002') notFound()
  const preview = response.error ? null : service === 'bw_print' ? parseBwCostPreview(response.data) : service === 'colored_print' ? parseColoredCostPreview(response.data) : service === 'photo_print' ? parsePhotoCostPreview(response.data) : parseBookBindingCostPreview(response.data)
  if (!preview || preview.submission_id !== submissionId) throw new Error('SwiftPress received an invalid Guest cost preview')
  const pageCosts = service === 'bw_print' || service === 'colored_print' ? consolidateCustomerPageCosts(preview) : { state: 'legacy' as const }
  if (pageCosts.state === 'invalid') throw new Error('SwiftPress received inconsistent Guest page costs')
  const upload = await admin.rpc('get_guest_upload_context', args)
  const context = upload.data && typeof upload.data === 'object' ? upload.data as Record<string, unknown> : {}
  const files = Array.isArray(context.files) ? context.files.filter((file): file is {id:string;original_file_name:string;validation_status:string} => file && typeof file === 'object' && typeof file.id === 'string' && typeof file.original_file_name === 'string' && typeof file.validation_status === 'string') : []
  const locked = preview.status === 'payment_pending' && preview.is_locked
  const quantity = 'photo_configuration' in preview ? preview.photo_configuration.sets_or_pieces : preview.quantity
  const detail = 'photo_configuration' in preview ? preview.photo_configuration.option_name : preview.paper_size.toUpperCase()
  return <main className="min-h-screen bg-white px-5 py-8 sm:px-8 sm:py-12"><div className="mx-auto max-w-5xl">
    <GuestWorkflowProgress submissionId={submissionId} step="Review" photo={service === 'photo_print'} backNavigation={!locked ? <Link href={`/guest/order/draft/${submissionId}/configuration`} className="mt-8 inline-flex min-h-11 items-center rounded-lg px-2 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2"><span aria-hidden className="mr-2">←</span>Return to Configuration</Link> : null} locked={locked} />
    <header className="mt-7 text-center"><p className="text-sm font-bold uppercase tracking-[0.18em] text-teal-700">{locked ? 'Accepted order summary' : 'Review before payment'}</p><h1 className="mt-3 text-4xl font-bold text-[#19285f]">Cost Breakdown</h1><p className="mt-3 text-lg text-slate-700">{locked ? 'This authoritative summary is locked and read-only while payment is pending.' : 'Confirm the authoritative details calculated for your Guest order.'}</p></header>
    {locked ? <p role="status" className="mt-6 rounded-xl border border-blue-200 bg-blue-50 p-4 text-center font-semibold text-blue-950">Configuration, files, analysis, cost items, and total were accepted when you proceeded and can no longer be changed.</p> : null}
    <section className="mt-8 overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-md">
      <div className="grid gap-px bg-slate-200 sm:grid-cols-2 lg:grid-cols-4">{[['Branch', preview.branch.name], ['Service', preview.service.display_name], ['Configuration', detail], ['Quantity', String(quantity)]].map(([label, value]) => <div key={label} className="bg-[#edf0ff] p-5"><p className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</p><p className="mt-2 font-bold text-[#19285f]">{value}</p></div>)}</div>
      <div className="p-5 sm:p-7"><h2 className="text-xl font-bold text-[#19285f]">Uploaded documents</h2><div className="mt-4 space-y-3">{preview.files.map(file => <div key={file.id} className="rounded-xl border border-slate-200 bg-slate-50 p-4"><p className="break-words font-semibold text-slate-950">{file.original_file_name}</p>{'page_count' in file ? <p className="mt-1 text-sm text-slate-600">{file.page_count} pages</p> : null}</div>)}</div>
      <h2 className="mt-8 text-xl font-bold text-[#19285f]">Itemized cost</h2>{pageCosts.state === 'consolidated' ? <CustomerPageCostTable costs={pageCosts} /> : <div className="mt-4 divide-y rounded-xl border border-slate-200">{preview.cost_items.map(item => <div key={item.id} className="flex justify-between gap-4 p-4"><span>{item.description} × {item.quantity}</span><strong>{formatPhp(item.line_amount)}</strong></div>)}</div>}<div className="mt-6 flex justify-between rounded-xl bg-[#526ba3] p-5 text-xl font-bold text-white"><span>Total Amount</span><span>{formatPhp(preview.total_amount)}</span></div></div>
    </section>
    <GuestCanonicalPreview files={files} />
    <div className="mx-auto mt-6 w-full sm:w-[70%]">{locked ? <Link href={`/guest/order/draft/${submissionId}/payment`} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-center text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Continue to Payment Selection</Link> : <GuestProceedButton submissionId={submissionId} serviceCode={service} />}</div>
  </div></main>
}
