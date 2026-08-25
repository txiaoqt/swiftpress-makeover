'use client'

import { useRef, useState, type FormEvent } from 'react'
import { useRouter } from 'next/navigation'
import {
  selectedFinishing,
  type BwFinishingCode,
  type BwPaperSize,
  type BwPrintConfiguration,
} from '../../../../../lib/order/registered-customer-bw-print'
import { saveRegisteredCustomerBwPrintConfiguration } from './actions'

const paperSizes: Array<{ value: BwPaperSize; label: string }> = [
  { value: 'short', label: 'Short' }, { value: 'a4', label: 'A4' }, { value: 'long', label: 'Long' },
]
const finishingOptions: Array<{ value: BwFinishingCode; label: string }> = [
  { value: 'none', label: 'None' }, { value: 'staple', label: 'Staple' },
  { value: 'folder', label: 'Folder' }, { value: 'lamination', label: 'Lamination' },
]

export function BwPrintConfigurationForm({ initialConfiguration, blankPageKeys }: { initialConfiguration: BwPrintConfiguration; blankPageKeys: string[] }) {
  const router = useRouter()
  const inFlight = useRef(false)
  const [paperSize, setPaperSize] = useState<BwPaperSize | null>(initialConfiguration.paper_size)
  const [copies, setCopies] = useState(String(initialConfiguration.quantity))
  const [finishing, setFinishing] = useState<BwFinishingCode>(selectedFinishing(initialConfiguration))
  const [folderQuantity, setFolderQuantity] = useState(String(initialConfiguration.finishing_items.find((item) => item.finishing_code === 'folder')?.quantity ?? 1))
  const blankPages = new Set(blankPageKeys)
  const [lamination, setLamination] = useState<Record<string, number>>(() => Object.fromEntries(initialConfiguration.finishing_items.filter((item) => item.finishing_code === 'lamination' && item.target_file_id && item.target_page_number && !blankPages.has(`${item.target_file_id}:${item.target_page_number}`)).map((item) => [`${item.target_file_id}:${item.target_page_number}`, item.quantity])))
  const [message, setMessage] = useState('')
  const [saving, setSaving] = useState(false)

  function changeCopies(delta: number) {
    const current = Number(copies)
    setCopies(String(Number.isSafeInteger(current) ? Math.max(1, current + delta) : 1))
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (inFlight.current) return
    inFlight.current = true; setSaving(true); setMessage('Saving preferences and calculating the trusted cost...')
    const targets = Object.entries(lamination).filter(([, quantity]) => quantity > 0).map(([key, quantity]) => {
      const [fileId, page] = key.split(':')
      return { file_id: fileId, page_number: Number(page), quantity }
    })
    try {
      const result = await saveRegisteredCustomerBwPrintConfiguration(initialConfiguration.submission_id, {
        paper_size: paperSize, quantity: copies, finishing_code: finishing,
        folder_quantity: finishing === 'folder' ? folderQuantity : null,
        lamination_targets: finishing === 'lamination' ? targets : [],
      })
      if (result.status === 'error') { setMessage(result.message); return }
      router.push(result.reviewPath)
    } catch { setMessage('Preferences could not be saved. Please try again.') }
    finally { inFlight.current = false; setSaving(false) }
  }

  return <form onSubmit={submit} noValidate>
    <fieldset disabled={saving} className="space-y-7">
      <fieldset><legend className="text-sm font-semibold text-slate-900">Paper Size</legend><div className="mt-3 grid grid-cols-3 gap-2">{paperSizes.map((option) => <label key={option.value} className="cursor-pointer"><input className="peer sr-only" type="radio" name="paper_size" checked={paperSize === option.value} onChange={() => setPaperSize(option.value)} /><span className="flex min-h-12 items-center justify-center rounded-lg border bg-white font-semibold peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc]">{option.label}</span></label>)}</div></fieldset>
      <div><label htmlFor="bw-copies" className="text-sm font-semibold">Copies</label><div className="mt-3 flex max-w-xs items-center gap-2"><button type="button" onClick={() => changeCopies(-1)} className="size-12 rounded-lg border bg-white text-xl" aria-label="Decrease copies">-</button><input id="bw-copies" value={copies} onChange={(event) => setCopies(event.target.value)} inputMode="numeric" className="min-h-12 min-w-0 flex-1 rounded-lg border px-3 text-center font-semibold" /><button type="button" onClick={() => changeCopies(1)} className="size-12 rounded-lg border bg-white text-xl" aria-label="Increase copies">+</button></div></div>
      <div><label htmlFor="bw-finishing" className="text-sm font-semibold">Finishing</label><select id="bw-finishing" value={finishing} onChange={(event) => setFinishing(event.target.value as BwFinishingCode)} className="mt-3 min-h-12 w-full max-w-lg rounded-lg border bg-white px-4">{finishingOptions.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}</select></div>
      {finishing === 'folder' ? <div><label htmlFor="folder-quantity" className="text-sm font-semibold">Folder quantity</label><input id="folder-quantity" value={folderQuantity} onChange={(event) => setFolderQuantity(event.target.value)} inputMode="numeric" className="mt-3 block min-h-12 w-full max-w-xs rounded-lg border px-4" /></div> : null}
      {finishing === 'lamination' ? <fieldset><legend className="text-sm font-semibold">Pages to laminate</legend><p className="mt-2 text-sm text-slate-600">Select each physical page and enter how many copies should be laminated.</p><div className="mt-4 max-h-80 space-y-3 overflow-y-auto rounded-xl bg-white p-4">{initialConfiguration.files.flatMap((file) => Array.from({ length: file.page_count }, (_, index) => {
        const page = index + 1; const key = `${file.id}:${page}`; const isBlank = blankPages.has(key); const selected = key in lamination
        return <div key={key} className="grid grid-cols-[auto_1fr_6rem] items-center gap-3"><input id={`laminate-${key}`} type="checkbox" disabled={isBlank} checked={selected} onChange={(event) => setLamination((current) => { const next = { ...current }; if (event.target.checked) next[key] = Math.max(1, Number(copies) || 1); else delete next[key]; return next })} /><label htmlFor={`laminate-${key}`} className="min-w-0 truncate text-sm">{file.original_file_name} - Page {page}{isBlank ? ' (blank — skipped)' : ''}</label><input aria-label={`Lamination quantity for ${file.original_file_name} page ${page}`} disabled={!selected || isBlank} value={lamination[key] ?? ''} onChange={(event) => setLamination((current) => ({ ...current, [key]: Number(event.target.value) }))} inputMode="numeric" className="min-h-10 rounded-lg border px-2" /></div>
      }))}</div></fieldset> : null}
    </fieldset>
    {message ? <p role="status" aria-live="polite" className="mt-5 rounded-lg border border-blue-200 bg-white p-4 text-sm font-medium text-[#19285f]">{message}</p> : null}
    <button disabled={saving} aria-busy={saving} className="mt-7 min-h-12 w-full rounded-xl bg-[#4774f6] px-5 font-semibold text-white disabled:opacity-60">{saving ? 'Calculating Cost...' : 'Proceed to Analysis Summary'}</button>
  </form>
}
