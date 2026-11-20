import type { ReactNode } from 'react'

export function UnifiedOrderSection({ step, title, description, children, status }: {
  step: number; title: string; description?: string; children: ReactNode; status?: ReactNode
}) {
  return <section className="mt-[18px] min-w-0 rounded-xl border border-slate-200 bg-white px-3.5 py-[18px] shadow-[0_3px_12px_rgba(15,23,42,0.055)] sm:px-7 sm:py-6">
    <header className="mb-[18px] flex items-start gap-2.5">
      <span aria-hidden="true" className="grid size-7 shrink-0 place-items-center rounded-full bg-[#0f766e] text-sm font-bold text-white">{step}</span>
      <div className="min-w-0 flex-1"><h2 className="text-[19px] font-bold tracking-tight text-[#19285f] sm:text-[22px]">{title}</h2>{description ? <p className="mt-1.5 text-[13px] leading-5 text-slate-500">{description}</p> : null}</div>
      {status}
    </header>
    {children}
  </section>
}
