'use client'

import { useActionState, useState } from 'react'
import { configurePrinterInkAction, updateInventoryPackageAction, type PhysicalConfigurationState } from '../../app/super-admin/configuration/physical-inventory-actions'
import type { PhysicalInventoryConfiguration, PhysicalInventoryItem } from '../../lib/super-admin/physical-inventory-configuration'
import { inventoryQuantity, inventoryUnit, inventoryUnitLabel } from '../../lib/inventory/unit-presentation'

const control = 'mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const panel = 'rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6'
const button = 'min-h-11 rounded-lg bg-teal-700 px-4 font-semibold text-white outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:opacity-50'
const initial: PhysicalConfigurationState = { status: 'idle', message: '' }
const channels = ['black_ink','cyan_ink','magenta_ink','yellow_ink'] as const
const channelNames = ['Black', 'Cyan', 'Magenta', 'Yellow']
const documentCodes = ['short_bond_paper','long_bond_paper','a4_bond_paper',
  'a4_c2s_glossy_120_paper','a5_c2s_glossy_120_paper','a4_c2s_glossy_150_paper','a5_c2s_glossy_150_paper',
  'a4_c2s_matte_150_paper','a5_c2s_matte_150_paper']
const nonInkPackageCodes = [...documentCodes, 'lamination_unit','tarpaulin_eyelets','tarpaulin_hem_tape_meter']
const materialGroups = [
  { title: 'Paper & Print Media', codes: documentCodes },
  { title: 'Photo Paper', codes: ['a4_matte_photo_paper','a4_glossy_photo_paper'] },
  { title: 'Lamination', codes: ['lamination_unit'] },
  { title: 'Finishing Materials', codes: ['folder_long','folder_short','expanding_envelope_long','expanding_envelope_short','brown_envelope_long','brown_envelope_short'] },
  { title: 'Tarpaulin Materials', codes: ['tarpaulin_eyelets','tarpaulin_hem_tape_meter','tarpaulin_vinyl_10oz','tarpaulin_vinyl_13oz','tarpaulin_vinyl_15oz'] },
]
const photoSizeLabels: Record<string, string> = {
  '1x1': '1×1', '2x2': '2×2', passport: 'Passport / 35×45 mm',
  loose_cute: 'Cute 2×3', loose_wallet: 'Wallet 2.5×3.5',
  loose_3r: '3R', loose_4r: '4R', loose_5r: '5R', loose_8r: '8R',
}
function photoSizeLabel(size: string) {
  return photoSizeLabels[size] ?? size.replace(/^loose_/, '').replaceAll('_', ' ')
}
function Quantity({ name, label, whole = false, zero = false, value, estimate, compact = false, hint }: {
  name: string; label: string; whole?: boolean; zero?: boolean; value?: unknown; estimate?: number; compact?: boolean; hint?: string
}) {
  return <label className="block text-sm">
    <span className={compact ? 'sr-only' : undefined}>{label}</span>
    <input name={name} className={compact ? `${control} mt-0 min-w-20 px-2 tabular-nums` : control} type="number" min={zero ? 0 : whole ? 1 : 0.0001} max={9999999999} step={whole ? 1 : 0.0001} defaultValue={typeof value === 'number' || typeof value === 'string' ? value : ''} placeholder={estimate === undefined ? undefined : String(estimate)} required={estimate === undefined} />
    {hint ? <span className="mt-1 block text-xs text-slate-500">{hint}</span> : null}
  </label>
}
function PrinterInk({ configuration, pool, requestId }: { configuration: PhysicalInventoryConfiguration; pool: 'standard' | 'tarpaulin'; requestId: string }) {
  const [state, action, pending] = useActionState(configurePrinterInkAction, initial)
  const v5 = configuration.physical_model_version === 5
  const defaults = configuration.defaults
  const codes = channels.map(code => pool === 'standard' ? code : `tarpaulin_${code}`)
  const active = configuration.items.some(item => codes.includes(item.code) && item.is_active)
  const parameter = (code: string, service: string, key: string) => {
    const parameters = configuration.rules.find(rule => rule.item_code === code && rule.service_code === service)?.parameters
    if (v5 && key !== 'ml_per_piece' && (parameters?.provenance as { source?: string } | undefined)?.source === 'system_default') return undefined
    return parameters?.[key]
  }
  const photoValue = (code: string, size: string) => {
    const parameters = configuration.rules.find(rule => rule.item_code === code && rule.service_code === 'photo_print')?.parameters
    if (v5 && (parameters?.provenance as Record<string, { source?: string }> | undefined)?.[size]?.source === 'system_default') return undefined
    return (parameters?.ml_per_piece as Record<string, unknown> | undefined)?.[size]
  }
  const expected = configuration.rules.filter(rule => codes.includes(rule.item_code)).toSorted((a,b) => a.item_code.localeCompare(b.item_code) || a.service_code.localeCompare(b.service_code))
  return <section className="mt-5 border-t border-slate-200 pt-5">
    <h3 className="text-lg font-bold text-[#17365d]">{pool === 'standard' ? 'Standard Printer Ink' : 'Tarpaulin Printer Ink'}</h3>
    <p className="mt-1 text-sm text-slate-600">Manage ink containers and usage estimates.</p>
    {active ? <div className="mt-4" aria-label={`${pool === 'standard' ? 'Standard' : 'Tarpaulin'} ink container maintenance`}>
      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{configuration.items.filter(item => codes.includes(item.code) && item.is_active).map(item => <PackageEditor key={item.id} item={item} ink />)}</div>
    </div> : null}
    <details className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-4">
      <summary className="order-disclosure cursor-pointer rounded font-semibold text-teal-800 outline-none focus-visible:ring-2 focus-visible:ring-teal-700">{active ? 'Edit ink usage estimates' : 'Configure ink and starting stock'}</summary>
      <form action={action} className="mt-4 space-y-5" aria-busy={pending}>
        <input type="hidden" name="expected_calibration" value={JSON.stringify(expected)} /><input type="hidden" name="pool" value={pool} /><input type="hidden" name="request_id" value={requestId} />
        <p className="text-sm text-slate-600">{v5 ? 'Leave estimates blank to use the system default. Enter a value to customize.' : 'Enter the ink usage estimates for each channel.'}</p>
        <fieldset disabled={pending} className="min-w-0 space-y-5"><legend className="sr-only">Printer calibration and physical openings</legend>
          {!active || pool === 'tarpaulin' ? <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{codes.map((code, index) => <fieldset key={code} className="min-w-0 space-y-3 rounded-xl border border-teal-200 bg-teal-50/50 p-3"><legend className="px-1 text-sm font-semibold text-[#17365d]">{channelNames[index]} Ink</legend>
            {!active ? <><label className="block text-sm">Container type<select name={`${code}_container_type`} className={`order-select ${control}`} required defaultValue={v5 && pool === 'standard' ? 'bottle' : ''}><option value="" disabled>Select container</option>{['bottle','pack','cartridge'].map(unit => <option key={unit} value={unit}>{inventoryUnitLabel(unit)}</option>)}</select></label>
              <Quantity name={`${code}_capacity_ml`} label="Capacity (mL)" whole value={v5 && pool === 'standard' ? 65 : undefined} />
              <Quantity name={`${code}_minimum_threshold_ml`} label="Minimum threshold (mL)" whole zero value={v5 && pool === 'standard' ? 65 : undefined} /></> : null}
            {pool === 'tarpaulin' ? <Quantity name={`${code}_ml_per_square_foot`} label={`${channelNames[index]} ink per sq ft`} estimate={v5 ? Number(defaults?.tarpaulin_ml_per_square_foot) : undefined} value={active ? parameter(code, 'tarpaulin_printing', 'ml_per_square_foot') : undefined} hint="mL per printed sq ft" /> : null}
          </fieldset>)}</div> : null}
          {pool === 'standard' ? <>
            <div className="grid gap-4 sm:grid-cols-3">
              <Quantity name="black_ml_per_coverage_equivalent" label="B&W Black" hint={v5 ? 'mL/page · Minimum tier' : 'mL per coverage-equivalent unit'} estimate={v5 ? Number(defaults?.black_ml_per_coverage_equivalent) : undefined} value={active ? parameter('black_ink','bw_print',v5 ? 'minimum_ml' : 'ml_per_coverage_equivalent') : undefined} />
              <Quantity name="equal_cmy_ml_per_channel_coverage_equivalent" label="Color per Channel" hint={v5 ? 'mL/page · Minimum tier' : 'mL per channel per coverage-equivalent unit'} estimate={v5 ? Number(defaults?.equal_cmy_ml_per_channel_coverage_equivalent) : undefined} value={active ? parameter('cyan_ink','colored_print',v5 ? 'minimum_ml' : 'ml_per_coverage_equivalent') : undefined} />
              <Quantity name="book_binding_medium_ml_per_page" label="Book Binding Total" hint="mL/page" estimate={v5 ? Number(defaults?.book_binding_medium_ml_per_page) : undefined} value={active ? parameter('black_ink','book_binding','total_ml_per_page') : undefined} />
            </div>
            <p className="text-sm text-slate-600">{v5 ? 'Blank pages use no ink. B&W uses Black only. Color uses equal K/C/M/Y estimates.' : 'B&W and Colored use coverage ÷ 5 × copies.'}</p>
            {v5 ? <details className="rounded-lg border border-slate-200 bg-white p-3">
              <summary className="order-disclosure cursor-pointer rounded text-sm font-semibold text-[#17365d] outline-none focus-visible:ring-2 focus-visible:ring-teal-700">Default Ink Tiers <span className="ml-2 rounded-full bg-amber-50 px-2 py-0.5 text-xs font-medium text-amber-800">Provisional</span></summary>
              <div className="mt-3 overflow-x-auto"><table className="w-full min-w-[480px] text-left text-sm tabular-nums"><caption className="sr-only">System provisional estimates in mL per page</caption><thead><tr>{['Tier','B&W Black','Color / Channel','Color Total'].map(title => <th key={title} scope="col" className="px-2 py-2">{title}</th>)}</tr></thead><tbody>{['Minimum 0–25%', 'Quarter >25–50%', 'Half >50–75%', 'Whole >75–100%'].map((tier, index) => <tr key={tier} className="border-t border-slate-100"><th scope="row" className="px-2 py-2 font-medium">{tier}</th><td className="px-2 py-2">{(Number(defaults?.black_ml_per_coverage_equivalent) * (index + 1)).toFixed(4)} mL</td><td className="px-2 py-2">{(Number(defaults?.equal_cmy_ml_per_channel_coverage_equivalent) * (index + 1)).toFixed(4)} mL</td><td className="px-2 py-2">{(Number(defaults?.equal_cmy_ml_per_channel_coverage_equivalent) * 4 * (index + 1)).toFixed(4)} mL</td></tr>)}</tbody></table></div>
              <p className="mt-3 text-xs leading-5 text-slate-600">Blank pages use no ink. B&W uses Black only. Actual color uses equal K/C/M/Y provisional estimates. Book Binding allocates half the total to Black and one sixth to each C/M/Y channel.</p>
            </details> : null}
            <section aria-label="Photo Ink per Piece">
              <h4 className="font-semibold text-[#17365d]">Photo Ink per Piece</h4>
              <p className="mt-1 text-sm text-slate-600">Set the default mL used for each printed photo size and color channel.</p>
              <p className="mt-1 text-xs text-slate-500">All values are in mL per piece.</p>
              <div className="mt-3 overflow-x-auto rounded-lg border border-slate-200 bg-white"><table className="w-full min-w-[560px] table-fixed text-left text-sm"><thead className="bg-slate-50"><tr><th scope="col" className="w-32 px-3 py-2">Size</th>{channelNames.map(name => <th scope="col" key={name} className="px-2 py-2">{name}</th>)}</tr></thead><tbody>{configuration.photo_sizes.map(size => <tr key={size} className="border-t border-slate-100"><th scope="row" className="px-3 py-2 font-medium">{photoSizeLabel(size)}</th>{channels.map((code, index) => <td className="p-2" key={code}><Quantity name={`photo_${size}_${code}`} label={`${photoSizeLabel(size)} ${channelNames[index]} ink, mL per piece`} compact estimate={v5 ? Number((defaults?.photo as Record<string, number>)?.[size]) : undefined} value={active ? photoValue(code, size) : undefined} /></td>)}</tr>)}</tbody></table></div>
            </section>
          </> : <p className="text-sm text-slate-600">Each channel has its own usage estimate.</p>}
          {!active ? <section aria-label="Starting Stock per Branch">
            <h4 className="font-semibold text-[#17365d]">Starting Stock per Branch</h4>
            <p className="mt-1 text-sm leading-6 text-slate-600">Enter the actual counted ink available at each branch in whole mL. Use 0 when no stock is available. These values become the starting inventory balances.</p>
            <div className="mt-3 overflow-x-auto"><table className="w-full min-w-[440px] text-left text-sm"><thead><tr><th scope="col" className="p-2">Branch</th>{channelNames.map(name => <th scope="col" key={name} className="p-2">{name}</th>)}</tr></thead><tbody>{configuration.branches.map(branch => <tr key={branch.id}><th scope="row" className="p-2">{branch.name}</th>{codes.map((code, index) => <td key={code} className="p-2"><Quantity name={`${branch.id}_${code}`} label={`${branch.name} ${channelNames[index]} starting stock, mL`} whole zero compact /></td>)}</tr>)}</tbody></table></div>
          </section> : null}
          <button className={button} disabled={pending}>{pending ? 'Saving...' : active ? 'Save ink calibration' : 'Activate configured physical ink'}</button>
        </fieldset>{state.message ? <p role={state.status === 'error' ? 'alert' : 'status'} className="rounded-lg border border-slate-200 bg-white p-3 text-sm">{state.message}</p> : null}
      </form>
    </details>
  </section>
}
function PackageEditor({ item, ink = false }: { item: PhysicalInventoryItem; ink?: boolean }) {
  const units = item.base_unit === 'milliliter' ? ['bottle','pack','cartridge'] : item.code === 'tarpaulin_eyelets' ? ['pack'] : item.base_unit === 'meter' ? ['roll'] : ['ream']
  const [confirmed, setConfirmed] = useState({ reporting_unit: item.reporting_unit, capacity: item.units_per_reporting_unit })
  const [draft, setDraft] = useState({ reporting_unit: item.reporting_unit ?? units[0], capacity: item.reporting_unit ? String(item.units_per_reporting_unit) : '' })
  const savePackage = async (previous: PhysicalConfigurationState, form: FormData) => {
    const result = await updateInventoryPackageAction(previous, form)
    if (result.status === 'success' && result.savedPackage) {
      setConfirmed(result.savedPackage)
      setDraft({ reporting_unit: result.savedPackage.reporting_unit, capacity: String(result.savedPackage.capacity) })
    }
    return result
  }
  const [state, action, pending] = useActionState(savePackage, initial)
  const baseLabel = inventoryUnitLabel(item.base_unit)
  const conversion = confirmed.reporting_unit
    ? `1 ${inventoryUnitLabel(confirmed.reporting_unit)} = ${inventoryQuantity(confirmed.capacity)} ${ink ? 'mL' : inventoryUnit(item.base_unit, confirmed.capacity)}`
    : 'Package not configured'
  return <details className={ink ? 'min-w-0 rounded-xl border border-teal-200 bg-teal-50/50 p-3' : 'border-t border-slate-200 py-3 first:border-t-0'}>
    <summary className="order-disclosure cursor-pointer rounded text-sm outline-none focus-visible:ring-2 focus-visible:ring-teal-700">
      <span className="font-semibold text-[#17365d]">{item.display_name}</span>
      {ink && confirmed.reporting_unit ? <span className="mt-1 block text-xs text-slate-600">{inventoryUnitLabel(confirmed.reporting_unit)} · {inventoryQuantity(confirmed.capacity)} mL</span> : null}
      <span className="mt-1 block text-xs text-slate-600">{ink ? conversion : `${baseLabel} · ${conversion}`}</span>
      <span className="mt-1 block text-xs font-semibold text-teal-800">{confirmed.reporting_unit ? 'Edit' : 'Configure'}</span>
    </summary>
    <form action={action} className="mt-4" aria-busy={pending}>
      <input type="hidden" name="inventory_item_id" value={item.id} /><input type="hidden" name="expected" value={JSON.stringify(confirmed)} />
      <fieldset disabled={pending} className={ink ? 'min-w-0 space-y-3' : 'grid gap-4 sm:grid-cols-3'}><legend className="sr-only">{item.display_name} package conversion</legend>
        <label className="text-sm">{ink ? 'Container type' : 'Package unit'}<select className={`order-select ${control}`} name="reporting_unit" value={draft.reporting_unit} onChange={event => setDraft(current => ({ ...current, reporting_unit: event.target.value }))}>{units.map(unit => <option key={unit} value={unit}>{inventoryUnitLabel(unit)}</option>)}</select></label>
        <label className="block text-sm">{ink ? 'Capacity (mL)' : `${baseLabel} per package`}<input name="capacity" className={control} type="number" min={item.base_unit === 'meter' ? 0.0001 : 1} max={9999999999} step={item.base_unit === 'meter' ? 0.0001 : 1} value={draft.capacity} onChange={event => setDraft(current => ({ ...current, capacity: event.target.value }))} required /></label>
        <button disabled={pending} className={`${button} mt-auto`}>{pending ? 'Saving...' : 'Save conversion'}</button>
      </fieldset>{state.message ? <p role={state.status === 'error' ? 'alert' : 'status'} className="mt-3 rounded-lg border border-slate-200 bg-white p-3 text-sm">{state.message}</p> : null}
    </form>
  </details>
}
export function PhysicalInventoryPrinting({ configuration, requestIds }: { configuration: PhysicalInventoryConfiguration | null; requestIds: { standard: string; tarpaulin: string } }) {
  return <>
    <section id="ink-configuration" className={panel}><h2 className="text-xl font-bold text-[#17365d]">Ink Configuration</h2>{configuration ? <><PrinterInk configuration={configuration} pool="standard" requestId={requestIds.standard} /><PrinterInk configuration={configuration} pool="tarpaulin" requestId={requestIds.tarpaulin} /></> : <p className="mt-2 text-sm text-slate-600">Unavailable until the physical inventory database correction is applied. Existing inventory workflows remain available.</p>}</section>
    <section id="inventory-units" className={panel}>
      <h2 className="text-xl font-bold text-[#17365d]">Inventory Units</h2>
      <p className="mt-2 text-sm text-slate-600">Configure package and supplier conversions for physical inventory items.</p>
      {configuration ? <div className="mt-4 space-y-3">{materialGroups.map(group => {
        const items = group.codes.flatMap(code => configuration.items.filter(item => item.is_active && item.code === code))
        return <details key={group.title} className="rounded-xl border border-slate-200 bg-slate-50 p-4">
          <summary className="order-disclosure cursor-pointer rounded text-sm font-semibold text-[#17365d] outline-none focus-visible:ring-2 focus-visible:ring-teal-700">{group.title}</summary>
          <div className="mt-3 rounded-lg bg-white px-3">{items.map(item => nonInkPackageCodes.includes(item.code)
            ? <PackageEditor key={item.id} item={item} />
            : <div key={item.id} className="border-t border-slate-200 py-3 first:border-t-0"><p className="text-sm font-semibold text-[#17365d]">{item.display_name}</p><p className="mt-1 text-xs text-slate-600">{inventoryUnitLabel(item.base_unit)} · Fixed unit</p></div>)}{items.length === 0 ? <p className="py-3 text-sm text-slate-500">No active items.</p> : null}</div>
        </details>
      })}</div> : <p className="mt-3 text-sm text-slate-600">Unavailable until the database correction is applied.</p>}
    </section>
  </>
}
