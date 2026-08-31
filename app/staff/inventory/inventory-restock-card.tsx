'use client'

import { useActionState, useEffect, useRef } from 'react'

import {
  restockBranchInventoryAction,
  type RestockActionState,
} from './actions'

const initialRestockActionState: RestockActionState = {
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
  idempotencyKey: string
}

function formatQuantity(value: number) {
  return new Intl.NumberFormat('en-PH', {
    maximumFractionDigits: 4,
  }).format(value)
}

function readableUnit(value: string) {
  return value.replaceAll('_', ' ')
}

export function InventoryRestockCard({ item }: { item: BranchInventoryItem }) {
  const [state, formAction, pending] = useActionState(
    restockBranchInventoryAction,
    initialRestockActionState,
  )
  const formRef = useRef<HTMLFormElement>(null)

  useEffect(() => {
    if (state.status !== 'success') return

    formRef.current?.reset()
  }, [state])

  const displayedBalance = state.status === 'success' && state.quantityOnHand !== null
    ? state.quantityOnHand
    : item.quantityOnHand

  return (
    <article className="rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <div className="flex flex-wrap items-start justify-between gap-4">
        <div>
          <p className="text-xs font-bold uppercase tracking-[0.16em] text-slate-500">
            {item.category}
          </p>
          <h2 className="mt-1 text-xl font-bold text-[#19285f]">{item.displayName}</h2>
          <p className="mt-1 text-sm text-slate-500">{item.code.replaceAll('_', ' ')}</p>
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

      <form ref={formRef} action={formAction} className="mt-5 border-t border-slate-200 pt-5">
        <input type="hidden" name="inventory_item_id" value={item.inventoryItemId} />
        <input
          type="hidden"
          name="idempotency_key"
          value={state.idempotencyKey ?? item.idempotencyKey}
        />

        <fieldset disabled={pending}>
          <legend className="text-base font-bold text-[#19285f]">Restock this item</legend>
          <p className="mt-1 text-sm text-slate-600">
            Adds purchased stock to the current balance. This does not overwrite the balance.
          </p>

          <div className="mt-4 grid gap-4 sm:grid-cols-[minmax(0,1fr)_minmax(0,2fr)_auto] sm:items-end">
            <label className="text-sm font-semibold text-slate-800">
              Quantity to add
              <input
                name="quantity"
                type="number"
                required
                min="0.0001"
                max="9999999999.9999"
                step="0.0001"
                inputMode="decimal"
                placeholder="0.0000"
                className="mt-2 min-h-11 w-full rounded-lg border border-slate-300 px-4 font-mono focus:border-blue-600 focus:outline-none focus:ring-2 focus:ring-blue-200"
              />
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
              {pending ? 'Recording…' : 'Record Restock'}
            </button>
          </div>
        </fieldset>

        {state.status !== 'idle' ? (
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
              ? ` Updated balance: ${formatQuantity(state.quantityOnHand)} ${readableUnit(item.baseUnit)}.`
              : ''}
          </p>
        ) : null}
      </form>
    </article>
  )
}
