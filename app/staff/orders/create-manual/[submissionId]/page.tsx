import Link from 'next/link'
import { notFound } from 'next/navigation'

import { requireBranchAdmin } from '../../../../../lib/auth/branch-admin'
import { getManualDraft, isManualDraftId } from '../../../../../lib/staff/manual-drafts'
import { ManualContractUnavailable,readManualFiles,manualCost,manualPaymentReview,manualLockedConfigurationReview } from '../../../../../lib/staff/manual-operations'
import { ManualOperationalWorkspace } from '../../../../../components/staff/manual-operational-workspace'
import { getBranchOrderDetail } from '../../../../../lib/staff/branch-admin-workspace'

const serviceLabels: Record<string, string> = {
  bw_print: 'B&W Print',
  colored_print: 'Colored Print',
  book_binding: 'Book Binding',
  photo_print: 'Photo Print',
}

export default async function ManualDraftPage({ params }: { params: Promise<{ submissionId: string }> }) {
  await requireBranchAdmin()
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
  const operational=missingContract?<p role="status" className="mt-5 rounded-lg border border-amber-200 bg-amber-50 p-4 text-amber-950">The required protected Manual workflow contracts are not installed. This draft remains available for authorized continuity.</p>:confirmedOrderId?<section role="status" className="mt-5 rounded-xl border border-emerald-200 bg-emerald-50 p-5"><h2 className="text-xl font-bold text-emerald-900">Order Created Successfully</h2><dl className="mt-3 space-y-2 text-slate-900"><div><dt className="inline font-semibold">Order reference: </dt><dd className="inline">{confirmedReference}</dd></div><div><dt className="inline font-semibold">Payment status: </dt><dd className="inline capitalize">{confirmedPaymentStatus}</dd></div><div><dt className="inline font-semibold">Order status: </dt><dd className="inline capitalize">{confirmedStatus?.replaceAll('_',' ')}</dd></div>{confirmedQueuePosition!==null&&<div><dt className="inline font-semibold">Standard Queue position: </dt><dd className="inline">{confirmedQueuePosition}</dd></div>}</dl><div className="mt-4 flex flex-wrap gap-5"><Link href={`/staff/orders/${confirmedOrderId}`} className="font-semibold text-blue-700 underline">View Order Details</Link><Link href="/staff/orders/create-manual" className="font-semibold text-blue-700 underline">Create Another Manual Order</Link></div></section>:draft&&workspace?<ManualOperationalWorkspace key={`${draft.id}:${draft.status}`} draft={draft} files={workspace.files} initialCost={workspace.cost} initialReview={workspace.review} initialLockedConfiguration={workspace.lockedConfiguration}/>:null

  return <main className="px-4 py-7 sm:px-6 lg:px-8"><div className="mx-auto max-w-4xl">
    <Link href="/staff/orders/create-manual" className="text-sm font-semibold text-blue-700 hover:underline focus-visible:ring-2 focus-visible:ring-blue-700">← Active Manual drafts</Link>
    <h1 className="mt-5 text-3xl font-extrabold text-[#19285f]">Manual Order draft</h1>
    {!available ? <p role="status" className="mt-5 rounded-lg border border-amber-200 bg-amber-50 p-4 text-amber-950">The protected Manual draft reader is not installed. This draft is unavailable.</p> : draft ? <>
      <section aria-label="Draft identity" className="mt-5 rounded-xl border border-slate-200 bg-white p-5">
        <dl className="grid gap-4 sm:grid-cols-2">
          <div><dt className="text-sm text-slate-500">Service</dt><dd className="font-semibold text-slate-900">{serviceLabels[draft.serviceCode]}</dd></div>
          <div><dt className="text-sm text-slate-500">Status</dt><dd className="font-semibold capitalize text-slate-900">{draft.status.replaceAll('_', ' ')}</dd></div>
          <div><dt className="text-sm text-slate-500">Draft ID</dt><dd className="break-all font-mono text-sm text-slate-900">{draft.id}</dd></div>
          <div><dt className="text-sm text-slate-500">Created</dt><dd className="text-slate-900">{new Date(draft.createdAt).toLocaleString()}</dd></div>
          <div><dt className="text-sm text-slate-500">Original initiating staff</dt><dd className="break-all font-mono text-sm text-slate-900">{draft.initiatingBranchAdminId}</dd></div>
        </dl>
      </section>
      {draft.status === 'expired' ?
        <p role="status" className="mt-5 rounded-lg border border-slate-200 bg-slate-50 p-4 text-slate-700">This transaction is terminal. It cannot be reopened or resumed; create a new Manual Order for new work.</p> :
        operational}
    </> : null}
  </div></main>
}
