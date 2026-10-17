import Link from 'next/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { parseBranchInventory } from '../../../lib/staff/branch-inventory-read'
import { BranchInventoryLive } from './branch-inventory-live'

export default async function BranchInventoryPage() {
  const { supabase, branchId } = await requireBranchAdmin()
  const [{ data, error }, { data: claims, error: claimsError }] = await Promise.all([
    supabase.rpc('get_branch_inventory'), supabase.auth.getClaims(),
  ])
  if (error) throw new Error('SwiftPress could not load assigned-branch inventory.')
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify inventory access.')

  return <main className="min-h-screen min-w-0 bg-slate-50 px-4 py-8 sm:px-6 lg:px-8 lg:py-10">
    <div className="mx-auto min-w-0 max-w-[90rem]">
      <header className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Inventory</h1><p className="mt-2 text-slate-600">View assigned-branch stock levels, thresholds, and movement history.</p></div>
        <nav aria-label="Inventory links" className="flex flex-wrap gap-2">
          <Link href="/staff/inventory/transfers" className="inline-flex min-h-11 items-center rounded-lg border border-teal-200 bg-teal-50/70 px-4 font-semibold text-[#123f5b]">Stock requests and transfers</Link>
          <Link href="/staff/inventory-transactions" className="inline-flex min-h-11 items-center rounded-lg border border-teal-200 bg-teal-50/70 px-4 font-semibold text-[#123f5b]">View Inventory Transactions</Link>
        </nav>
      </header>
      <BranchInventoryLive key={`${claims.claims.sub}:${branchId}`} accountId={claims.claims.sub} branchId={branchId} initial={parseBranchInventory(data)} />
    </div>
  </main>
}
