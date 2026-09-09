import Link from 'next/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { formatStaffDate, getBranchAdminContext, normalizePage } from '../../../lib/staff/branch-admin-workspace'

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

export default async function ReleaseRecordsPage({ searchParams }: { searchParams: SearchParams }) {
  const page = normalizePage((await searchParams).page)
  const [{ supabase }, context] = await Promise.all([requireBranchAdmin(), getBranchAdminContext()])
  const { data, error } = await supabase.rpc('get_branch_admin_release_records', { p_page: page })
  const records = error ? null : parseRecords(data)
  if (!records) throw new Error('SwiftPress could not load Release Records.')

  return <main className="px-4 py-8 sm:px-6 lg:px-8 lg:py-10"><div className="mx-auto max-w-7xl">
    <header><p className="text-sm font-bold uppercase tracking-[0.15em] text-teal-700">{context.branch.name}</p><h1 className="mt-2 text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Release Records</h1><p className="mt-2 text-slate-600">Append-only claim release history for your assigned branch.</p></header>
    <section className="mt-7 overflow-hidden rounded-2xl border border-[#123f5b] bg-slate-100 p-3 shadow-sm sm:p-5" aria-labelledby="release-records-heading"><div className="mb-4 flex flex-wrap items-end justify-between gap-3"><div><h2 id="release-records-heading" className="text-xl font-extrabold text-[#19285f]">Audit trail</h2><p className="mt-1 text-sm text-slate-500">{records.totalCount} record{records.totalCount === 1 ? '' : 's'} · newest first</p></div><p className="rounded-full bg-white px-3 py-1 text-xs font-bold text-slate-600">25 per page</p></div>
      <div className="max-h-[38rem] overflow-auto rounded-xl border border-slate-200 bg-white"><table className="min-w-[58rem] w-full text-left"><thead className="sticky top-0 z-10 bg-[#243b81] text-white"><tr><th className="px-4 py-3">Record #</th><th className="px-4 py-3">Timestamp</th><th className="px-4 py-3">Order Reference</th><th className="px-4 py-3">Customer</th><th className="px-4 py-3">Type</th><th className="px-4 py-3">Verification</th><th className="px-4 py-3">Action</th></tr></thead><tbody className="divide-y divide-slate-200">{records.items.length ? records.items.map((record) => <tr key={record.id} className="hover:bg-slate-50"><td className="px-4 py-4 font-bold">#{record.id}</td><td className="whitespace-nowrap px-4 py-4">{formatStaffDate(record.occurredAt)}</td><td className="px-4 py-4"><Link href={`/staff/orders/${record.orderId}`} className="font-bold text-blue-700 hover:underline">{record.orderReference}</Link></td><td className="px-4 py-4 font-semibold">{record.customerDisplayName}</td><td className="px-4 py-4">{record.orderType === 'walk_in' ? 'Walk-in' : 'Registered'}</td><td className="px-4 py-4">{record.verificationMethod ? verificationLabels[record.verificationMethod] : 'N/A'}</td><td className="px-4 py-4"><span className={`inline-flex rounded-md border px-3 py-1 text-sm font-bold ${record.actionType === 'order_released' ? 'border-emerald-300 bg-emerald-50 text-emerald-700' : 'border-amber-300 bg-amber-50 text-amber-700'}`}>{record.actionType === 'order_released' ? 'Released' : 'Token Regenerated'}</span></td></tr>) : <tr><td colSpan={7} className="px-6 py-12 text-center text-slate-500">No release records are available for this branch.</td></tr>}</tbody></table></div>
      {records.totalPages > 1 ? <nav aria-label="Release record pages" className="mt-5 flex items-center justify-between"><Link aria-disabled={records.currentPage <= 1} href={`/staff/release-records?page=${Math.max(1, records.currentPage - 1)}`} className={`rounded-lg border bg-white px-4 py-2 text-sm font-bold ${records.currentPage <= 1 ? 'pointer-events-none opacity-40' : 'hover:bg-slate-50'}`}>Previous</Link><span className="text-sm font-semibold text-slate-600">Page {records.currentPage} of {records.totalPages}</span><Link aria-disabled={records.currentPage >= records.totalPages} href={`/staff/release-records?page=${Math.min(records.totalPages, records.currentPage + 1)}`} className={`rounded-lg border bg-white px-4 py-2 text-sm font-bold ${records.currentPage >= records.totalPages ? 'pointer-events-none opacity-40' : 'hover:bg-slate-50'}`}>Next</Link></nav> : null}
    </section>
    <p className="mt-4 text-sm text-slate-500">Release records are append-only and cannot be edited or deleted from this workspace.</p>
  </div></main>
}
