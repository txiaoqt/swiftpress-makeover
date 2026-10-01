'use client'

import { useState, type ReactNode } from 'react'

type SectionKey = 'overview' | 'sales' | 'performance' | 'inventory' | 'operations' | 'customers'

const sections: Array<{ key: SectionKey; label: string; icon: ReactNode }> = [
  { key: 'overview', label: 'Overview', icon: <path d="M4 20V10M10 20V4M16 20v-7M22 20V7M2 20h22"/> },
  { key: 'sales', label: 'Sales', icon: <path d="M3 5h2l2.4 10.5h10.8L21 8H7M10 20h.01M18 20h.01"/> },
  { key: 'performance', label: 'Performance', icon: <path d="M3 20h18M5 17l4-5 4 2 6-8M16 6h3v3"/> },
  { key: 'inventory', label: 'Inventory', icon: <><path d="m12 3 8 4-8 4-8-4 8-4Z"/><path d="M12 11v10M4 7v10l8 4 8-4V7"/></> },
  { key: 'operations', label: 'Operations', icon: <><path d="m12 3 8 4-8 4-8-4 8-4Z"/><path d="m4 12 8 4 8-4M4 17l8 4 8-4"/></> },
  { key: 'customers', label: 'Customers', icon: <><circle cx="9" cy="9" r="3"/><circle cx="17" cy="10" r="2"/><path d="M3 20c0-4 2-6 6-6s6 2 6 6M15 15c3 0 5 1.5 5 4"/></> },
]

type ReportSectionNavigationProps = Record<SectionKey, ReactNode> & { printMode?: boolean }

export function ReportSectionNavigation({ overview, sales, performance, inventory, operations, customers, printMode = false }: ReportSectionNavigationProps) {
  const [active, setActive] = useState<SectionKey>('overview')
  const content = { overview, sales, performance, inventory, operations, customers }[active]
  if (printMode) return <div className="space-y-5">{overview}{sales}{performance}{inventory}{operations}{customers}</div>
  return <section className="-mt-1 overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm"><div className="overflow-x-auto border-b border-slate-200 px-4" aria-label="Report sections"><div role="tablist" className="flex min-w-max gap-3 sm:gap-7">{sections.map(section => <button key={section.key} type="button" role="tab" id={`report-tab-${section.key}`} aria-selected={active === section.key} aria-controls="report-section-content" onClick={() => setActive(section.key)} className={`relative inline-flex min-h-12 items-center gap-2 whitespace-nowrap px-2 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${active === section.key ? 'text-teal-700 after:absolute after:inset-x-0 after:bottom-0 after:h-0.5 after:bg-teal-600' : 'text-slate-500 hover:text-slate-800'}`}><svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round">{section.icon}</svg>{section.label}</button>)}</div></div><div id="report-section-content" role="tabpanel" aria-labelledby={`report-tab-${active}`} className="space-y-5 p-4 pt-3 sm:p-5 sm:pt-4">{content}</div></section>
}
