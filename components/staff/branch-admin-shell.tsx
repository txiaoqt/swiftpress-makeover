'use client'

import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { useRef, useState } from 'react'

import type { BranchAdminContext } from '../../lib/staff/branch-admin-workspace'

type IconName = 'dashboard' | 'orders' | 'standard' | 'tarpaulin' | 'inventory' | 'records' | 'reports' | 'verify' | 'menu' | 'close' | 'logout'

function Icon({ name }: { name: IconName }) {
  const paths: Record<IconName, React.ReactNode> = {
    dashboard: <><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/></>,
    orders: <><path d="M8 4h8M9 2h6v4H9z"/><rect x="5" y="4" width="14" height="18" rx="2"/><path d="M8 10h8M8 14h8M8 18h5"/></>,
    standard: <><path d="M14.7 6.3a4 4 0 0 0-5-5L12 3.6 3.6 12 2 10.4l-1 1L5.6 16l1-1L5 13.4 13.4 5l2.3 2.3a4 4 0 0 0-1 4.2l5.2 5.2 2.8-2.8-5.2-5.2a4 4 0 0 0-2.8-2.4Z"/></>,
    tarpaulin: <><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 8h10M7 12h10M7 16h6"/></>,
    inventory: <><path d="m3 7 9-4 9 4-9 4-9-4Z"/><path d="m3 7 9 4 9-4v10l-9 4-9-4V7Z"/><path d="M12 11v10"/></>,
    records: <><rect x="4" y="3" width="16" height="18" rx="2"/><path d="M8 8h8M8 12h8M8 16h5"/></>,
    reports: <><path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/><path d="m4 7 6-5 6 7 5-4"/></>,
    verify: <><path d="M4 4h5M15 4h5M4 20h5M15 20h5M4 4v5M20 4v5M4 15v5M20 15v5"/><path d="m9 12 2 2 4-5"/></>,
    menu: <path d="M4 7h16M4 12h16M4 17h16"/>,
    close: <path d="m6 6 12 12M18 6 6 18"/>,
    logout: <><path d="M10 17l5-5-5-5M15 12H3"/><path d="M14 3h5a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-5"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round">{paths[name]}</svg>
}

function Brand() {
  return <Link href="/staff" aria-label="SwiftPress Branch Dashboard" className="flex items-center gap-3 rounded-lg text-[#1f3177] outline-none focus-visible:ring-2 focus-visible:ring-blue-600">
    <span aria-hidden="true" className="relative grid size-10 place-items-center rounded-lg bg-[#123f5b] text-white shadow-sm"><svg viewBox="0 0 32 32" className="size-7 fill-none stroke-current stroke-2"><path d="M8 10V4h16v6M8 23H5a3 3 0 0 1-3-3v-7a3 3 0 0 1 3-3h22a3 3 0 0 1 3 3v7a3 3 0 0 1-3 3h-3"/><path d="M8 17h16v12H8z"/><path d="M12 21h8M12 25h6"/></svg><span className="absolute -right-1 -top-1 size-3 rounded-sm bg-[#f4b400]" /></span>
    <span className="text-[1.35rem] font-extrabold tracking-tight">SwiftPress</span>
  </Link>
}

const navigation = [
  { section: 'Main', links: [{ label: 'Dashboard', href: '/staff', icon: 'dashboard' as const }, { label: 'Orders', href: '/staff/orders', icon: 'orders' as const }] },
  { section: 'Operations', links: [{ label: 'Standard Operations', href: '/staff/standard-operations', icon: 'standard' as const }, { label: 'Job Batches', href: '/staff/job-batches', icon: 'standard' as const }, { label: 'Tarpaulin Operations', href: '/staff/tarpaulin', icon: 'tarpaulin' as const }] },
  { section: 'Records', links: [{ label: 'Order Verification', href: '/staff/order-verification', icon: 'verify' as const }, { label: 'Release Records', href: '/staff/release-records', icon: 'records' as const }, { label: 'Reports', href: '/staff/reports', icon: 'reports' as const }] },
  { section: 'Inventory', links: [{ label: 'Inventory', href: '/staff/inventory', icon: 'inventory' as const }, { label: 'Inventory Transactions', href: '/staff/inventory-transactions', icon: 'inventory' as const }] },
]

const heavyOperationsRoutes = new Set(['/staff/standard-operations', '/staff/job-batches', '/staff/tarpaulin'])

function Sidebar({ context, close, openLogout }: { context: BranchAdminContext; close?: () => void; openLogout: () => void }) {
  const pathname = usePathname()
  return <div className="flex h-full flex-col bg-white">
    <div className="flex h-16 items-center justify-between border-b border-slate-200 px-5"><Brand />{close ? <button type="button" onClick={close} aria-label="Close navigation" className="grid size-11 place-items-center rounded-lg text-slate-600 hover:bg-slate-100"><Icon name="close" /></button> : null}</div>
    <nav aria-label="Branch Admin navigation" className="flex-1 overflow-y-auto px-4 py-6">
      {navigation.map((group) => <section key={group.section} className="mb-7"><h2 className="px-3 text-xs font-bold uppercase tracking-[0.13em] text-slate-400">{group.section}</h2><ul className="mt-2 space-y-1">{group.links.map((item) => {
        const active = item.href === '/staff' ? pathname === item.href : pathname === item.href || pathname.startsWith(`${item.href}/`)
        return <li key={item.href}><Link href={item.href} prefetch={heavyOperationsRoutes.has(item.href) ? false : undefined} onClick={close} aria-current={active ? 'page' : undefined} className={`flex min-h-11 items-center gap-3 rounded-lg px-3 py-2.5 text-sm font-semibold transition ${active ? 'bg-[#dff3f0] text-[#123f5b]' : 'text-slate-700 hover:bg-slate-100 hover:text-[#123f5b]'}`}><Icon name={item.icon} />{item.label}</Link></li>
      })}</ul></section>)}
    </nav>
    <div className="border-t border-slate-200 p-4"><div className="rounded-xl bg-slate-50 p-3"><p className="truncate font-bold text-[#19285f]">{context.displayName}</p><p className="text-sm text-slate-600">Branch Admin</p><p className="mt-1 text-xs font-semibold text-teal-700">{context.branch.name}</p></div><button type="button" onClick={openLogout} className="mt-2 flex min-h-11 w-full items-center gap-3 rounded-lg px-3 text-sm font-semibold text-slate-700 hover:bg-red-50 hover:text-red-700"><Icon name="logout" />Log Out</button></div>
  </div>
}

export function BranchAdminShell({ context, signOutAction, children }: { context: BranchAdminContext; signOutAction: () => Promise<void>; children: React.ReactNode }) {
  const [mobileOpen, setMobileOpen] = useState(false)
  const dialogRef = useRef<HTMLDialogElement>(null)
  const openLogout = () => dialogRef.current?.showModal()
  return <div className="min-h-screen bg-[#f7f9fc] lg:pl-72">
    <aside className="fixed inset-y-0 left-0 z-30 hidden w-72 border-r border-slate-200 lg:block"><Sidebar context={context} openLogout={openLogout} /></aside>
    {mobileOpen ? <div className="fixed inset-0 z-40 lg:hidden"><button type="button" aria-label="Close navigation overlay" className="absolute inset-0 bg-slate-950/45" onClick={() => setMobileOpen(false)} /><aside className="relative h-full w-[min(20rem,88vw)] border-r border-slate-200 shadow-2xl"><Sidebar context={context} close={() => setMobileOpen(false)} openLogout={openLogout} /></aside></div> : null}
    <header className="sticky top-0 z-20 flex h-16 items-center gap-4 bg-[#123f5b] px-4 text-white shadow-sm sm:px-6"><button type="button" onClick={() => setMobileOpen(true)} aria-label="Open navigation" aria-expanded={mobileOpen} className="grid size-11 place-items-center rounded-lg hover:bg-white/10 lg:hidden"><Icon name="menu" /></button><div className="min-w-0"><p className="truncate text-sm font-bold">{context.branch.name}</p><p className="truncate text-xs text-blue-100">{context.branch.address}</p></div><span className="ml-auto rounded-full border border-white/20 bg-white/10 px-3 py-1 text-xs font-bold">Branch Admin</span></header>
    <div>{children}</div>
    <dialog id="branch-admin-logout-dialog" ref={dialogRef} aria-labelledby="logout-title" className="m-auto w-[min(22rem,calc(100%-2rem))] rounded-2xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60">
      <div className="p-6 text-center"><h2 id="logout-title" className="text-lg font-bold text-slate-950">Are you sure you want to log out?</h2></div><div className="grid grid-cols-2 border-t border-slate-200"><form method="dialog" className="border-r border-slate-200"><button className="min-h-14 w-full font-semibold text-slate-600 hover:bg-slate-50">Cancel</button></form><form action={signOutAction}><button className="min-h-14 w-full font-semibold text-blue-600 hover:bg-blue-50">Log Out</button></form></div>
    </dialog>
  </div>
}
