'use client'

import { useActionState } from 'react'
import { configurePhysicalInkAction } from '../../app/super-admin/inventory/actions'
import type { InventoryBranch } from '../../lib/super-admin/inventory-administration'

const inks = [['black_ink','Black'],['cyan_ink','Cyan'],['magenta_ink','Magenta'],['yellow_ink','Yellow']] as const
const control = 'mt-1 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
export function PhysicalInkCutover({ branches, requestId, active }: { branches: InventoryBranch[]; requestId: string; active: boolean }) {
  const [state, action, pending] = useActionState(configurePhysicalInkAction, { status: 'idle' as const, message: '' })
  return <section className="mx-auto mt-6 max-w-7xl rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6" aria-labelledby="physical-ink-heading">
    <h2 id="physical-ink-heading" className="text-xl font-bold text-[#17365d]">Physical ink configuration</h2>
    <p className="mt-2 text-sm leading-6 text-slate-600">{active ? 'Physical ink uses provisional coverage estimation. Legacy page-yield history is preserved.' : 'Legacy page-yield rules remain authoritative until complete physical calibration and explicit branch openings are supplied. Cutover records System opening movements and activates all four inks together.'}</p>
    {!active ? <details className="mt-4"><summary className="cursor-pointer font-semibold text-teal-800">Configure physical ink cutover</summary>
      <form action={action} className="mt-4 space-y-5" aria-busy={pending}><input type="hidden" name="request_id" value={requestId} /><fieldset disabled={pending} className="space-y-5"><legend className="sr-only">Physical ink calibration and opening stock</legend>
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">{inks.map(([code,label]) => <fieldset key={code} className="space-y-3"><legend className="font-semibold text-slate-900">{label} Ink</legend><label className="block text-sm">Bottle capacity (mL)<input className={control} name={`${code}_bottle_ml`} type="number" min={1} max={9999999999} step={1} inputMode="numeric" required /></label><label className="block text-sm">Minimum threshold (mL)<input className={control} name={`${code}_minimum_threshold_ml`} type="number" min={0} max={9999999999} step={1} inputMode="numeric" required /></label></fieldset>)}</div>
        <div className="grid gap-4 sm:grid-cols-2"><label className="block text-sm">Black mL per coverage-equivalent unit<input className={control} name="black_ml_per_coverage_equivalent" type="number" min={0.0001} max={9999999999} step={0.0001} required /></label><label className="block text-sm">Equal C/M/Y mL per channel per coverage-equivalent unit<input className={control} name="equal_cmy_ml_per_channel_coverage_equivalent" type="number" min={0.0001} max={9999999999} step={0.0001} required /></label></div>
        <p className="text-sm text-slate-600">Coverage-equivalent units use the existing analyzed coverage ÷ 5 convention, multiplied by copies. Color uses aggregate coverage and equal per-channel estimation. Supply approved calibration data; this is not printer-sensor measurement.</p>
        <div className="overflow-x-auto"><table className="min-w-full text-left text-sm"><caption className="pb-3 text-left font-semibold">Explicit physical opening stock for every branch (whole mL)</caption><thead><tr><th className="p-2">Branch</th>{inks.map(([code,label]) => <th className="p-2" key={code}>{label}</th>)}</tr></thead><tbody>{branches.map(branch => <tr key={branch.id}><th className="p-2 font-medium">{branch.name}</th>{inks.map(([code,label]) => <td key={code} className="p-2"><input aria-label={`${branch.name} ${label} opening mL`} className={control} name={`${branch.id}_${code}`} type="number" min={0} max={9999999999} step={1} inputMode="numeric" required /></td>)}</tr>)}</tbody></table></div>
        <p className="text-sm text-slate-600">Opening quantities are physically counted values. Zero must be entered explicitly. Existing page-yield balances are never converted to mL.</p>
        <button disabled={pending} className="min-h-11 rounded-lg bg-teal-700 px-4 font-semibold text-white hover:bg-teal-800 disabled:opacity-50">{pending ? 'Activating…' : 'Activate configured physical ink'}</button>
      </fieldset>{state.message ? <p role={state.status === 'error' ? 'alert' : 'status'} className="text-sm">{state.message}</p> : null}</form>
    </details> : null}
  </section>
}
