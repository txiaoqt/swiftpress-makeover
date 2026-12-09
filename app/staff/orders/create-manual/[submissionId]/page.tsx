import { readPendingDocumentPreferences } from '../../../../../lib/order/pending-document-preferences'

import { readDocumentFinishingOptions } from '../../../../../lib/order/document-finishing-options'
import { formatOrderDate } from '../../../../../lib/presentation/order-date'
import Link from 'next/link'
import { notFound } from 'next/navigation'

import { requireBranchAdmin } from '../../../../../lib/auth/branch-admin'
import { getManualDraft, isManualDraftId } from '../../../../../lib/staff/manual-drafts'
import { ManualContractUnavailable,readManualFiles,manualCost,manualPaymentReview,manualLockedConfigurationReview } from '../../../../../lib/staff/manual-operations'
import { ManualOperationalWorkspace } from '../../../../../components/staff/manual-operational-workspace'
import { ManualDraftId } from '../../../../../components/staff/manual-draft-id'
import { getBranchOrderDetail } from '../../../../../lib/staff/branch-admin-workspace'

const serviceLabels: Record<string, string> = {
  bw_print: 'B&W Print',
  colored_print: 'Colored Print',
  book_binding: 'Book Binding',
  photo_print: 'Photo Print',
}

export default async function ManualDraftPage({ params }: { params: Promise<{ submissionId: string }> }) {
  const { supabase, branchId } = await requireBranchAdmin()
  const { submissionId } = await params
  if (!isManualDraftId(submissionId)) notFound()
  const { available, draft } = await getManualDraft(submissionId)
  if (available && !draft) notFound()
  let missingContract=false
  let confirmedOrderId:string|null=null
  let confirmedReference:string|null=null
  let confirmedStatus:string|null=null
  let confirmedPaymentStatus:string|null=null
  let confirmedQueuePosition:number|null=null
  let workspace:{files:Awaited<ReturnType<typeof readManualFiles>>;cost:Awaited<ReturnType<typeof manualCost>>|null;review:Awaited<ReturnType<typeof manualPaymentReview>>|null;lockedConfiguration:Awaited<ReturnType<typeof manualLockedConfigurationReview>>}|null=null
  if(draft&&draft.status!=='expired'){
    try{
      if(draft.status==='converted'){
        const result=await manualPaymentReview(draft.id)
        if(result.state!=='confirmed')throw new Error('Converted Manual receipt is inconsistent.')
        confirmedOrderId=result.orderId
        const order=await getBranchOrderDetail(result.orderId)
        if(!order||order.orderType!=='walk_in'||order.queueLane!=='standard'||order.payment?.status!=='successful')throw new Error('Confirmed Manual order is unavailable in the authoritative branch view.')
        confirmedReference=order.orderReference
        confirmedStatus=order.status
        confirmedPaymentStatus=order.payment.status
        confirmedQueuePosition=order.standardQueue?.effectivePosition??null
      }else{
        const [files,cost,review]=await Promise.all([readManualFiles(draft.id),draft.configurationLockedAt?manualCost(draft.id,'preview'):Promise.resolve(null),draft.configurationLockedAt?manualPaymentReview(draft.id):Promise.resolve(null)])
        let lockedConfiguration=null
        if(draft.configurationLockedAt&&review){
          try{lockedConfiguration=await manualLockedConfigurationReview(draft.id,draft.serviceCode,review)}
          catch{ /* Fail closed for the review; keep the existing cash recovery path. */ }
        }
        workspace={files,cost,review,lockedConfiguration}
      }
    }catch(error){if(!(error instanceof ManualContractUnavailable))throw error;missingContract=true}
  }
  const pendingPreferences = draft && draft.status === 'draft' && !draft.configurationLockedAt && ['bw_print','colored_print','book_binding'].includes(draft.serviceCode) ? await readPendingDocumentPreferences(supabase, 'manual_document_preferences', {p_submission_id:draft.id}, draft.id, draft.serviceCode, branchId) : null
  const finishingAvailability = !pendingPreferences && draft && draft.status === 'draft' && !draft.configurationLockedAt && ['bw_print','colored_print'].includes(draft.serviceCode)
    ? await readDocumentFinishingOptions(supabase, 'get_manual_document_finishing_options', {p_submission_id:draft.id}, draft.id, draft.serviceCode, branchId) : null
  const operational=missingContract?<p role="status" className="mt-5 rounded-lg border border-amber-200 bg-amber-50 p-4 text-amber-950">The required protected Manual workflow contracts are not installed. This draft remains available for authorized continuity.</p>:confirmedOrderId?<section role="status" className="mt-5 rounded-xl border border-emerald-200 bg-emerald-50 p-5"><h2 className="text-xl font-bold text-emerald-900">Order Created Successfully</h2><dl className="mt-3 space-y-2 text-slate-900"><div><dt className="inline font-semibold">Order reference: </dt><dd className="inline">{confirmedReference}</dd></div><div><dt className="inline font-semibold">Payment status: </dt><dd className="inline capitalize">{confirmedPaymentStatus}</dd></div><div><dt className="inline font-semibold">Order status: </dt><dd className="inline capitalize">{confirmedStatus?.replaceAll('_',' ')}</dd></div>{confirmedQueuePosition!==null&&<div><dt className="inline font-semibold">Standard Queue position: </dt><dd className="inline">{confirmedQueuePosition}</dd></div>}</dl><div className="mt-4 flex flex-wrap gap-5"><Link href={`/staff/orders/${confirmedOrderId}`} className="font-semibold text-blue-700 underline">View Order Details</Link><Link href="/staff/orders/create-manual" className="font-semibold text-blue-700 underline">Create Another Manual Order</Link></div></section>:draft&&workspace?<ManualOperationalWorkspace key={`${draft.id}:${draft.status}`} draft={draft} pendingPreferences={pendingPreferences} finishingAvailability={finishingAvailability} files={workspace.files} initialCost={workspace.cost} initialReview={workspace.review} initialLockedConfiguration={workspace.lockedConfiguration}/>:null

  return <main className="min-h-screen bg-[#f7f9fc] px-3 py-6 sm:px-6 lg:px-8"><div className="mx-auto max-w-[950px]">
    <Link href="/staff/orders/create-manual" className="inline-flex min-h-11 items-center text-sm font-semibold text-[#202D70] hover:underline focus-visible:rounded focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]">← Back to Manual Orders</Link>
    {!available ? <><h1 className="mt-3 text-2xl font-bold text-[#111C3C]">Create Manual Order</h1><p role="status" className="mt-5 rounded-lg border border-amber-200 bg-amber-50 p-4 text-amber-950">The protected Manual draft reader is not installed. This draft is unavailable.</p></> : draft ? <>
      <h1 className="mt-3 text-2xl font-bold tracking-tight text-[#111C3C] sm:text-3xl">Manual Order draft</h1>
      <p className="mt-2 text-sm leading-6 text-slate-500">Complete the existing intake, configuration, quotation, and payment handoff on one scrollable page.</p>
      <section aria-labelledby="manual-order-details" className="mt-5 rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
        <h2 id="manual-order-details" className="mb-4 text-lg font-bold text-[#111C3C]">Order Details</h2>
        <dl className="grid gap-4 sm:grid-cols-2">
          <div><dt className="text-sm text-[#767F90]">Service</dt><dd className="font-semibold text-[#111C3C]">{serviceLabels[draft.serviceCode] ?? draft.serviceCode}</dd></div>
          <div><dt className="text-sm text-[#767F90]">Status</dt><dd className="mt-1"><span className={'inline-flex rounded-full px-2.5 py-1 text-xs font-semibold capitalize '+(draft.status==='converted'?'bg-emerald-50 text-emerald-800':draft.status==='expired'?'bg-slate-100 text-slate-700':draft.status==='payment_pending'?'bg-amber-50 text-amber-900':'bg-[#202D70]/[0.07] text-[#202D70]')}>{draft.status.replaceAll('_', ' ')}</span></dd></div>
          <div><dt className="text-sm text-[#767F90]">Draft Reference</dt><dd><ManualDraftId id={draft.id}/></dd></div>
          <div><dt className="text-sm text-[#767F90]">Created</dt><dd className="text-[#111C3C]"><time dateTime={draft.createdAt}>{formatOrderDate(draft.createdAt)}</time></dd></div>
          <div><dt className="text-sm text-[#767F90]">Original Initiating Staff</dt><dd className="text-sm text-[#111C3C]">{draft.initiatingStaffName ?? 'Staff name unavailable'}<details className="mt-1 text-xs text-[#767F90]"><summary className="order-disclosure w-fit cursor-pointer rounded focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]">Technical staff reference</summary><span className="mt-1 block break-all font-mono">{draft.initiatingBranchAdminId}</span></details></dd></div>
        </dl>
      </section>
      {draft.status === 'expired' ?
        <p role="status" className="mt-5 rounded-lg border border-slate-200 bg-slate-50 p-4 text-slate-700">This transaction is terminal. It cannot be reopened or resumed; create a new Manual Order for new work.</p> :
        operational}
    </> : null}
  </div></main>
}
