import Link from 'next/link'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import { CustomerHeader } from '../../../../../components/layout/customer-header'
import { parseTarpaulinCatalog } from '../../../../../lib/order/registered-customer-tarpaulin'
import { TarpaulinConfigurationForm } from './tarpaulin-configuration-form'

export async function TarpaulinConfiguration({ submissionId }: { submissionId: string }) {
  const { supabase } = await requireRegisteredCustomer()
  const result = await supabase.rpc('get_registered_customer_tarpaulin_configuration', { p_submission_id: submissionId })
  const catalog = result.error ? null : parseTarpaulinCatalog(result.data)
  if (!catalog || catalog.submission_id !== submissionId) throw new Error('SwiftPress could not load Tarpaulin configuration.')
  return <><CustomerHeader showBranchLink={false} activeSubmissionId={submissionId} /><main className="mx-auto min-h-screen max-w-4xl px-5 py-8 sm:px-8">
    <Link href={`/order/draft/${submissionId}`} className="inline-flex min-h-11 items-center font-semibold text-blue-700">Return to Upload</Link>
    <h1 className="mt-5 text-3xl font-bold text-[#19285f]">Tarpaulin Printing</h1>
    <p className="mt-3 text-slate-600">Configure one design using the available fixed sizes and materials.</p>
    <TarpaulinConfigurationForm catalog={catalog} />
  </main></>
}
