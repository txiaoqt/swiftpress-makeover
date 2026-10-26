import { notFound } from 'next/navigation'
import { ManualUploadPortal } from '../../../components/staff/manual-upload-portal'
import { manualUuid } from '../../../lib/staff/manual-contract'

export const dynamic='force-dynamic'
export const metadata={title:'SwiftPress secure file intake',referrer:'no-referrer',robots:{index:false,follow:false}} as const
export default async function ManualIntakePage({params}:{params:Promise<{capabilityId:string}>}) {
  const {capabilityId}=await params
  if(!manualUuid.test(capabilityId))notFound()
  return <main className="mx-auto min-h-screen max-w-2xl px-4 py-10"><h1 className="text-3xl font-extrabold text-[#19285f]">Secure file intake</h1><p className="mt-3 text-slate-600">Send the file requested by the printing-shop staff. This access permits file submission only.</p><ManualUploadPortal key={capabilityId} capabilityId={capabilityId}/></main>
}
