'use client'

import Link from '@/web/link'
import { useState } from 'react'

export function CustomRangePanel({ active, children, href, triggerClassName }: { active: boolean; children: React.ReactNode; href: string; triggerClassName: string }) {
  const [open, setOpen] = useState(active)

  return <>
    <Link href={href} onClick={(event) => { if (active) event.preventDefault(); setOpen(true) }} aria-current={active ? 'page' : undefined} className={triggerClassName}>Custom Range</Link>
    {active && open ? <div className="basis-full"><div className="relative mt-2 w-full rounded-xl border border-slate-200 bg-slate-50/70 p-4 pr-12 lg:w-fit">
      <button type="button" onClick={() => setOpen(false)} aria-label="Close custom range editor" className="absolute right-2 top-2 grid size-8 place-items-center rounded-lg text-slate-500 outline-none transition-colors hover:bg-slate-200/70 hover:text-[#19285f] focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"><svg aria-hidden="true" viewBox="0 0 24 24" className="size-4 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
      {children}
    </div></div> : null}
  </>
}
