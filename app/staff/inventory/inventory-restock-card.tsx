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

function OperationStatus({ state, baseUnit }: {
  state: RestockActionState | AdjustmentActionState
  baseUnit: string
}) {
  if (state.status === 'idle') return null

  return (
    <p
      role="status"
      aria-live="polite"
      className={`mt-4 rounded-lg px-4 py-3 text-sm font-semibold ${
        state.status === 'success'
          ? 'bg-emerald-50 text-emerald-900'
          : 'bg-red-50 text-red-800'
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
  onMutationSettled,
  onMutationStart,
  onSuccessfulBalance,
}: {
  item: BranchInventoryItem
  mutationActive: boolean
  mutationLocked: boolean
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
  const [quantityText, setQuantityText] = useState('')
  const [stockUnit, setStockUnit] = useState(item.reportingUnit ?? item.baseUnit)

  const enteredQuantity = Number(quantityText)
  const previewQuantity = Number.isFinite(enteredQuantity) && enteredQuantity > 0
    ? enteredQuantity * (stockUnit === item.reportingUnit ? item.unitsPerReportingUnit : 1)
    : null

  useEffect(() => {
    if (state.status !== 'success' || state.quantityOnHand === null) return
    onSuccessfulBalance(state.quantityOnHand)
    formRef.current?.reset()
    setQuantityText('')
    setStockUnit(item.reportingUnit ?? item.baseUnit)
  }, [item.baseUnit, item.reportingUnit, onSuccessfulBalance, state])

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
      className="border-t border-slate-200 pt-5"
    >
      <input type="hidden" name="inventory_item_id" value={item.inventoryItemId} />
      <input
        type="hidden"
        name="idempotency_key"
        value={state.idempotencyKey ?? item.restockIdempotencyKey}
      />

      <fieldset disabled={mutationLocked}>
        <legend className="text-base font-bold text-[#19285f]">Restock this item</legend>
        <p className="mt-1 text-sm text-slate-600">
          Adds newly received or purchased stock. This does not overwrite the balance.
        </p>

        <div className="mt-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_minmax(0,2fr)_auto] lg:items-end">
          <label className="text-sm font-semibold text-slate-800">
            Quantity
            <input
              name="quantity"
              type="number"
              required
              min="0.0001"
              max="9999999999.9999"
              step="0.0001"
              inputMode="decimal"
              placeholder="0.0000"
              value={quantityText}
              onChange={(event) => setQuantityText(event.target.value)}
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-4 font-mono focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            />
          </label>

          <label className="text-sm font-semibold text-slate-800">
            Stock unit
            <select
              name="stock_unit"
              required
              value={stockUnit}
              onChange={(event) => setStockUnit(event.target.value)}
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            >
              {item.reportingUnit ? <option value={item.reportingUnit}>{unitLabel(item.reportingUnit)}</option> : null}
              <option value={item.baseUnit}>{unitLabel(item.baseUnit)}</option>
            </select>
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

          <button
            type="submit"
            className="min-h-11 rounded-lg bg-emerald-700 px-5 font-semibold text-white hover:bg-emerald-800 disabled:cursor-not-allowed disabled:bg-slate-400"
          >
            {mutationActive ? 'Recording…' : 'Record Restock'}
          </button>
        </div>
        {item.reportingUnit ? <p className="mt-3 text-sm text-slate-600">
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
  onMutationSettled,
  onMutationStart,
  onSuccessfulBalance,
}: {
  item: BranchInventoryItem
  mutationActive: boolean
  mutationLocked: boolean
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

  useEffect(() => {
    if (state.status !== 'success' || state.quantityOnHand === null) return
    onSuccessfulBalance(state.quantityOnHand)
    formRef.current?.reset()
  }, [onSuccessfulBalance, state])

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
      className="rounded-xl border border-amber-200 bg-amber-50/60 p-4 sm:p-5"
    >
      <input type="hidden" name="inventory_item_id" value={item.inventoryItemId} />
      <input
        type="hidden"
        name="idempotency_key"
        value={state.idempotencyKey ?? item.adjustmentIdempotencyKey}
      />

      <fieldset disabled={mutationLocked}>
        <legend className="text-base font-bold text-[#19285f]">Manual Adjustment</legend>
        <p className="mt-1 text-sm text-slate-700">
          Use this only to correct the recorded stock balance. It creates an audit transaction and does not rewrite history.
        </p>

        <div className="mt-4 grid gap-4 md:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_minmax(0,2fr)_auto] md:items-end">
          <label className="text-sm font-semibold text-slate-800">
            Direction
            <select
              name="adjustment_direction"
              required
              defaultValue=""
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            >
              <option value="" disabled>Select direction</option>
              <option value="increase">Increase</option>
              <option value="decrease">Decrease</option>
            </select>
          </label>

          <label className="text-sm font-semibold text-slate-800">
            Quantity
            <input
              name="quantity"
              type="number"
              required
              min="0.0001"
              max="9999999999.9999"
              step="0.0001"
              inputMode="decimal"
              placeholder="0.0000"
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
              placeholder="Explain why the recorded balance is being corrected"
              className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-4 focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
            />
          </label>

          <button
            type="submit"
            className="min-h-11 rounded-lg bg-amber-700 px-5 font-semibold text-white hover:bg-amber-800 disabled:cursor-not-allowed disabled:bg-slate-400"
          >
            {mutationActive ? 'Recording…' : 'Record Adjustment'}
          </button>
        </div>
      </fieldset>

      <OperationStatus state={state} baseUnit={item.baseUnit} />
    </form>
  )
}

export function InventoryRestockCard({ item }: { item: BranchInventoryItem }) {
  const [displayedBalance, setDisplayedBalance] = useState(item.quantityOnHand)
  const [activeMutation, setActiveMutation] = useState<InventoryMutation | null>(null)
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

  const lowStock = displayedBalance <= item.minimumThreshold
  const mutationLocked = activeMutation !== null

  return (
    <article className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <p className="text-xs font-bold uppercase tracking-[0.16em] text-slate-500">
            {item.category}
          </p>
          <h2 className="mt-1 text-xl font-bold text-[#19285f]">{item.displayName}</h2>
          <p className="mt-1 text-sm text-slate-500">{item.code.replaceAll('_', ' ')}</p>
          {lowStock ? (
            <span className="mt-3 inline-flex rounded-full bg-red-100 px-3 py-1 text-xs font-bold text-red-800">
              Low stock
            </span>
          ) : null}
        </div>
        <div className="rounded-xl bg-blue-50 px-4 py-3 text-right">
          <p className="text-xs font-bold uppercase tracking-wide text-blue-700">On hand</p>
          <p className="mt-1 text-2xl font-bold text-[#19285f]">
            {formatQuantity(displayedBalance)}
          </p>
          <p className="text-xs text-slate-600">{readableUnit(item.baseUnit)}</p>
        </div>
      </div>

      <dl className="mt-5 grid gap-3 rounded-xl bg-slate-50 p-4 text-sm sm:grid-cols-2">
        <div>
          <dt className="font-semibold text-slate-600">Minimum threshold</dt>
          <dd className="mt-1 font-bold text-slate-900">
            {formatQuantity(item.minimumThreshold)} {readableUnit(item.baseUnit)}
          </dd>
        </div>
        {item.reportingUnit ? (
          <div>
            <dt className="font-semibold text-slate-600">Reporting unit</dt>
            <dd className="mt-1 font-bold text-slate-900">
              {formatQuantity(item.unitsPerReportingUnit)} {readableUnit(item.baseUnit)} per{' '}
              {readableUnit(item.reportingUnit)}
            </dd>
          </div>
        ) : null}
      </dl>

      <div className="mt-5 space-y-5">
        <RestockForm
          item={item}
          mutationActive={activeMutation === 'restock'}
          mutationLocked={mutationLocked}
          onMutationSettled={() => settleMutation('restock')}
          onMutationStart={() => startMutation('restock')}
          onSuccessfulBalance={setDisplayedBalance}
        />
        <details className="group rounded-xl border border-amber-200 bg-amber-50/60">
          <summary className="flex min-h-14 cursor-pointer list-none items-center justify-between gap-4 rounded-xl px-4 py-3 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-amber-500 sm:px-5">
            <span><span className="block font-bold text-[#19285f]">Manual Adjustment</span><span className="mt-0.5 block text-sm text-slate-700">Use only to correct a recorded stock balance.</span></span>
            <span aria-hidden="true" className="text-xl text-amber-800 transition group-open:rotate-180">⌄</span>
          </summary>
          <div className="px-4 pb-4 sm:px-5 sm:pb-5">
            <AdjustmentForm
              item={item}
              mutationActive={activeMutation === 'adjustment'}
              mutationLocked={mutationLocked}
              onMutationSettled={() => settleMutation('adjustment')}
              onMutationStart={() => startMutation('adjustment')}
              onSuccessfulBalance={setDisplayedBalance}
            />
          </div>
        </details>
      </div>
    </article>
  )
}
