'use client'

import { useActionState, useCallback, useEffect, useRef, useState } from 'react'

import {
  adjustBranchInventoryAction,
  restockBranchInventoryAction,
  type AdjustmentActionState,
  type RestockActionState,
} from './actions'

const initialActionState: RestockActionState = {
  status: 'idle',
  message: '',
  quantityOnHand: null,
  idempotencyKey: null,
}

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
  restockIdempotencyKey: string
  adjustmentIdempotencyKey: string
}

type InventoryMutation = 'restock' | 'adjustment'

function formatQuantity(value: number) {
  return new Intl.NumberFormat('en-PH', {
    maximumFractionDigits: 4,
  }).format(value)
}

function readableUnit(value: string) {
  return value.replaceAll('_', ' ')
}

function unitLabel(value: string) {
  const readable = readableUnit(value)
  return readable.charAt(0).toUpperCase() + readable.slice(1)
}

const categoryPresentation: Record<string, { label: string; style: string }> = {
  binding: { label: 'Binding', style: 'bg-violet-50 text-violet-700' },
  finishing: { label: 'Finishing', style: 'bg-cyan-50 text-cyan-700' },
  ink_toner: { label: 'Ink & Toner', style: 'bg-blue-50 text-blue-700' },
  paper: { label: 'Paper', style: 'bg-slate-100 text-slate-700' },
  photo_paper: { label: 'Photo Paper', style: 'bg-fuchsia-50 text-fuchsia-700' },
  tarpaulin: { label: 'Tarpaulin', style: 'bg-teal-50 text-teal-700' },
}

function OperationStatus({ state, baseUnit }: {
  state: RestockActionState | AdjustmentActionState
  baseUnit: string
}) {
  if (state.status === 'idle') return null

  return (
    <p
      role={state.status === 'success' ? 'status' : 'alert'}
      className={`mt-4 rounded-lg px-4 py-3 text-sm font-semibold ${
        state.status === 'success'
          ? 'border border-emerald-300 bg-emerald-50 text-emerald-950'
          : 'border border-red-300 bg-red-50 text-red-950'
      }`}
    >
      {state.message}
      {state.status === 'success' && state.quantityOnHand !== null
        ? ` Updated balance: ${formatQuantity(state.quantityOnHand)} ${readableUnit(baseUnit)}.`
        : ''}
    </p>
  )
}

