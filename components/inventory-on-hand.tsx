import { inventoryStockPresentation, type InventoryStockItem } from '../lib/inventory/stock-presentation'

// Native disclosure works with keyboard, touch, and server-rendered cards alike.
export function InventoryOnHand({ item }: { item: InventoryStockItem }) {
  const stock = inventoryStockPresentation(item)
  return <div className="min-w-0 max-w-full break-words text-slate-900">
    <span className="block text-3xl font-extrabold tabular-nums leading-tight">{stock.value}</span>
    <span className="mt-0.5 block text-xs font-medium text-slate-600">{stock.label}</span>
    {stock.unverified ? <span className="mt-1 block text-xs font-semibold text-amber-800">Unverified</span> : null}
    {stock.secondary.map(line => <span key={line} className="mt-1 block text-sm font-medium leading-5">{line}</span>)}
    {stock.details.length ? <details className="group/on-hand mt-2 text-xs font-normal leading-5">
      <summary className="w-fit cursor-pointer rounded py-1 font-semibold text-teal-800 underline underline-offset-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">
        <span className="group-open/on-hand:hidden">View details</span><span className="hidden group-open/on-hand:inline">Hide details</span>
      </summary>
      <dl className="mt-1 space-y-2 border-l-2 border-slate-200 pl-2">{stock.details.map(({ label, value }) => <div key={label}><dt className="font-semibold">{label}</dt><dd className="whitespace-pre-line break-words text-slate-600">{value}</dd></div>)}</dl>
    </details> : null}
  </div>
}
