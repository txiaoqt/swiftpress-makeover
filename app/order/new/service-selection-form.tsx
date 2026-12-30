'use client'

import { useActionState, useState } from 'react'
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

type ServicePresentation = {
  description: string
  icon: 'document' | 'palette' | 'book' | 'photo' | 'banner'
  iconClassName: string
}

const servicePresentation: Record<
  string,
  ServicePresentation
> = {
  bw_print: {
    description: 'Documents, forms',
    icon: 'document',
    iconClassName: 'bg-blue-100 text-blue-600',
  },
  colored_print: {
    description: 'Brochures, flyers, posters',
    icon: 'palette',
    iconClassName: 'bg-red-100 text-red-600',
  },
  book_binding: {
    description: 'Reports, portfolios, thesis',
    icon: 'book',
    iconClassName: 'bg-teal-100 text-teal-700',
  },
  photo_print: {
    description: 'ID photos, portraits',
    icon: 'photo',
    iconClassName: 'bg-amber-100 text-amber-600',
  },
  tarpaulin_printing: {
    description: 'Large-format fixed-size printing',
    icon: 'banner',
    iconClassName: 'bg-violet-100 text-violet-600',
  },
}

const fallbackPresentation: ServicePresentation = {
  description: 'Printing service',
  icon: 'document',
  iconClassName: 'bg-slate-100 text-slate-600',
}

function ServiceIcon({
  icon,
}: Pick<ServicePresentation, 'icon'>) {
  if (icon === 'palette') {
    return (
      <svg
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        className="size-8"
      >
        <path
          d="M12 3a9 9 0 0 0 0 18h1.35a2.15 2.15 0 0 0 1.4-3.78 1.6 1.6 0 0 1 1.04-2.82H18A3 3 0 0 0 21 11.4 8.7 8.7 0 0 0 12 3Z"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinejoin="round"
        />
        <circle cx="7.5" cy="11" r="1.25" fill="currentColor" />
        <circle cx="10" cy="7" r="1.25" fill="currentColor" />
        <circle cx="15" cy="7.5" r="1.25" fill="currentColor" />
      </svg>
    )
  }

  if (icon === 'book') {
    return (
      <svg
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        className="size-8"
      >
        <path
          d="M5 5.5 14.5 3v15L5 20.5v-15Z"
          fill="currentColor"
          opacity=".2"
        />
        <path
          d="M5 5.5 14.5 3v15L5 20.5v-15Zm9.5-1.2H19v15h-4.5M8 7.2l4-1.05"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
    )
  }

  if (icon === 'photo') {
    return (
      <svg
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        className="size-8"
      >
        <rect
          x="3.5"
          y="4"
          width="17"
          height="16"
          rx="2"
          stroke="currentColor"
          strokeWidth="1.8"
        />
        <circle cx="9" cy="9" r="1.5" fill="currentColor" />
        <path
          d="m5.5 17 4.2-4.2 2.8 2.8 2.1-2.1 3.9 3.5"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
    )
  }

  if (icon === 'banner') {
    return (
      <svg
        viewBox="0 0 24 24"
        fill="none"
        aria-hidden="true"
        className="size-8"
      >
        <path
          d="M4 5h16v11H4V5Zm3 11v3m10-3v3M7 19h10"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
        <path
          d="m7 13 3-3 2.3 2.3L15 9.6l2 2.1"
          stroke="currentColor"
          strokeWidth="1.8"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
    )
  }

  return (
    <svg
      viewBox="0 0 24 24"
      fill="none"
      aria-hidden="true"
      className="size-8"
    >
      <path
        d="M6 3.5h8l4 4V20.5H6v-17Z"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinejoin="round"
      />
      <path
        d="M14 3.5v4h4M9 12h6M9 15.5h6"
        stroke="currentColor"
        strokeWidth="1.8"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  )
}

const initialState: ServiceSelectionActionState = {
  status: 'idle',
  message: '',
}

export function ServiceSelectionForm({
  services,
}: ServiceSelectionFormProps) {
  const [selected, setSelected] = useState<string | null>(null)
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
      className="mt-6"
      aria-describedby={errorId}
      aria-busy={pending}
    >
      <fieldset disabled={pending}>
        <legend className="sr-only">
          Available services
        </legend>

        <div className="grid grid-cols-1 gap-3 sm:gap-4 sm:grid-cols-2">
          {services.map((service) => {
            const presentation =
              servicePresentation[service.code] ??
              fallbackPresentation
            const isTarpaulin =
              service.code ===
              'tarpaulin_printing'

            return (
              <button
                key={service.code}
                type="submit"
                name="serviceCode"
                value={service.code}
                onClick={() => setSelected(service.code)}
                disabled={pending}
                aria-disabled={pending}
                className={`group relative flex max-sm:min-h-[5rem] min-h-40 w-full items-center gap-3 sm:flex-col sm:items-start sm:gap-0 rounded-lg border border-slate-200 bg-white p-3 pr-9 text-left sm:p-4 shadow-sm outline-none transition duration-200 hover:-translate-y-0.5 hover:border-blue-300 hover:shadow-md focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2 disabled:cursor-wait disabled:opacity-60 disabled:hover:translate-y-0 ${isTarpaulin ? 'sm:col-span-2 sm:min-h-32' : ''}`}
              >
                <span
                  className={`grid size-10 shrink-0 place-items-center sm:size-12 rounded-lg ${presentation.iconClassName}`}
                >
                  <ServiceIcon
                    icon={presentation.icon}
                  />
                </span>

                <span
                  aria-hidden="true"
                  className="absolute right-3 top-1/2 -translate-y-1/2 sm:right-4 sm:top-5 sm:translate-y-0 text-xl leading-none text-slate-500 transition group-hover:translate-x-0.5 group-hover:text-[#19285f]"
                >
                  {pending && selected === service.code
                    ? <span className="block size-5 rounded-full border-2 border-blue-600 border-t-transparent motion-safe:animate-spin" />
                    : '›'}
                </span>

                <span className="min-w-0 sm:contents">
                  <span className="block text-base font-bold sm:mt-4 sm:text-xl leading-tight text-[#19285f]">
                    {service.displayName}
                  </span>

                  <span className="mt-1 block text-sm leading-snug sm:mt-1.5 sm:leading-6 text-slate-600">
                    {presentation.description}
                  </span>
                </span>
              </button>
            )
          })}
        </div>
      </fieldset>

      <p
        aria-live="polite"
        className={pending ? 'mt-5 text-center text-sm font-semibold text-slate-600' : 'sr-only'}
      >
        {pending
          ? 'Starting your order setup...'
          : ''}
      </p>

      {state.status === 'error' ? (
        <p
          id="service-selection-error"
          role="alert"
          aria-live="polite"
          className="mt-5 rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm leading-6 text-red-800"
        >
          {state.message}
        </p>
      ) : null}
    </form>
  )
}