function RestockForm({
  item,
  mutationActive,
  mutationLocked,
  onResetDraft,
  onMutationSettled,
  onMutationStart,
  onSuccessfulBalance,
}: {
  item: BranchInventoryItem
  mutationActive: boolean
  mutationLocked: boolean
  onResetDraft: () => void
  onMutationSettled: () => void
  onMutationStart: () => boolean
  onSuccessfulBalance: (balance: number) => void
}) {
  const [state, formAction, pending] = useActionState(
    restockBranchInventoryAction,
    initialActionState,
  )
  const formRef = useRef<HTMLFormElement>(null)
  const wasPendingRef = useRef(false)
  const processedSuccessKeyRef = useRef<string | null>(null)
  const [quantityText, setQuantityText] = useState('')
  const [stockUnit, setStockUnit] = useState(item.reportingUnit ?? item.baseUnit)

  const enteredQuantity = Number(quantityText)
  const previewQuantity = Number.isFinite(enteredQuantity) && enteredQuantity > 0
    ? enteredQuantity * (stockUnit === item.reportingUnit ? item.unitsPerReportingUnit : 1)
    : null

  useEffect(() => {
    if (state.status !== 'success' || state.quantityOnHand === null || state.idempotencyKey === null) return
    if (processedSuccessKeyRef.current === state.idempotencyKey) return
    processedSuccessKeyRef.current = state.idempotencyKey
    onSuccessfulBalance(state.quantityOnHand)
    formRef.current?.reset()
    window.requestAnimationFrame(() => {
      setQuantityText('')
      setStockUnit(item.reportingUnit ?? item.baseUnit)
    })
  }, [item.baseUnit, item.reportingUnit, onSuccessfulBalance, state.idempotencyKey, state.quantityOnHand, state.status])

  useEffect(() => {
    if (pending) {
      wasPendingRef.current = true
      return
    }

    if (!wasPendingRef.current) return
    wasPendingRef.current = false
    onMutationSettled()
  }, [onMutationSettled, pending])

  return (
    <form
      ref={formRef}
      action={formAction}
      aria-busy={mutationActive}
      onSubmit={(event) => {
        if (!onMutationStart()) event.preventDefault()
      }}
      className="border-t border-slate-200 pt-3"
    >
      <input type="hidden" name="inventory_item_id" value={item.inventoryItemId} />
      <input
        type="hidden"
        name="idempotency_key"
        value={state.idempotencyKey ?? item.restockIdempotencyKey}
      />

      <fieldset disabled={mutationLocked}>
        <legend className="sr-only">Restock this item</legend>
        <p className="text-sm text-slate-600">
          Adds physically received stock to the recorded balance. This does not overwrite the balance.
        </p>

        <div className="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_minmax(0,2fr)_auto] lg:items-end">
          <label className="text-sm font-semibold text-slate-800">
            Quantity
            <input
              name="quantity"
              type="number"
              required
              min="1"
              max="9999999999.9999"
              step="1"
              inputMode="numeric"
              placeholder="0"
              value={quantityText}
              onChange={(event) => setQuantityText(event.target.value)}
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-4 font-mono focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            />
          </label>

          <label className="text-sm font-semibold text-slate-800">
            Restock unit
            <span className="relative mt-2 block">
              <select
                name="stock_unit"
                required
                value={stockUnit}
                onChange={(event) => setStockUnit(event.target.value)}
                className="min-h-11 w-full appearance-none rounded-lg border border-slate-300 bg-white py-2 pl-4 pr-10 focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
              >
                {item.reportingUnit ? <option value={item.reportingUnit}>{unitLabel(item.reportingUnit)}</option> : null}
                <option value={item.baseUnit}>{unitLabel(item.baseUnit)}</option>
              </select>
              <svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute right-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-500 stroke-[1.75]" strokeLinecap="round" strokeLinejoin="round"><path d="m5 7 5 5 5-5"/></svg>
            </span>
          </label>

          <label className="text-sm font-semibold text-slate-800">
            Reason or note <span className="font-normal text-slate-500">(optional)</span>
            <input
              name="reason"
              type="text"
              maxLength={200}
              placeholder="For example: supplier delivery"
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-4 focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            />
          </label>

          <div className="flex flex-wrap gap-2">
            <button type="button" onClick={onResetDraft} className="min-h-11 rounded-lg border border-slate-300 bg-white px-4 font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Clear</button>
            <button
              type="submit"
              className="min-h-11 rounded-lg bg-emerald-700 px-5 font-semibold text-white hover:bg-emerald-800 disabled:cursor-not-allowed disabled:bg-slate-400"
            >
              {mutationActive ? 'Recording…' : 'Record Restock'}
            </button>
          </div>
        </div>
        {item.reportingUnit ? <p className="mt-2.5 text-sm text-slate-600">
          1 {readableUnit(item.reportingUnit)} = {formatQuantity(item.unitsPerReportingUnit)} {readableUnit(item.baseUnit)}{item.unitsPerReportingUnit === 1 ? '' : 's'}
        </p> : null}
        <p className="mt-2 text-sm font-semibold text-[#19285f]" aria-live="polite">
          Preview: {previewQuantity === null
            ? `Enter a quantity to see the ${readableUnit(item.baseUnit)} total.`
            : `This will add ${formatQuantity(previewQuantity)} ${readableUnit(item.baseUnit)}${previewQuantity === 1 ? '' : 's'}.`}
        </p>
      </fieldset>

      <OperationStatus state={state} baseUnit={item.baseUnit} />
    </form>
  )
}

