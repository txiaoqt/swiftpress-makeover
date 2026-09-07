import type { TarpaulinInstructions as Instructions } from '../../lib/order/registered-customer-tarpaulin'

export function TarpaulinInstructions({ configuration: c }: { configuration: Instructions }) {
  const rows = [
    ['Requested size', `${c.requested_width_ft} ft wide × ${c.requested_height_ft} ft high`],
    ['Orientation', c.orientation], ['Material', c.material_name_snapshot], ['Quantity', String(c.quantity)],
    ['Eyelets', `${c.eyelets === 'perimeter_eyelets' ? 'Perimeter' : 'Four-corner'} · ${c.eyelet_installed_units} installed in total · ${c.eyelet_chargeable_units} additional charged`],
    ['Hemming', c.hemming_units ? `All sides · ${c.hemming_units} linear ft in total` : 'No Hemming'],
    ['Layout / Design', c.layout_design ? 'Included · customer approval required before production' : 'Print-ready artwork'],
  ]
  return <dl className="grid gap-4 sm:grid-cols-2">{rows.map(([label, value]) => <div key={label}>
    <dt className="text-sm text-slate-500">{label}</dt><dd className="mt-1 font-semibold text-[#19285f]">{value}</dd>
  </div>)}</dl>
}
