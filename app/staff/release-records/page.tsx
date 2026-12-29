import Link from '@/web/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { formatStaffDate, normalizePage } from '../../../lib/staff/branch-admin-workspace'

type SearchParams = Promise<Record<string, string | string[] | undefined>>
type JsonRecord = Record<string, unknown>
type ReleaseRecord = {
  id: number
  orderId: string
  orderReference: string
  customerDisplayName: string
  orderType: 'registered' | 'walk_in'
  actionType: 'order_released' | 'token_regenerated'
  verificationMethod: 'qr_scan' | 'pin_entry' | null
  occurredAt: string
}

function isRecord(value: unknown): value is JsonRecord { return typeof value === 'object' && value !== null && !Array.isArray(value) }

function parseRecords(value: unknown) {
  if (!isRecord(value) || !Array.isArray(value.items) || !Number.isSafeInteger(value.total_count) ||
      !Number.isSafeInteger(value.current_page) || value.page_size !== 25 || !Number.isSafeInteger(value.total_pages)) return null
  const items = value.items.map((row): ReleaseRecord | null => {
    if (!isRecord(row) || typeof row.id !== 'number' || !Number.isSafeInteger(row.id) || typeof row.order_id !== 'string' ||
        typeof row.order_reference !== 'string' || typeof row.customer_display_name !== 'string' ||
        (row.order_type !== 'registered' && row.order_type !== 'walk_in') ||
        (row.action_type !== 'order_released' && row.action_type !== 'token_regenerated') ||
        (row.verification_method !== null && row.verification_method !== 'qr_scan' && row.verification_method !== 'pin_entry') ||
        typeof row.occurred_at !== 'string') return null
    return { id: row.id, orderId: row.order_id, orderReference: row.order_reference,
      customerDisplayName: row.customer_display_name, orderType: row.order_type,
      actionType: row.action_type, verificationMethod: row.verification_method, occurredAt: row.occurred_at }
  })
  if (items.some((item) => item === null)) return null
  return { items: items as ReleaseRecord[], totalCount: value.total_count as number,
    currentPage: value.current_page as number, totalPages: value.total_pages as number }
}

const verificationLabels = { qr_scan: 'QR Scan', pin_entry: 'PIN Entry' } as const

function getPaginationItems(currentPage: number, totalPages: number) {
  if (totalPages <= 7) return Array.from({ length: totalPages }, (_, index) => index + 1)

  const safeCurrentPage = Math.min(Math.max(currentPage, 1), totalPages)
  const pages = safeCurrentPage <= 4
    ? [1, 2, 3, 4, 5, totalPages]
    : safeCurrentPage >= totalPages - 3
      ? [1, totalPages - 4, totalPages - 3, totalPages - 2, totalPages - 1, totalPages]
      : [1, safeCurrentPage - 1, safeCurrentPage, safeCurrentPage + 1, totalPages]

  return pages.flatMap((page, index) => {
    const previousPage = pages[index - 1]
    return previousPage && page - previousPage > 1 ? [`ellipsis-${previousPage}-${page}`, page] : [page]
  })
}

