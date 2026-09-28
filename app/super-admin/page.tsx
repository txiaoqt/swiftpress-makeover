import Link from 'next/link'
import { getBranchManagement } from '../../lib/super-admin/branch-management'

export default async function SuperAdminPage() {
  const { counts } = await getBranchManagement()
  return <main className="mx-auto max-w-7xl p-5 sm:p-8">
    <h1 className="text-2xl font-bold text-[#17365d]">Dashboard</h1>
    <p className="mt-2 text-slate-600">SwiftPress branch overview</p>
    <div className="mt-7 grid gap-4 sm:grid-cols-3">
      {([['Total branches', counts.total], ['Active branches', counts.active], ['Inactive branches', counts.inactive]] as const).map(([label, value]) =>
        <section key={label} className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm"><h2 className="text-sm font-semibold text-slate-600">{label}</h2><p className="mt-3 text-3xl font-bold text-[#17365d]">{value}</p></section>)}
    </div>
    <Link href="/super-admin/branches" className="mt-7 inline-flex min-h-11 items-center rounded-xl bg-teal-700 px-5 font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Manage branches</Link>
  </main>
}
