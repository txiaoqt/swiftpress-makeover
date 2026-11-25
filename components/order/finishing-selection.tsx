'use client'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'

import { useId } from 'react'
import { isPhysicalFinishing, type FinishingAvailability } from '../../lib/order/finishing-semantics'

const groups = [['none','None'],['staple','Staple'],['folder','Folder'],['expanding_envelope','Expanding Envelope'],['brown_envelope','Brown Envelope'],['lamination','Lamination']] as const
const control = 'mt-3 min-h-11 w-full min-w-0 max-w-md rounded-lg border border-slate-300 bg-white px-4 text-slate-950 outline-none focus-visible:ring-2 focus-visible:ring-blue-600'
export function FinishingSelection({ value, onChange, availability, quantity, onQuantityChange }: {
  value: string; onChange: (value: string) => void; availability: FinishingAvailability[] | null; quantity: string; onQuantityChange: (value: string) => void
}) {
  const id = useId()
  const legacy = availability === null
  const transitioningLegacyFolder = !legacy && value === 'folder'
  const physical = !legacy && isPhysicalFinishing(value)
  const group = physical ? value.replace(/_(long|short)$/, '') : value
  const selectGroup = (next: string) => {
    if (legacy) { onChange(next); return }
    if (!['folder','expanding_envelope','brown_envelope'].includes(next)) { onChange(next); return }
    const first = ['short','long'].map(size => availability?.find(row => row.code === `${next}_${size}`)).find(row => row?.status === 'available')
    onChange(first?.code ?? `${next}_short`)
  }
  const count = Number(quantity)
  const available = physical ? availability?.find(row => row.code === value) : undefined
  return <div className="min-w-0">
    <label htmlFor={id} className="block text-sm font-semibold text-slate-900">Finishing</label>
    <select id={id} value={group} onChange={event => selectGroup(event.target.value)} className={`order-select ${control}`}>{groups.filter(([code]) => !legacy || !['expanding_envelope','brown_envelope'].includes(code)).map(([code,label]) => <option key={code} value={code}>{label}</option>)}</select>
    <input type="hidden" name="finishing_code" value={value} />
    <input type="hidden" name="finishing_capability" value={legacy ? 'legacy' : 'physical'} />
    {legacy && value === 'folder' ? <div className="mt-4">
      <label htmlFor={`${id}-legacy-quantity`} className="block text-sm font-semibold text-slate-900">Folder quantity</label>
      <PositiveQuantityInput id={`${id}-legacy-quantity`} name="folder_quantity" min={1}  value={quantity}  required className={control} onValueChange={value => { onQuantityChange(value) }} />
    </div> : null}
    {physical || transitioningLegacyFolder ? <div className="mt-4 rounded-lg border border-blue-100 bg-blue-50/60 p-4">
      {transitioningLegacyFolder ? <p className="mb-4 text-sm text-slate-700">This draft used the previous Folder option. Choose Short or Long to continue.</p> : null}
      <fieldset><legend className="text-sm font-semibold text-slate-900">Size</legend><div className="mt-3 flex flex-wrap gap-3">{(['short','long'] as const).map(size => {
        const code = `${group}_${size}`
        const row = availability?.find(item => item.code === code)
        const unavailable = !row || row.status === 'not_available'
        const insufficient = !unavailable && (row.quantity_available < Math.max(1, Number.isSafeInteger(count) ? count : 1))
        const disabled = unavailable || insufficient
        return <button key={size} type="button" disabled={disabled} aria-pressed={value === code} onClick={() => onChange(code)} className={`min-h-11 rounded-lg border px-4 text-sm font-semibold disabled:cursor-not-allowed disabled:opacity-60 ${value === code ? 'border-blue-700 bg-blue-700 text-white' : 'border-slate-300 bg-white text-slate-800'}`}>{size === 'short' ? 'Short' : 'Long'}{disabled ? <span className="ml-2 text-xs">{unavailable ? 'NOT AVAILABLE' : 'OUT OF STOCK'}</span> : null}</button>
      })}</div></fieldset>
      <label htmlFor={`${id}-quantity`} className="mt-4 block text-sm font-semibold text-slate-900">Quantity</label>
      <div className="mt-3 flex w-full max-w-56 items-stretch">
        <button type="button" disabled={!Number.isSafeInteger(count) || count <= 1} onClick={() => onQuantityChange(String(count - 1))} aria-label="Decrease finishing quantity" className="size-11 rounded-l-lg border border-slate-300 bg-white text-xl disabled:opacity-50">−</button>
        <PositiveQuantityInput id={`${id}-quantity`} name="folder_quantity" min={1}  inputMode="numeric" value={quantity}  required className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-3 text-center" onValueChange={value => { onQuantityChange(value) }} />
        <button type="button" disabled={!Number.isSafeInteger(count) || count >= Math.min(2147483647,available?.quantity_available ?? 2147483647)} onClick={() => onQuantityChange(String(count + 1))} aria-label="Increase finishing quantity" className="size-11 rounded-r-lg border border-slate-300 bg-white text-xl disabled:opacity-50">+</button>
      </div>
    </div> : null}
  </div>
}