function AdjustmentForm({
  item,
  mutationActive,
  mutationLocked,
  onResetDraft,
  onMutationSettled,
  onMutationStart,
  onSuccessfulBalance,
}: {
  item: BranchInventoryItem
  mutationActive: boolean
  mutationLocked: boolean
  onResetDraft: () => void
  onMutationSettled: () => void
  onMutationStart: () => boolean
  onSuccessfulBalance: (balance: number) => void
}) {
  const [state, formAction, pending] = useActionState(
    adjustBranchInventoryAction,
    initialActionState,
  )
  const formRef = useRef<HTMLFormElement>(null)
  const wasPendingRef = useRef(false)
  const processedSuccessKeyRef = useRef<string | null>(null)

  useEffect(() => {
    if (state.status !== 'success' || state.quantityOnHand === null || state.idempotencyKey === null) return
    if (processedSuccessKeyRef.current === state.idempotencyKey) return
    processedSuccessKeyRef.current = state.idempotencyKey
    onSuccessfulBalance(state.quantityOnHand)
    formRef.current?.reset()
  }, [onSuccessfulBalance, state.idempotencyKey, state.quantityOnHand, state.status])

  useEffect(() => {
    if (pending) {
      wasPendingRef.current = true
      return
    }

    if (!wasPendingRef.current) return
    wasPendingRef.current = false
    onMutationSettled()
  }, [onMutationSettled, pending])

  return (
    <form
      ref={formRef}
      action={formAction}
      aria-busy={mutationActive}
      onSubmit={(event) => {
        if (!onMutationStart()) event.preventDefault()
      }}
      className="border-t border-amber-200 pt-3"
    >
      <input type="hidden" name="inventory_item_id" value={item.inventoryItemId} />
      <input
        type="hidden"
        name="idempotency_key"
        value={state.idempotencyKey ?? item.adjustmentIdempotencyKey}
      />

      <fieldset disabled={mutationLocked}>
        <legend className="sr-only">Manual Adjustment</legend>
        <label className="block text-sm font-semibold text-slate-800">
          Adjustment unit
          <select name="adjustment_unit" defaultValue={item.baseUnit} className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4">
            <option value={item.baseUnit}>{unitLabel(item.baseUnit)}</option>
            {item.reportingUnit && item.reportingUnit !== item.baseUnit ? <option value={item.reportingUnit}>{unitLabel(item.reportingUnit)}</option> : null}
          </select>
        </label>
        <p className="text-sm text-amber-900/80">
          An audit transaction is recorded and history is preserved. Enter a whole quantity in the selected Adjustment unit; it is converted to {readableUnit(item.baseUnit)} (base unit).
        </p>

        <div className="mt-4 grid gap-4 md:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_minmax(0,2fr)_auto] md:items-end">
          <label className="text-sm font-semibold text-slate-800">
            Direction
            <span className="relative mt-2 block">
              <select
                name="adjustment_direction"
                required
                defaultValue=""
                className="min-h-11 w-full appearance-none rounded-lg border border-slate-300 bg-white py-2 pl-4 pr-10 focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
              >
                <option value="" disabled>Select direction</option>
                <option value="increase">Increase</option>
                <option value="decrease">Decrease</option>
              </select>
              <svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute right-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-500 stroke-[1.75]" strokeLinecap="round" strokeLinejoin="round"><path d="m5 7 5 5 5-5"/></svg>
            </span>
          </label>

          <label className="text-sm font-semibold text-slate-800">
            Quantity
            <input
              name="quantity"
              type="number"
              required
              min="1"
              max="9999999999.9999"
              step="1"
              inputMode="numeric"
              placeholder="0"
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 font-mono focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            />
          </label>

          <label className="text-sm font-semibold text-slate-800">
            Reason <span className="text-red-700">*</span>
            <input
              name="reason"
              type="text"
              required
              maxLength={200}
              placeholder="Reason for adjustment"
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            />
          </label>

          <div className="flex flex-wrap gap-2">
            <button type="button" onClick={onResetDraft} className="min-h-11 rounded-lg border border-amber-300 bg-white px-4 font-semibold text-amber-900 outline-none hover:bg-amber-50 focus-visible:ring-2 focus-visible:ring-amber-600 focus-visible:ring-offset-2">Clear</button>
            <button
              type="submit"
              className="min-h-11 rounded-lg bg-amber-700 px-5 font-semibold text-white hover:bg-amber-800 disabled:cursor-not-allowed disabled:bg-slate-400"
            >
              {mutationActive ? 'Recording…' : 'Record Adjustment'}
            </button>
          </div>
        </div>
      </fieldset>

      <OperationStatus state={state} baseUnit={item.baseUnit} />
    </form>
  )
}

