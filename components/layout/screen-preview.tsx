'use client'

import { QueryClient, QueryClientContext, QueryClientProvider } from '@tanstack/react-query'
import { createContext, useContext, useEffect, useState, type ReactNode } from 'react'
import AdminLoading from './admin-loading'

type Facts = Record<string, string | number>
export type ScreenKey = readonly ['screen', string, string, string | null, string, string]
const CurrentScreen = createContext<ScreenKey | null>(null)

export function ScreenCache({ children }: { children: ReactNode }) {
  const [client] = useState(() => new QueryClient({ defaultOptions: { queries: { gcTime: 30_000 } } }))
  return <QueryClientProvider client={client}>{children}</QueryClientProvider>
}

export function ScreenScope({ scope, children }: { scope: ScreenKey; children: ReactNode }) {
  return <CurrentScreen.Provider value={scope}>{children}</CurrentScreen.Provider>
}

// Keep only display values. Never store forms, credentials, request IDs or action results.
export function RememberSummary({ facts }: { facts: Facts }) {
  const scope = useContext(CurrentScreen)
  const client = useContext(QueryClientContext)
  useEffect(() => {
    if (scope) client?.setQueryData(scope, facts)
  }, [client, scope, facts])
  return null
}

export function ScreenPreview({ scope }: { scope: ScreenKey }) {
  // Next may render a streaming fallback separately from the provider on the server.
  const client = useContext(QueryClientContext)
  const [data] = useState(() => {
    const query = client?.getQueryCache().find<Facts>({ queryKey: scope })
    return query && !query.isStaleByTime(30_000) ? query.state.data : undefined
  })
  if (!data) return <AdminLoading />
  return (
    <main data-admin-loading="" aria-busy="true" className="mx-auto max-w-[90rem] space-y-5 px-5 py-8 sm:px-8">
      <h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">{scope[4]}</h1>
      <p role="status" className="flex items-center gap-2 text-sm text-slate-600">
        <span className="size-4 rounded-full border-2 border-blue-600 border-t-transparent motion-safe:animate-spin" />
        Showing the last view while we check for updates…
      </p>
      <dl className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
        {Object.entries(data).map(([label, value]) => (
          <div key={label} className="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
            <dt className="text-sm font-semibold text-slate-600">{label}</dt>
            <dd className="mt-3 break-words text-2xl font-bold text-[#19285f]">{value}</dd>
          </div>
        ))}
      </dl>
    </main>
  )
}
