import { ProtectedScreen } from '@/components/layout/protected-screen'
import { RememberSummary } from '@/components/layout/screen-preview'
import { randomUUID } from 'node:crypto'
import Link from '@/web/link'
import { requireSuperAdmin } from '../../../lib/auth/super-admin'

import { InventoryAdministrationLive } from '../../../components/super-admin/inventory-administration-live'
import { getInventoryAdministration } from '../../../lib/super-admin/inventory-administration'

type Search = { branch?: string | string[]; page?: string | string[] }

export default function InventoryPage({ searchParams }: { searchParams: Promise<Search> }) {
  return (
    <ProtectedScreen role="super_admin" title="Inventory Administration" filters={searchParams}>
      <Content searchParams={searchParams} />
    </ProtectedScreen>
  )
}

async function Content({ searchParams }: { searchParams: Promise<Search> }) {
  const query = await searchParams
  if (Array.isArray(query.branch)) throw new Error('Invalid branch selection.')
  const branchId = typeof query.branch === 'string' && query.branch ? query.branch : null
  const requestedPage = typeof query.page === 'string' && /^\d+$/.test(query.page) ? Number(query.page) : 1
  const page = Number.isSafeInteger(requestedPage) && requestedPage > 0 && requestedPage <= 2147483647 ? requestedPage : 1
  const workspace = await getInventoryAdministration(branchId, page)
  const { supabase } = await requireSuperAdmin()
  const { data: claims, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || !claims?.claims?.sub) throw new Error('SwiftPress could not verify inventory access.')
  const requestKeys = Object.fromEntries(workspace.inventory.items.map(item => [item.inventory_item_id,
    { restock: randomUUID(), adjustment: randomUUID() }]))
  const { summary } = workspace.inventory
  return <>
    <RememberSummary facts={{ 'Branches': summary.branch_count, 'Low stock': summary.low_stock_count, 'Out of stock': summary.out_of_stock_count }} />
    <div className="bg-slate-50 px-4 pt-6 sm:px-6"><Link href="/super-admin/inventory/transfers"
    className="inline-flex min-h-11 items-center rounded-lg border border-teal-200 bg-teal-50 px-4 font-semibold text-[#123f5b]">
    Review interbranch stock requests</Link></div>
    <InventoryAdministrationLive key={`${claims.claims.sub}:${branchId ?? 'all'}:${page}`} accountId={claims.claims.sub}
      branchId={branchId} page={page} workspace={workspace} requestKeys={requestKeys} /></>
}