export function InventoryRestockCard({ item, onBalanceChange }: { item: BranchInventoryItem; onBalanceChange?: (balance: number) => void }) {
  const [displayedBalance, setDisplayedBalance] = useState(item.quantityOnHand)
  const [activeMutation, setActiveMutation] = useState<InventoryMutation | null>(null)
  const [restockDraftVersion, setRestockDraftVersion] = useState(0)
  const [adjustmentDraftVersion, setAdjustmentDraftVersion] = useState(0)
  const activeMutationRef = useRef<InventoryMutation | null>(null)

  const startMutation = useCallback((mutation: InventoryMutation) => {
    if (activeMutationRef.current !== null) return false

    activeMutationRef.current = mutation
    setActiveMutation(mutation)
    return true
  }, [])

  const settleMutation = useCallback((mutation: InventoryMutation) => {
    if (activeMutationRef.current !== mutation) return

    activeMutationRef.current = null
    setActiveMutation(null)
  }, [])

  const handleSuccessfulBalance = useCallback((balance: number) => {
    setDisplayedBalance(balance)
    onBalanceChange?.(balance)
  }, [onBalanceChange])

  const resetRestockDraft = useCallback(() => setRestockDraftVersion((version) => version + 1), [])
  const resetAdjustmentDraft = useCallback(() => setAdjustmentDraftVersion((version) => version + 1), [])

  const stockStatus = displayedBalance === 0 ? 'out_of_stock' : displayedBalance <= item.minimumThreshold ? 'low_stock' : 'in_stock'
  const category = categoryPresentation[item.category] ?? { label: item.category.replaceAll('_', ' '), style: 'bg-slate-100 text-slate-700' }
  const mutationLocked = activeMutation !== null

  return (
    <article className="rounded-xl border border-slate-200 bg-white p-4 sm:p-5">
      <div className="flex items-start justify-between gap-4">
        <span className={`inline-flex rounded-full px-2.5 py-1 text-xs font-bold ${category.style}`}>{category.label}</span>
        <span className={`inline-flex shrink-0 items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-bold ${stockStatus === 'out_of_stock' ? 'bg-red-100 text-red-800' : stockStatus === 'low_stock' ? 'bg-amber-100 text-amber-800' : 'bg-emerald-100 text-emerald-800'}`}><svg aria-hidden="true" viewBox="0 0 20 20" className="size-3.5 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round">{stockStatus === 'in_stock' ? <path d="m5 10 3 3 7-7"/> : <><circle cx="10" cy="10" r="7"/><path d="M10 6v5M10 14h.01"/></>}</svg>{stockStatus === 'out_of_stock' ? 'Out of Stock' : stockStatus === 'low_stock' ? 'Low Stock' : 'In Stock'}</span>
      </div>
      <h2 className="mt-3 text-xl font-bold text-[#19285f]">{item.displayName}</h2>

      {['cyan_ink','magenta_ink','yellow_ink'].includes(item.code) ? <p className="mt-3 text-sm text-slate-600"><strong>Provisional Estimation.</strong> Automatic color-ink consumption is estimated from analyzed color coverage and distributed equally across Cyan, Magenta, and Yellow. This is not printer-sensor measurement.</p> : item.code === 'black_ink' ? <p className="mt-3 text-sm text-slate-600">Black ink consumption uses provisional coverage estimation, not printer-sensor measurement.</p> : ['black_toner_yield','colored_toner_yield'].includes(item.code) ? <p className="mt-3 text-sm text-slate-600">Legacy page-yield allowance; this is not measured physical ink.</p> : null}
      <dl className="mt-3 grid min-w-0 divide-y divide-slate-200 text-sm sm:grid-cols-3 sm:divide-x sm:divide-y-0">
        <div className="flex flex-col justify-start py-2.5 sm:px-4 sm:first:pl-0"><dt className="text-xs font-medium text-slate-500">On Hand</dt><dd className="mt-1 text-3xl font-extrabold tabular-nums text-[#19285f]">{formatQuantity(displayedBalance)}</dd><p className="mt-0.5 text-xs text-slate-500">{readableUnit(item.baseUnit)}{displayedBalance === 1 ? '' : 's'}</p></div>
        <div className="flex flex-col justify-start py-2.5 sm:px-4"><dt className="text-xs font-medium text-slate-500">Minimum Threshold</dt><dd className="mt-1 text-2xl font-bold tabular-nums text-[#19285f]">{formatQuantity(item.minimumThreshold)}</dd><p className="mt-0.5 text-xs text-slate-500">{readableUnit(item.baseUnit)}{item.minimumThreshold === 1 ? '' : 's'}</p></div>
        <div className="flex flex-col justify-start py-2.5 sm:px-4 sm:last:pr-0"><dt className="text-xs font-medium text-slate-500">Reporting / Package Unit</dt><dd className="mt-1 text-xl font-semibold text-[#19285f]">{item.reportingUnit ? readableUnit(item.reportingUnit) : 'Not configured'}</dd></div>
      </dl>

      <div className="mt-3 space-y-2.5">
        <details onToggle={(event) => { if (!event.currentTarget.open && activeMutation !== 'restock') resetRestockDraft() }} className="group rounded-lg border border-slate-200 bg-white">
          <summary className="flex min-h-12 cursor-pointer list-none items-center justify-between gap-4 rounded-lg px-4 py-3 hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 sm:px-5"><span className="flex items-center gap-2 font-semibold text-[#19285f]"><span aria-hidden="true" className="text-lg leading-none text-teal-700">+</span>Restock this item</span><span aria-hidden="true" className="text-lg text-slate-500 transition group-open:rotate-180">⌄</span></summary>
          <div className="px-4 pb-4 sm:px-5 sm:pb-5"><RestockForm
            key={restockDraftVersion}
            item={item}
            mutationActive={activeMutation === 'restock'}
            mutationLocked={mutationLocked}
            onResetDraft={resetRestockDraft}
            onMutationSettled={() => settleMutation('restock')}
            onMutationStart={() => startMutation('restock')}
            onSuccessfulBalance={handleSuccessfulBalance}
          /></div>
        </details>
        <details onToggle={(event) => { if (!event.currentTarget.open && activeMutation !== 'adjustment') resetAdjustmentDraft() }} className="group rounded-lg border border-amber-200 bg-amber-50/30">
          <summary className="flex min-h-14 cursor-pointer list-none items-center justify-between gap-4 rounded-lg px-4 py-3 hover:bg-amber-50/70 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-amber-500 sm:px-5">
            <span className="flex items-start gap-2"><svg aria-hidden="true" viewBox="0 0 24 24" className="mt-0.5 size-[18px] shrink-0 fill-none stroke-amber-700 stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round"><path d="M4 7h10M18 7h2M4 17h2M10 17h10M14 4v6M6 14v6"/></svg><span><span className="block font-semibold text-[#19285f]">Manual Adjustment</span><span className="mt-0.5 block text-sm text-slate-600">Use only to correct a recorded stock balance.</span></span></span>
            <span aria-hidden="true" className="text-lg text-slate-500 transition group-open:rotate-180">⌄</span>
          </summary>
          <div className="px-4 pb-4 sm:px-5 sm:pb-5">
            <AdjustmentForm
              key={adjustmentDraftVersion}
              item={item}
              mutationActive={activeMutation === 'adjustment'}
              mutationLocked={mutationLocked}
              onResetDraft={resetAdjustmentDraft}
              onMutationSettled={() => settleMutation('adjustment')}
              onMutationStart={() => startMutation('adjustment')}
              onSuccessfulBalance={handleSuccessfulBalance}
            />
          </div>
        </details>
      </div>
    </article>
  )
}
