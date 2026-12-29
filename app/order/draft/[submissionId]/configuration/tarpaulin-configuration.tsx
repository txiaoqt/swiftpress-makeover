import Link from '@/web/link'

import { CustomerHeader } from '../../../../../components/layout/customer-branding-header'
import { ActiveOrderExit } from '../../../../../components/order/active-order-exit'
import { requireRegisteredCustomer } from '../../../../../lib/auth/registered-customer'
import {
  registeredCustomerAnalysisPath,
  registeredCustomerDraftPath,
} from '../../../../../lib/order/registered-customer-submission'
import { parseTarpaulinCatalog } from '../../../../../lib/order/registered-customer-tarpaulin'
import { TarpaulinConfigurationForm } from './tarpaulin-configuration-form'

export async function TarpaulinConfiguration({ submissionId }: { submissionId: string }) {
  const { supabase } = await requireRegisteredCustomer()
  const result = await supabase.rpc('get_registered_customer_tarpaulin_configuration', { p_submission_id: submissionId })
  const catalog = result.error ? null : parseTarpaulinCatalog(result.data)
  if (!catalog || catalog.submission_id !== submissionId) throw new Error('SwiftPress could not load Tarpaulin configuration.')

  return <>
    <CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={submissionId} />
    <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><div className="mx-auto w-full max-w-5xl">
      <nav aria-label="Order setup breadcrumb" className="flex flex-wrap items-center gap-2 text-sm text-slate-600">
        <ActiveOrderExit submissionId={submissionId} kind="main" className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2" />
        <span aria-hidden="true">/</span>
        <Link href={registeredCustomerDraftPath(submissionId)} className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Upload</Link>
        <span aria-hidden="true">/</span>
        <Link href={registeredCustomerAnalysisPath(submissionId)} className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Analysis</Link>
        <span aria-hidden="true">/</span>
        <span aria-current="page" className="font-semibold text-slate-900">Configuration</span>
      </nav>

      <Link href={registeredCustomerAnalysisPath(submissionId)} className="mt-8 inline-flex min-h-11 items-center rounded-lg px-2 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">
        <span aria-hidden="true" className="mr-2">←</span>Back to Analysis
      </Link>

      <section className="mt-5 text-center" aria-labelledby="configuration-heading">
        <ol aria-label="Order setup progress" className="mx-auto flex max-w-md items-center">
          <li className="flex flex-1 items-center"><span className="flex size-8 items-center justify-center rounded-full bg-[#243b81] text-sm font-bold text-white">1</span><span className="h-1 flex-1 bg-[#243b81]" /></li>
          <li className="flex flex-1 items-center" aria-current="step"><span className="flex size-8 items-center justify-center rounded-full bg-teal-700 text-sm font-bold text-white">2</span><span className="h-1 flex-1 bg-[#c4c9dc]" /></li>
          <li><span className="flex size-8 items-center justify-center rounded-full bg-[#c4c9dc] text-sm font-bold text-white">3</span></li>
        </ol>
        <h1 id="configuration-heading" className="mt-7 text-4xl font-bold tracking-tight text-[#19285f]">Configuration</h1>
        <p className="mt-3 text-lg text-slate-700">Set your Tarpaulin Printing preferences</p>
      </section>

      <TarpaulinConfigurationForm catalog={catalog} />
      <div className="mx-auto mt-3 w-full max-w-xl">
        <ActiveOrderExit submissionId={submissionId} kind="cancel" label="Cancel" className="flex min-h-11 w-full items-center justify-center rounded-lg border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 hover:text-red-700 active:border-red-400 active:bg-red-100 active:text-red-800 focus-visible:border-red-400 focus-visible:bg-red-50 focus-visible:text-red-700 focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2" />
      </div>
    </div></main>
  </>
}
