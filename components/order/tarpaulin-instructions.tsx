import { tarpaulinOrientationLabels, type TarpaulinInstructions as Instructions } from '../../lib/order/registered-customer-tarpaulin'

export function TarpaulinInstructions({ configuration: c }: { configuration: Instructions }) {
  const orientation = c.orientation === 'portrait'
    ? tarpaulinOrientationLabels.portrait
    : c.orientation === 'landscape'
      ? tarpaulinOrientationLabels.landscape
      : c.orientation
  const rows = [
    ['Requested size', `${c.requested_width_ft} ft wide × ${c.requested_height_ft} ft high`],
    ['Orientation', orientation], ['Material', c.material_name_snapshot], ['Quantity', String(c.quantity)],
    ['Eyelets', `${c.eyelets === 'perimeter_eyelets' ? 'Perimeter' : 'Four-corner'} · ${c.eyelet_installed_units} installed in total · ${c.eyelet_chargeable_units} additional charged`],
    ['Hemming', c.hemming_units ? `All sides · ${c.hemming_units} linear ft in total` : 'No Hemming'],
    ['Layout / Design', c.layout_design ? 'Included · customer approval required before production' : 'Print-ready artwork'],
  ]
  return <dl className="grid gap-4 sm:grid-cols-2">{rows.map(([label, value]) => <div key={label}>
    <dt className="text-sm text-slate-500">{label}</dt><dd className="mt-1 font-semibold text-[#19285f]">{value}</dd>
  </div>)}{c.layout_design && typeof c.layout_design_instructions === 'string' && c.layout_design_instructions.trim() ? <div className="sm:col-span-2">
    <dt className="text-sm text-slate-500">Layout / Design Instructions</dt>
    <dd className="mt-1 whitespace-pre-wrap break-words font-semibold text-[#19285f]">{c.layout_design_instructions}</dd>
  </div> : null}</dl>
}
