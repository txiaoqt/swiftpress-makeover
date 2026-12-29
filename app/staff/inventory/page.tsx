import { ProtectedScreen } from '@/components/layout/protected-screen'
import { RememberSummary } from '@/components/layout/screen-preview'
import Link from '@/web/link'

import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { parseBranchInventory } from '../../../lib/staff/branch-inventory-read'
import { BranchInventoryLive } from './branch-inventory-live'

export default function BranchInventoryPage() {
  return (
    <ProtectedScreen role="branch_admin" title="Inventory">
      <Content />
    </ProtectedScreen>
  )
}

async function Content() {
  const { supabase, branchId } = await requireBranchAdmin()
  const [{ data, error }, { data: claims, error: claimsError }] = await Promise.all([
    supabase.rpc('get_branch_inventory'), supabase.auth.getClaims(),
  ])
  if (error) throw new Error('SwiftPress could not load assigned-branch inventory.')
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify inventory access.')

  const items = parseBranchInventory(data)
  return <main className="min-h-screen min-w-0 bg-slate-50 px-4 py-8 sm:px-6 lg:px-8 lg:py-10">
    <RememberSummary facts={{ 'Inventory items': items.length, Categories: new Set(items.map(item => item.category)).size }} />
    <div className="mx-auto min-w-0 max-w-[90rem]">
      <header className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Inventory</h1><p className="mt-2 text-slate-600">View assigned-branch stock levels, thresholds, and movement history.</p></div>
        <nav aria-label="Inventory links" className="flex flex-wrap gap-2">
          <Link href="/staff/inventory-transactions" className="inline-flex min-h-11 items-center rounded-lg border border-teal-200 bg-teal-50/70 px-4 font-semibold text-[#123f5b]">View Inventory Transactions</Link>
        </nav>
      </header>
      <Link href="/staff/inventory/transfers" className="mt-4 inline-flex min-h-11 items-center rounded-lg border border-teal-200 bg-teal-50/70 px-4 font-semibold text-[#123f5b]">Request Stocks</Link>
      <BranchInventoryLive key={`${claims.claims.sub}:${branchId}`} accountId={claims.claims.sub} branchId={branchId} initial={items} />
    </div>
  </main>
}
