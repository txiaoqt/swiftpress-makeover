'use client'

import { useActionState } from 'react'
import { configurePrinterInkAction, updateInventoryPackageAction } from '../../app/super-admin/configuration/physical-inventory-actions'
import type { PhysicalInventoryConfiguration, PhysicalInventoryItem } from '../../lib/super-admin/physical-inventory-configuration'
import { inventoryQuantity, inventoryUnitLabel } from '../../lib/inventory/unit-presentation'

const control = 'mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const panel = 'rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6'
const initial = { status: 'idle' as const, message: '' }
const channels = ['black_ink','cyan_ink','magenta_ink','yellow_ink'] as const
const nonInkPackageCodes = ['short_bond_paper','long_bond_paper','a4_bond_paper',
  'a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper',
  'a4_c2s_matte_150_paper','a5_c2s_matte_150_paper','lamination_unit','tarpaulin_eyelets','tarpaulin_hem_tape_meter']
function Quantity({ name, label, whole = false, zero = false, value }: { name: string; label: string; whole?: boolean; zero?: boolean; value?: unknown }) {
  return <label className="block text-sm">{label}<input name={name} className={control} type="number" min={zero ? 0 : whole ? 1 : 0.0001} max={9999999999} step={whole ? 1 : 0.0001} defaultValue={typeof value === 'number' || typeof value === 'string' ? value : undefined} required /></label>
}
function PrinterInk({ configuration, pool, requestId }: { configuration: PhysicalInventoryConfiguration; pool: 'standard' | 'tarpaulin'; requestId: string }) {
  const [state, action, pending] = useActionState(configurePrinterInkAction, initial)
  const codes = channels.map(code => pool === 'standard' ? code : `tarpaulin_${code}`)
  const active = configuration.items.some(item => codes.includes(item.code) && item.is_active)
  const parameter = (code: string, service: string, key: string) => configuration.rules.find(rule => rule.item_code === code && rule.service_code === service)?.parameters[key]
  const expected = configuration.rules.filter(rule => codes.includes(rule.item_code)).toSorted((a,b) => a.item_code.localeCompare(b.item_code) || a.service_code.localeCompare(b.service_code))
  return <section className="mt-5 border-t border-slate-200 pt-5">
    <h3 className="text-lg font-bold text-[#17365d]">{pool === 'standard' ? 'Standard Printer Ink' : 'Tarpaulin Printer Ink'}</h3>
    <p className="mt-2 text-sm text-slate-600">{active ? 'Physical channels are active. Maintain container types and capacities here; branch thresholds remain in Inventory Administration.' : 'Legacy inventory remains authoritative until complete calibration and explicit physical openings are supplied. All four channels activate atomically.'}</p>
      <details className="mt-4"><summary className="cursor-pointer font-semibold text-teal-800">{active ? 'Edit internal ink calibration' : 'Configure atomic ink cutover'}</summary>
        <form action={action} className="mt-4 space-y-5" aria-busy={pending}>
          <input type="hidden" name="expected_calibration" value={JSON.stringify(expected)} /><input type="hidden" name="pool" value={pool} /><input type="hidden" name="request_id" value={requestId} />
          <fieldset disabled={pending} className="space-y-5"><legend className="sr-only">Printer calibration and physical openings</legend>
            <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">{codes.map(code => <fieldset key={code} className="space-y-3"><legend className="font-semibold">{configuration.items.find(item => item.code === code)?.display_name}</legend>
              {!active ? <><label className="block text-sm">Container type<select name={`${code}_container_type`} className={control} required defaultValue=""><option value="" disabled>Select container</option>{['bottle','pack','cartridge'].map(unit => <option key={unit} value={unit}>{inventoryUnitLabel(unit)}</option>)}</select></label>
              <Quantity name={`${code}_capacity_ml`} label="Capacity (mL per container)" whole />
              <Quantity name={`${code}_minimum_threshold_ml`} label="Minimum threshold (mL)" whole zero /></> : <p className="text-sm text-slate-600">Container: {inventoryUnitLabel(configuration.items.find(item => item.code === code)?.reporting_unit ?? 'unit')}</p>}
              {pool === 'tarpaulin' ? <Quantity name={`${code}_ml_per_square_foot`} label="Provisional mL per printed square foot" value={parameter(code, 'tarpaulin_printing', 'ml_per_square_foot')} /> : null}
            </fieldset>)}</div>
            {pool === 'standard' ? <>
              <div className="grid gap-4 sm:grid-cols-3"><Quantity name="black_ml_per_coverage_equivalent" label="Black mL per coverage-equivalent unit" value={parameter('black_ink','bw_print','ml_per_coverage_equivalent')} /><Quantity name="equal_cmy_ml_per_channel_coverage_equivalent" label="Equal C/M/Y mL per channel per coverage-equivalent unit" value={parameter('cyan_ink','colored_print','ml_per_coverage_equivalent')} /><Quantity name="book_binding_medium_ml_per_page" label="Book Binding medium total mL per production page" value={parameter('black_ink','book_binding','total_ml_per_page')} /></div>
              <p className="text-sm text-slate-600">B&W and Colored retain coverage ÷ 5 × copies. Book Binding uses locked pages × copies, with half assigned to Black and one sixth each to Cyan, Magenta and Yellow. These are internal estimates.</p>
              <div className="overflow-x-auto"><table className="min-w-full text-left text-sm"><caption className="pb-3 text-left font-semibold">Photo internal mL per produced piece by physical size and channel</caption><thead><tr><th className="p-2">Size</th>{channels.map(code => <th key={code} className="p-2">{code.replace('_ink','')}</th>)}</tr></thead><tbody>{configuration.photo_sizes.map(size => <tr key={size}><th className="p-2">{size.replaceAll('_',' ')}</th>{channels.map(code => <td className="p-2" key={code}><Quantity name={`photo_${size}_${code}`} label={`${size} ${code.replace('_ink','')} mL`} value={(parameter(code, 'photo_print', 'ml_per_piece') as Record<string, unknown> | undefined)?.[size]} /></td>)}</tr>)}</tbody></table></div>
              <p className="text-sm text-slate-600">Photo packages use locked component sizes and counts. Photo remains outside AFA and retains fractional A4-equivalent paper deduction.</p>
            </> : <p className="text-sm text-slate-600">Each Tarpaulin channel uses its own supplied mL per square foot coefficient. Aggregate allowance balances are preserved as history and never split into channels.</p>}
            {!active ? <div className="overflow-x-auto"><table className="min-w-full text-left text-sm"><caption className="pb-3 text-left font-semibold">Explicit physical opening stock for every branch (whole mL)</caption><thead><tr><th className="p-2">Branch</th>{codes.map(code => <th key={code} className="p-2">{code.replace('tarpaulin_','').replace('_ink','')}</th>)}</tr></thead><tbody>{configuration.branches.map(branch => <tr key={branch.id}><th className="p-2">{branch.name}</th>{codes.map(code => <td key={code} className="p-2"><Quantity name={`${branch.id}_${code}`} label={`${branch.name} ${code.replace('tarpaulin_','').replace('_ink','')} opening`} whole zero /></td>)}</tr>)}</tbody></table></div> : null}
            {!active ? <p className="text-sm text-slate-600">Enter counted openings, including explicit zero where appropriate. Positive openings become System movements. Legacy balances are never converted to ink mL.</p> : null}
            <button className="min-h-11 rounded-lg bg-teal-700 px-4 font-semibold text-white disabled:opacity-50" disabled={pending}>{pending ? 'Saving...' : active ? 'Save ink calibration' : 'Activate configured physical ink'}</button>
          </fieldset>{state.message ? <p role={state.status === 'error' ? 'alert' : 'status'} className="text-sm">{state.message}</p> : null}
        </form>
      </details>
      {active ? <div className="mt-4" aria-label={`${pool === 'standard' ? 'Standard' : 'Tarpaulin'} ink container maintenance`}>{configuration.items.filter(item => codes.includes(item.code) && item.is_active).map(item => <PackageEditor key={item.id} item={item} ink />)}</div> : null}
  </section>
}
function PackageEditor({ item, ink = false }: { item: PhysicalInventoryItem; ink?: boolean }) {
  const [state, action, pending] = useActionState(updateInventoryPackageAction, initial)
  const units = item.base_unit === 'milliliter' ? ['bottle','pack','cartridge'] : item.code === 'tarpaulin_eyelets' ? ['pack'] : item.base_unit === 'meter' ? ['roll'] : ['ream']
  return <details className="border-t border-slate-200 py-3"><summary className="cursor-pointer text-sm font-semibold">{item.display_name} · Base: {inventoryUnitLabel(item.base_unit)} · {item.reporting_unit ? `1 ${inventoryUnitLabel(item.reporting_unit)} = ${inventoryQuantity(item.units_per_reporting_unit)}` : 'Package not yet configured'}</summary>
    <form action={action} className="mt-4" aria-busy={pending}>
      <input type="hidden" name="inventory_item_id" value={item.id} /><input type="hidden" name="expected" value={JSON.stringify({ reporting_unit: item.reporting_unit, capacity: item.units_per_reporting_unit })} />
      <fieldset disabled={pending} className="grid gap-4 sm:grid-cols-3"><legend className="sr-only">{item.display_name} package conversion</legend>
        <label className="text-sm">{ink ? 'Container type' : 'Reporting / Package unit'}<select className={control} name="reporting_unit" defaultValue={item.reporting_unit ?? units[0]}>{units.map(unit => <option key={unit} value={unit}>{inventoryUnitLabel(unit)}</option>)}</select></label>
        <Quantity name="capacity" label={ink ? 'Capacity (mL per container)' : `${inventoryUnitLabel(item.base_unit)} per package`} whole={item.base_unit !== 'meter'} value={item.units_per_reporting_unit} />
        <button disabled={pending} className="mt-auto min-h-11 rounded-lg bg-teal-700 px-4 font-semibold text-white disabled:opacity-50">Save conversion</button>
      </fieldset>{state.message ? <p role={state.status === 'error' ? 'alert' : 'status'} className="mt-3 text-sm">{state.message}</p> : null}
    </form>
  </details>
}
export function PhysicalInventoryPrinting({ configuration, requestIds }: { configuration: PhysicalInventoryConfiguration | null; requestIds: { standard: string; tarpaulin: string } }) {
  const configurable = configuration?.items.filter(item => item.is_active && nonInkPackageCodes.includes(item.code)) ?? []
  return <>
    <section id="ink-configuration" className={panel}><h2 className="text-xl font-bold text-[#17365d]">Ink Configuration</h2>{configuration ? <><PrinterInk configuration={configuration} pool="standard" requestId={requestIds.standard} /><PrinterInk configuration={configuration} pool="tarpaulin" requestId={requestIds.tarpaulin} /></> : <p className="mt-2 text-sm text-slate-600">Unavailable until the physical inventory database correction is applied. Existing inventory workflows remain available.</p>}</section>
    <section id="inventory-units" className={panel}><h2 className="text-xl font-bold text-[#17365d]">Inventory Units</h2><p className="mt-2 text-sm text-slate-600">Base units are fixed. Configure approved supplier/package conversions. Document-paper conversions are item-specific; Photo paper and vinyl have no invented package sizes.</p>{configuration ? <div className="mt-4">{configurable.map(item => <PackageEditor key={item.id} item={item} />)}</div> : <p className="mt-3 text-sm text-slate-600">Unavailable until the database correction is applied.</p>}</section>
  </>
}