export default async function ReleaseRecordsPage({ searchParams }: { searchParams: SearchParams }) {
  const page = normalizePage((await searchParams).page)
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_admin_release_records', { p_page: page })
  const records = error ? null : parseRecords(data)
  if (!records) throw new Error('SwiftPress could not load Release Records.')

  return <main className="min-w-0 px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto min-w-0 max-w-[90rem]">
    <header><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Release Records</h1><p className="mt-2 text-slate-600">Claim release history for your assigned branch.</p></header>
    <section className="mt-7 overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm" aria-labelledby="release-records-heading">
      <div className="flex flex-col gap-3 border-b border-slate-200 px-4 py-5 sm:flex-row sm:items-center sm:justify-between sm:px-6"><div><h2 id="release-records-heading" className="text-xl font-extrabold text-[#19285f]">Audit Trail</h2><p className="mt-1 text-sm text-slate-500">Release activity, newest first.</p></div><p className="text-sm font-medium text-slate-500"><strong className="font-semibold tabular-nums text-slate-700">{records.totalCount} record{records.totalCount === 1 ? '' : 's'}</strong><span aria-hidden="true" className="mx-1.5 text-slate-300">·</span><span>25 per page</span></p></div>
      <div className="max-h-[38rem] overflow-auto"><table className="min-w-[58rem] w-full text-left text-sm"><thead className="sticky top-0 z-10 bg-slate-100 text-xs uppercase tracking-wide text-[#19285f]"><tr><th className="px-4 py-3 font-bold sm:px-6">Record #</th><th className="px-4 py-3 font-bold">Timestamp</th><th className="px-4 py-3 font-bold">Order Reference</th><th className="px-4 py-3 font-bold">Customer</th><th className="px-4 py-3 font-bold">Type</th><th className="px-4 py-3 font-bold">Verification</th><th className="px-4 py-3 font-bold sm:pr-6">Action</th></tr></thead><tbody className="divide-y divide-slate-200">{records.items.length ? records.items.map((record) => <tr key={record.id} className="transition-colors hover:bg-slate-50/80"><td className="px-4 py-3.5 font-bold tabular-nums text-slate-700 sm:px-6">#{record.id}</td><td className="whitespace-nowrap px-4 py-3.5 text-slate-600">{formatStaffDate(record.occurredAt)}</td><td className="px-4 py-3.5"><Link href={`/staff/orders/${record.orderId}`} className="break-all font-semibold text-blue-700 outline-none hover:underline focus-visible:rounded-sm focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">{record.orderReference}</Link></td><td className="max-w-64 break-words px-4 py-3.5 font-medium text-slate-800">{record.customerDisplayName}</td><td className="px-4 py-3.5"><span className={`inline-flex rounded-md px-2.5 py-1 text-xs font-semibold ${record.orderType === 'walk_in' ? 'bg-teal-50 text-teal-800' : 'bg-slate-100 text-slate-700'}`}>{record.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</span></td><td className="px-4 py-3.5">{record.verificationMethod ? <span className="inline-flex rounded-md bg-blue-50 px-2.5 py-1 text-xs font-semibold text-blue-800">{verificationLabels[record.verificationMethod]}</span> : <span className="inline-flex rounded-md bg-slate-100 px-2.5 py-1 text-xs font-semibold text-slate-600">N/A</span>}</td><td className="px-4 py-3.5 sm:pr-6"><span className={`inline-flex rounded-md px-2.5 py-1 text-xs font-semibold ${record.actionType === 'order_released' ? 'bg-teal-50 text-teal-800' : 'bg-amber-50 text-amber-800'}`}>{record.actionType === 'order_released' ? 'Released' : 'Token Regenerated'}</span></td></tr>) : <tr><td colSpan={7} className="px-6 py-10 text-center"><svg aria-hidden="true" viewBox="0 0 24 24" className="mx-auto size-9 fill-none stroke-slate-400 stroke-[1.6]" strokeLinecap="round" strokeLinejoin="round"><path d="M6 3h9l3 3v15H6z"/><path d="M15 3v4h4M9 12h6M9 16h4"/></svg><p className="mt-3 font-semibold text-slate-700">{records.totalCount === 0 ? 'No release records yet.' : 'No records are available on this page.'}</p><p className="mt-1 text-sm text-slate-500">{records.totalCount === 0 ? 'Release activity for this branch will appear here.' : 'Return to an available page to continue reviewing the audit trail.'}</p>{records.totalCount > 0 && records.totalPages > 0 ? <Link href={`/staff/release-records?page=${records.totalPages}`} className="mt-4 inline-flex min-h-10 items-center rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-blue-700 outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Go to page {records.totalPages}</Link> : null}</td></tr>}</tbody></table></div>
      {records.totalPages > 1 ? <nav aria-label="Release record pages" className="flex flex-col gap-3 border-t border-slate-200 px-4 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-6"><span className="text-sm font-semibold text-slate-600">Page {records.currentPage} of {records.totalPages}</span><div className="flex flex-wrap items-center gap-1.5">{records.currentPage <= 1 ? <span aria-disabled="true" className="inline-flex min-h-9 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-700 opacity-40"><span aria-hidden="true">‹</span><span className="ml-1">Previous</span></span> : <Link aria-label="Previous page" href={`/staff/release-records?page=${records.currentPage - 1}`} className="inline-flex min-h-9 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-700 outline-none transition hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><span aria-hidden="true">‹</span><span className="ml-1">Previous</span></Link>}{getPaginationItems(records.currentPage, records.totalPages).map((item) => typeof item === 'string' ? <span key={item} aria-hidden="true" className="inline-flex min-h-9 min-w-8 items-center justify-center px-1 text-sm text-slate-400">…</span> : item === records.currentPage ? <span key={item} aria-current="page" className="inline-flex min-h-9 min-w-9 items-center justify-center rounded-lg border border-[#19285f] bg-[#19285f] px-2 text-sm font-bold text-white shadow-sm">{item}</span> : <Link key={item} aria-label={`Go to page ${item}`} href={`/staff/release-records?page=${item}`} className="inline-flex min-h-9 min-w-9 items-center justify-center rounded-lg border border-slate-300 bg-white px-2 text-sm font-semibold text-slate-600 outline-none transition hover:border-slate-400 hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">{item}</Link>)}{records.currentPage >= records.totalPages ? <span aria-disabled="true" className="inline-flex min-h-9 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-700 opacity-40"><span className="mr-1">Next</span><span aria-hidden="true">›</span></span> : <Link aria-label="Next page" href={`/staff/release-records?page=${records.currentPage + 1}`} className="inline-flex min-h-9 items-center justify-center rounded-lg border border-slate-300 bg-white px-3 text-sm font-semibold text-slate-700 outline-none transition hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><span className="mr-1">Next</span><span aria-hidden="true">›</span></Link>}</div></nav> : null}
      <div className="flex items-start gap-3 border-t border-slate-200 bg-blue-50/50 px-4 py-3 text-sm text-slate-600 sm:px-6"><svg aria-hidden="true" viewBox="0 0 24 24" className="mt-0.5 size-5 shrink-0 fill-none stroke-blue-700 stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/></svg><p>Release records are append-only. Existing records cannot be edited or deleted.</p></div>
    </section>
  </div></main>
}
