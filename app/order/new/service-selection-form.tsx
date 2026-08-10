'use client'

import { useActionState } from 'react'
import {
  createRegisteredCustomerDraftAction,
  type ServiceSelectionActionState,
} from './actions'

type ServiceOption = {
  code: string
  displayName: string
}

type ServiceSelectionFormProps = {
  services: ServiceOption[]
}

const initialState: ServiceSelectionActionState = {
  status: 'idle',
  message: '',
}

export function ServiceSelectionForm({
  services,
}: ServiceSelectionFormProps) {
  const [state, formAction, pending] =
    useActionState(
      createRegisteredCustomerDraftAction,
      initialState,
    )

  const errorId =
    state.status === 'error'
      ? 'service-selection-error'
      : undefined

  return (
    <form
      action={formAction}
      className="mt-8 space-y-6"
      aria-describedby={errorId}
    >
      <fieldset disabled={pending}>
        <legend className="text-base font-semibold text-slate-950">
          Available services
        </legend>

        <p className="mt-1 text-sm leading-6 text-slate-600">
          Choose one service to begin a new order
          setup.
        </p>

        <div className="mt-4 space-y-3">
          {services.map((service) => {
            const inputId =
              `service-${service.code}`

            return (
              <label
                key={service.code}
                htmlFor={inputId}
                className="flex cursor-pointer gap-3 rounded-xl border border-slate-200 bg-white p-4 outline-none transition hover:border-teal-600 has-[:checked]:border-teal-700 has-[:checked]:ring-2 has-[:checked]:ring-teal-700/20 has-[:focus-visible]:ring-2 has-[:focus-visible]:ring-teal-600 has-[:focus-visible]:ring-offset-2"
              >
                <input
                  id={inputId}
                  type="radio"
                  name="serviceCode"
                  value={service.code}
                  required
                  className="mt-1 h-4 w-4 accent-teal-700"
                />

                <span className="font-semibold text-slate-950">
                  {service.displayName}
                </span>
              </label>
            )
          })}
        </div>
      </fieldset>

      {state.status === 'error' ? (
        <p
          id="service-selection-error"
          role="alert"
          aria-live="polite"
          className="rounded-xl bg-red-50 px-4 py-3 text-sm leading-6 text-red-800"
        >
          {state.message}
        </p>
      ) : null}

      <button
        type="submit"
        disabled={pending}
        aria-disabled={pending}
        className="inline-flex min-h-12 w-full items-center justify-center rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
      >
        {pending
          ? 'Starting order...'
          : 'Start order setup'}
      </button>
    </form>
  )
}
