import { inventoryQuantity as formatQuantity, inventoryUnit as readableUnit, inventoryThresholdPresentation } from '../../../lib/inventory/unit-presentation'
import type { BottleAccounting, PackageAccounting, ThresholdIntent } from '../../../lib/inventory/unit-presentation'
import type { PhotoPaperAccounting } from '../../../lib/inventory/photo-paper'
import type { PhysicalPackageDetails } from '../../../lib/inventory/stock-presentation'
import { InventoryOnHand, InventoryOnHandProvider, InventoryOnHandDetails } from '../../../components/inventory-on-hand'

export type BranchInventoryItem = {
  inventoryItemId: string
  code: string
  displayName: string
  category: string
  baseUnit: string
  reportingUnit: string | null
  unitsPerReportingUnit: number
  quantityOnHand: number
  minimumThreshold: number
  logicalBottles?: BottleAccounting
  logicalPackages?: PackageAccounting
  logicalPhotoPaper?: PhotoPaperAccounting
  physicalPackageDetails?: PhysicalPackageDetails
  thresholdIntent?: ThresholdIntent
}

const categoryPresentation: Record<string, { label: string; style: string }> = {
  binding: { label: 'Binding', style: 'bg-violet-50 text-violet-700' },
  finishing: { label: 'Finishing', style: 'bg-cyan-50 text-cyan-700' },
  ink_toner: { label: 'Ink & Toner', style: 'bg-blue-50 text-blue-700' },
  paper: { label: 'Paper', style: 'bg-slate-100 text-slate-700' },
  photo_paper: { label: 'Photo Paper', style: 'bg-fuchsia-50 text-fuchsia-700' },
  tarpaulin: { label: 'Tarpaulin', style: 'bg-teal-50 text-teal-700' },
}

export function InventoryRestockCard({ item }: { item: BranchInventoryItem }) {
  const packagedThreshold = item.reportingUnit && item.reportingUnit !== item.baseUnit
  const stockStatus = item.quantityOnHand === 0 ? 'out_of_stock' : item.quantityOnHand <= item.minimumThreshold ? 'low_stock' : 'in_stock'
  const category = categoryPresentation[item.category] ?? { label: item.category.replaceAll('_', ' '), style: 'bg-slate-100 text-slate-700' }

  return <InventoryOnHandProvider><article className="rounded-xl border border-slate-200 bg-white p-4 sm:p-5">
    <div className="flex items-start justify-between gap-4">
      <span className={`inline-flex rounded-full px-2.5 py-1 text-xs font-bold ${category.style}`}>{category.label}</span>
      <span className={`inline-flex shrink-0 items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-bold ${stockStatus === 'out_of_stock' ? 'bg-red-100 text-red-800' : stockStatus === 'low_stock' ? 'bg-amber-100 text-amber-800' : 'bg-emerald-100 text-emerald-800'}`}><svg aria-hidden="true" viewBox="0 0 20 20" className="size-3.5 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round">{stockStatus === 'in_stock' ? <path d="m5 10 3 3 7-7"/> : <><circle cx="10" cy="10" r="7"/><path d="M10 6v5M10 14h.01"/></>}</svg>{stockStatus === 'out_of_stock' ? 'Out of Stock' : stockStatus === 'low_stock' ? 'Low Stock' : 'In Stock'}</span>
    </div>
    <h2 className="mt-3 text-xl font-bold text-[#19285f] [overflow-wrap:anywhere]">{item.displayName}</h2>
    {item.code === 'black_ink' ? <p className="mt-3 text-sm text-slate-600">Black ink consumption uses provisional coverage estimation, not printer-sensor measurement.</p> : ['black_toner_yield','colored_toner_yield'].includes(item.code) ? <p className="mt-3 text-sm text-slate-600">Legacy page-yield allowance; this is not measured physical ink.</p> : null}
    <dl className="mt-3 grid min-w-0 divide-y divide-slate-200 text-sm sm:grid-cols-3 sm:divide-x sm:divide-y-0">
      <div className="flex min-w-0 flex-col justify-start break-words py-2.5 sm:px-4 sm:first:pl-0"><dt className="text-xs font-medium text-slate-500">On Hand</dt><dd className="mt-1"><InventoryOnHand item={item} /></dd></div>
      <div className="flex min-w-0 flex-col justify-start break-words py-2.5 sm:px-4"><dt className="text-xs font-medium text-slate-500">Minimum Threshold</dt><dd className="mt-1 break-words text-xl font-bold tabular-nums text-[#19285f]">{packagedThreshold ? inventoryThresholdPresentation(item) : formatQuantity(item.minimumThreshold)}</dd><p className="mt-0.5 text-xs text-slate-500">{!packagedThreshold ? readableUnit(item.baseUnit, item.minimumThreshold) : null}</p></div>
      <div className="flex min-w-0 flex-col justify-start break-words py-2.5 sm:px-4 sm:last:pr-0"><dt className="text-xs font-medium text-slate-500">Reporting / Package Unit</dt><dd className="mt-1 text-xl font-semibold text-[#19285f]">{item.reportingUnit ? readableUnit(item.reportingUnit) : '—'}</dd></div>
    </dl>
    <InventoryOnHandDetails item={item} />
  </article></InventoryOnHandProvider>
}
