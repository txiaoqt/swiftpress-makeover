import Link from 'next/link'
import { notFound } from 'next/navigation'

import { requireBranchAdmin } from '../../../../../lib/auth/branch-admin'
import { getManualDraft, isManualDraftId } from '../../../../../lib/staff/manual-drafts'
import { ManualContractUnavailable,readManualFiles,manualCost,manualPaymentReview } from '../../../../../lib/staff/manual-operations'
import { ManualOperationalWorkspace } from '../../../../../components/staff/manual-operational-workspace'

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
  let workspace:{files:Awaited<ReturnType<typeof readManualFiles>>;cost:Awaited<ReturnType<typeof manualCost>>|null;review:Awaited<ReturnType<typeof manualPaymentReview>>|null}|null=null
  if(draft&&draft.status!=='expired'){
    try{
      if(draft.status==='converted'){
        const result=await manualPaymentReview(draft.id)
        if(result.state!=='confirmed')throw new Error('Converted Manual receipt is inconsistent.')
        confirmedOrderId=result.orderId
      }else{
        const [files,cost,review]=await Promise.all([readManualFiles(draft.id),draft.configurationLockedAt?manualCost(draft.id,'preview'):Promise.resolve(null),draft.configurationLockedAt?manualPaymentReview(draft.id):Promise.resolve(null)])
        workspace={files,cost,review}
      }
    }catch(error){if(!(error instanceof ManualContractUnavailable))throw error;missingContract=true}
  }
  const operational=missingContract?<p role="status" className="mt-5 rounded-lg border border-amber-200 bg-amber-50 p-4 text-amber-950">The required protected Manual workflow contracts are not installed. This draft remains available for authorized continuity.</p>:confirmedOrderId?<p className="mt-5"><Link href={`/staff/orders/${confirmedOrderId}`} className="font-semibold text-blue-700 underline">Open confirmed order</Link></p>:draft&&workspace?<ManualOperationalWorkspace key={`${draft.id}:${draft.status}`} draft={draft} files={workspace.files} initialCost={workspace.cost} initialReview={workspace.review}/>:null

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
