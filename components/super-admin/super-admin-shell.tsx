'use client'

import Image from 'next/image'
import Link from 'next/link'
import { usePathname } from 'next/navigation'
import { useState } from 'react'

export function SuperAdminShell({ displayName, signOutAction, children }: {
  displayName: string; signOutAction: () => Promise<void>; children: React.ReactNode
}) {
  const [mobileOpen, setMobileOpen] = useState(false)
  const pathname = usePathname()
  const navigation = [
    { href: '/super-admin', label: 'Dashboard' },
    { href: '/super-admin/branches', label: 'Branch Management' },
    { href: '/super-admin/staff', label: 'Staff Management' },
    { href: '/super-admin/configuration', label: 'Global Configuration' },
    { href: '/super-admin/inventory', label: 'Inventory Administration' },
    { href: '/super-admin/reports', label: 'Reporting & Export' },
  ]
  const sidebar = <div className="flex h-full flex-col bg-white">
    <Link href="/super-admin" className="flex min-h-[4.5rem] items-center gap-3 border-b border-slate-200 px-5 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700" onClick={() => setMobileOpen(false)}>
      <Image src="/branding/swiftpress-logo.png" alt="" width={40} height={40} priority />
      <span className="text-xl font-extrabold text-[#17365d]">SwiftPress</span>
    </Link>
    <nav aria-label="Super Admin navigation" className="flex-1 space-y-1 p-4">
      {navigation.map((item) => <Link key={item.href} href={item.href} onClick={() => setMobileOpen(false)}
        aria-current={pathname === item.href ? 'page' : undefined}
        className={`flex min-h-11 items-center rounded-[10px] px-3 text-sm font-semibold focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700 ${pathname === item.href ? 'bg-[#dff3f0] text-[#123f5b]' : 'text-slate-700 hover:bg-slate-100'}`}>{item.label}</Link>)}
    </nav>
    <form action={signOutAction} className="border-t border-slate-200 p-4"><button className="min-h-11 w-full rounded-lg text-left font-semibold text-slate-700 hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-blue-700">Log out</button></form>
  </div>
  return <div className="min-h-screen bg-[#f7f9fc] lg:pl-72">
    <aside className="fixed inset-y-0 left-0 hidden w-72 border-r border-slate-200 lg:block">{sidebar}</aside>
    {mobileOpen && <div className="fixed inset-0 z-40 lg:hidden"><button type="button" aria-label="Close navigation" onClick={() => setMobileOpen(false)} className="absolute inset-0 bg-slate-950/45"/><aside className="relative h-full w-[min(20rem,88vw)]">{sidebar}</aside></div>}
    <header className="sticky top-0 z-20 flex min-h-[4.5rem] items-center gap-4 bg-[#17365d] px-4 text-white sm:px-8">
      <button type="button" onClick={() => setMobileOpen(true)} aria-label="Open navigation" aria-expanded={mobileOpen} className="grid size-11 place-items-center rounded-lg hover:bg-white/10 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-white lg:hidden">☰</button>
      <span className="font-bold">Super Admin</span><Link href="/super-admin/account" aria-current={pathname === '/super-admin/account' ? 'page' : undefined} className="ml-auto truncate rounded-lg px-2 py-2 text-sm outline-none hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white">{displayName}</Link>
    </header>
    {children}
  </div>
}
