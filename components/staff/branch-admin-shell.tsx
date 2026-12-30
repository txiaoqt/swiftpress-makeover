'use client'
import { SidebarLinkIcon } from '../layout/sidebar-link-icon'
import { SignOutForm } from '../layout/sign-out-form'
import type { SignOutResult } from '../../lib/auth/sign-out-result'

import { NotificationBadge, NotificationList } from '../notifications/notification-list'
import type { StaffNotificationRefresh } from '../../lib/notifications/staff-refresh'
import { useStaffNotificationRefresh } from '../../lib/notifications/use-staff-notification-refresh'

import Link from '@/web/link'
import Image from '@/web/image'
import { usePathname } from '@/web/nav'
import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react'

import type { BranchAdminContext } from '../../lib/staff/branch-admin-workspace'

type IconName = 'dashboard' | 'orders' | 'batches' | 'standard' | 'tarpaulin' | 'inventory' | 'releaseRecords' | 'inventoryTransactions' | 'reports' | 'verify' | 'menu' | 'close' | 'logout' | 'chevron' | 'bell' | 'collapse' | 'expand'

function Icon({ name }: { name: IconName }) {
  const paths: Record<IconName, React.ReactNode> = {
    dashboard: <><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/></>,
    orders: <><path d="M8 4h8M9 2h6v4H9z"/><rect x="5" y="4" width="14" height="18" rx="2"/><path d="M8 10h8M8 14h8M8 18h5"/></>,
    batches: <><rect x="3" y="5" width="18" height="5" rx="1"/><rect x="3" y="14" width="18" height="5" rx="1"/><path d="M7 10v4M17 10v4"/></>,
    standard: <><path d="M14.7 6.3a4 4 0 0 0-5-5L12 3.6 3.6 12 2 10.4l-1 1L5.6 16l1-1L5 13.4 13.4 5l2.3 2.3a4 4 0 0 0-1 4.2l5.2 5.2 2.8-2.8-5.2-5.2a4 4 0 0 0-2.8-2.4Z"/></>,
    tarpaulin: <><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 8h10M7 12h10M7 16h6"/></>,
    inventory: <><path d="m3 7 9-4 9 4-9 4-9-4Z"/><path d="m3 7 9 4 9-4v10l-9 4-9-4V7Z"/><path d="M12 11v10"/></>,
    releaseRecords: <><path d="M8 4h8M9 2h6v4H9z"/><rect x="5" y="4" width="14" height="18" rx="2"/><path d="m8 14 2 2 5-5"/></>,
    inventoryTransactions: <><path d="m4 7 8-4 8 4-8 4-8-4Z"/><path d="M4 7v5M20 7v5M12 11v3M4 17h12m0 0-3-3m3 3-3 3"/></>,
    reports: <><path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/><path d="m4 7 6-5 6 7 5-4"/></>,
    verify: <><path d="M4 4h5M15 4h5M4 20h5M15 20h5M4 4v5M20 4v5M4 15v5M20 15v5"/><path d="m9 12 2 2 4-5"/></>,
    menu: <path d="M4 7h16M4 12h16M4 17h16"/>,
    close: <path d="m6 6 12 12M18 6 6 18"/>,
    logout: <><path d="M10 17l5-5-5-5M15 12H3"/><path d="M14 3h5a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-5"/></>,
    chevron: <path d="m8 10 4 4 4-4"/>,
    bell: <><path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9"/><path d="M10 21h4"/></>,
    collapse: <><path d="m14 17-5-5 5-5"/><path d="M19 4v16"/></>,
    expand: <><path d="m10 7 5 5-5 5"/><path d="M5 4v16"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round">{paths[name]}</svg>
}

function Brand({ shopName, compact = false, close }: { shopName: string; compact?: boolean; close?: () => void }) {
  return <Link prefetch={false} href="/staff" onClick={close} aria-label={`${shopName} Branch Dashboard`} className="flex items-center gap-3 rounded-lg outline-none focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">
    <Image src="/branding/swiftpress-logo.png" alt="" width={40} height={40} priority />
    {compact ? null : <span className="min-w-0 break-words text-xl font-extrabold tracking-tight text-[#17365d]">{shopName}</span>}
  </Link>
}

const navigation = [
  { section: 'Main', links: [{ label: 'Dashboard', href: '/staff', icon: 'dashboard' as const }, { label: 'Orders', href: '/staff/orders', icon: 'orders' as const }] },
  { section: 'Operations', links: [{ label: 'Job Batches', href: '/staff/job-batches', icon: 'batches' as const }, { label: 'Order Verification', href: '/staff/order-verification', icon: 'verify' as const }, { label: 'Standard Operations', href: '/staff/standard-operations', icon: 'standard' as const }, { label: 'Tarpaulin Operations', href: '/staff/tarpaulin', icon: 'tarpaulin' as const }] },
  { section: 'Records', links: [{ label: 'Order Release Log', href: '/staff/release-records', icon: 'releaseRecords' as const }, { label: 'Reports', href: '/staff/reports', icon: 'reports' as const }] },
  { section: 'Inventory', links: [{ label: 'Inventory', href: '/staff/inventory', icon: 'inventory' as const }, { label: 'Inventory Transactions', href: '/staff/inventory-transactions', icon: 'inventoryTransactions' as const }] },
]



const desktopSidebarStorageKey = 'swiftpress-branch-admin-sidebar-collapsed'
const desktopSidebarSubscribers = new Set<() => void>()

function getDesktopSidebarSnapshot() {
  return window.sessionStorage.getItem(desktopSidebarStorageKey) === 'true'
}

function getDesktopSidebarServerSnapshot() {
  return false
}

function subscribeToDesktopSidebar(callback: () => void) {
  desktopSidebarSubscribers.add(callback)
  return () => desktopSidebarSubscribers.delete(callback)
}

function setDesktopSidebarCollapsed(collapsed: boolean) {
  window.sessionStorage.setItem(desktopSidebarStorageKey, String(collapsed))
  desktopSidebarSubscribers.forEach((callback) => callback())
}

function initials(displayName: string) {
  return displayName.trim().split(/\s+/).slice(0, 2).map((part) => part[0]?.toUpperCase()).join('') || 'BA'
}

function Sidebar({ shopName, close, openLogout, collapsed = false, toggleCollapsed }: { shopName: string; close?: () => void; openLogout: () => void; collapsed?: boolean; toggleCollapsed?: () => void }) {
  const pathname = usePathname()
  return <div className="flex h-full flex-col bg-white">
    <div className={`flex h-[4.5rem] items-center justify-between border-b border-slate-200 ${collapsed ? 'px-2' : 'px-5'}`}><Brand shopName={shopName} compact={collapsed} close={close} />{close ? <button type="button" onClick={close} aria-label="Close navigation" className="grid size-11 place-items-center rounded-lg text-slate-600 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><Icon name="close" /></button> : toggleCollapsed ? <button type="button" onClick={toggleCollapsed} aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'} aria-expanded={!collapsed} title={collapsed ? 'Expand sidebar' : 'Collapse sidebar'} className="grid size-10 shrink-0 place-items-center rounded-lg text-slate-500 outline-none hover:bg-slate-100 hover:text-[#123f5b] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><Icon name={collapsed ? 'expand' : 'collapse'} /></button> : null}</div>
    <nav aria-label="Branch Admin navigation" className={`flex-1 overflow-y-auto py-5 ${collapsed ? 'px-2' : 'px-4'}`}>
      {navigation.map((group) => <section key={group.section} className={collapsed ? 'mb-4' : 'mb-7'}>{collapsed ? null : <h2 className="px-3 text-xs font-bold uppercase tracking-[0.13em] text-slate-400">{group.section}</h2>}<ul className={`${collapsed ? '' : 'mt-2'} space-y-1`}>{group.links.map((item) => {
        const active = item.href === '/staff' ? pathname === item.href : pathname === item.href || pathname.startsWith(`${item.href}/`)
        return <li key={item.href}><Link prefetch={false} href={item.href} onClick={close} aria-current={active ? 'page' : undefined} aria-label={collapsed ? item.label : undefined} title={collapsed ? item.label : undefined} className={`flex min-h-11 items-center rounded-[10px] py-2.5 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 ${collapsed ? 'justify-center px-2' : 'gap-3 px-3'} ${active ? 'bg-[#dff3f0] text-[#123f5b]' : 'text-slate-700 hover:bg-slate-100 hover:text-[#123f5b]'}`}><SidebarLinkIcon><Icon name={item.icon} /></SidebarLinkIcon>{collapsed ? null : <span>{item.label}</span>}</Link></li>
      })}</ul></section>)}
    </nav>
    <div className={`border-t border-slate-200 ${collapsed ? 'p-2' : 'p-4'}`}><button type="button" onClick={openLogout} aria-label={collapsed ? 'Log out' : undefined} title={collapsed ? 'Log out' : undefined} className={`flex min-h-11 w-full items-center rounded-[10px] text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-red-50 hover:text-red-700 focus-visible:ring-2 focus-visible:ring-red-700 focus-visible:ring-offset-2 ${collapsed ? 'justify-center px-2' : 'gap-3 px-3'}`}><Icon name="logout" />{collapsed ? null : <span>Log out</span>}</button></div>
  </div>
}

export function BranchAdminShell({ shopName, context, signOutAction, children, notifications }: { shopName: string; notifications: StaffNotificationRefresh; context: BranchAdminContext; signOutAction: (form: FormData) => Promise<SignOutResult>; children: React.ReactNode }) {
  const pathname = usePathname()
  const [mobileOpen, setMobileOpen] = useState(false)
  const desktopCollapsed = useSyncExternalStore(
    subscribeToDesktopSidebar,
    getDesktopSidebarSnapshot,
    getDesktopSidebarServerSnapshot,
  )
  const [notificationsOpen, setNotificationsOpen] = useState(false)
  const staffNotifications = useStaffNotificationRefresh(notifications)
  const cancelStaffRefresh = staffNotifications.close
  const closeNotifications = useCallback(() => { cancelStaffRefresh(); setNotificationsOpen(false) }, [cancelStaffRefresh])
  const toggleNotifications = () => {
    if (notificationsOpen) closeNotifications()
    else { setNotificationsOpen(true); staffNotifications.open() }
  }
  const dialogRef = useRef<HTMLDialogElement>(null)
  const notificationButtonRef = useRef<HTMLDivElement>(null)
  const notificationPanelRef = useRef<HTMLElement>(null)
  const openLogout = () => dialogRef.current?.showModal()

  const toggleDesktopSidebar = () => {
    setDesktopSidebarCollapsed(!desktopCollapsed)
  }

  useEffect(() => {
    if (!notificationsOpen) return
    const closeOnOutsideClick = (event: PointerEvent) => {
      const target = event.target as Node
      if (notificationButtonRef.current?.contains(target) || notificationPanelRef.current?.contains(target)) return
      closeNotifications()
    }
    const closeOnEscape = (event: KeyboardEvent) => {
      if (event.key === 'Escape') { closeNotifications(); notificationButtonRef.current?.querySelector('button')?.focus() }
    }
    document.addEventListener('pointerdown', closeOnOutsideClick, true)
    document.addEventListener('keydown', closeOnEscape)
    return () => {
      document.removeEventListener('pointerdown', closeOnOutsideClick, true)
      document.removeEventListener('keydown', closeOnEscape)
    }
  }, [notificationsOpen, closeNotifications])
  return <div className={`admin-workspace min-h-screen bg-[#f7f9fc] transition-[padding] duration-200 motion-reduce:transition-none [&>header]:border-white/15 [&>header]:bg-[#103955]/[0.94] [&>header]:shadow-sm [&>header]:backdrop-blur-sm supports-[backdrop-filter]:[&>header]:bg-[#103955]/[0.92] ${desktopCollapsed ? 'lg:pl-24' : 'lg:pl-72'}`}>
    <aside className={`fixed inset-y-0 left-0 z-30 hidden border-r border-slate-200 transition-[width] duration-200 motion-reduce:transition-none lg:block ${desktopCollapsed ? 'w-24' : 'w-72'}`}><Sidebar shopName={shopName} openLogout={openLogout} collapsed={desktopCollapsed} toggleCollapsed={toggleDesktopSidebar} /></aside>
    {mobileOpen ? <div className="admin-drawer fixed inset-0 z-40 lg:hidden"><button type="button" aria-label="Close navigation overlay" className="absolute inset-0 bg-slate-950/45" onClick={() => setMobileOpen(false)} /><aside className="relative h-full w-[min(20rem,88vw)] border-r border-slate-200 shadow-2xl"><Sidebar shopName={shopName} close={() => setMobileOpen(false)} openLogout={openLogout} /></aside></div> : null}
    <header className="sticky top-0 z-20 flex min-h-[4.5rem] items-center gap-3 border-b border-white/10 bg-[#17365d] px-4 text-white sm:gap-4 sm:px-6 lg:px-8">
      <button type="button" onClick={() => setMobileOpen(true)} aria-label="Open navigation" aria-expanded={mobileOpen} className="grid size-11 shrink-0 place-items-center rounded-lg outline-none hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#17365d] lg:hidden"><Icon name="menu" /></button>
      <div className="min-w-0"><p className="truncate text-sm font-extrabold sm:text-base">{context.branch.name}</p><p className="hidden truncate text-xs text-blue-100 min-[440px]:block">{context.branch.address}</p></div>
      <div className="ml-auto flex shrink-0 items-center gap-2">
        <div ref={notificationButtonRef} className="relative">
          <button type="button" onClick={toggleNotifications} aria-label="Notifications" aria-expanded={notificationsOpen} aria-controls="branch-admin-notifications" className="relative grid size-11 shrink-0 place-items-center rounded-lg text-blue-100 outline-none transition hover:bg-white/10 hover:text-white focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#103955]"><Icon name="bell" /><NotificationBadge count={staffNotifications.snapshot.unreadCount} /></button>
        </div>
        <span aria-hidden="true" className="h-7 w-px bg-white/20"/>
        <Link prefetch={false} href="/staff/account" title={context.displayName} aria-current={pathname === '/staff/account' ? 'page' : undefined} className="flex min-h-11 items-center gap-2 rounded-lg px-1.5 outline-none transition-colors hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#103955]"><span aria-hidden="true" className="grid size-9 place-items-center rounded-full bg-[#dff3f0] text-xs font-extrabold text-[#123f5b]">{initials(context.displayName)}</span><span className="hidden text-sm font-semibold sm:inline">Branch Admin</span></Link>
      </div>
    </header>
    {notificationsOpen ? <><div aria-hidden="true" className="pointer-events-none fixed inset-0 z-40 bg-slate-950/15 backdrop-blur-[1px]"/><section ref={notificationPanelRef} id="branch-admin-notifications" aria-labelledby="branch-admin-notifications-title" aria-busy={staffNotifications.loading} className="mobile-notification-panel fixed right-4 top-[4.75rem] z-50 w-[min(22rem,calc(100%_-_2rem))] rounded-xl border border-slate-200 bg-white p-5 text-slate-800 shadow-2xl sm:right-[clamp(1rem,calc(100%_-_23rem),10rem)]">
      <div className="flex items-center justify-between gap-3"><h2 id="branch-admin-notifications-title" className="text-base font-extrabold text-[#19285f]">Notifications</h2><button type="button" onClick={closeNotifications} aria-label="Close notifications" className="grid size-8 shrink-0 place-items-center rounded-lg text-slate-500 outline-none transition-colors hover:bg-slate-100 hover:text-[#19285f] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><Icon name="close" /></button></div>
      <NotificationList snapshot={staffNotifications.snapshot} role="branch_admin" compact onNavigate={closeNotifications} onMarkedAll={staffNotifications.invalidate} />
    </section></> : null}
    <div className="admin-content">{children}</div>
    <dialog id="branch-admin-logout-dialog" ref={dialogRef} aria-labelledby="logout-title" className="m-auto w-[min(22rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60">
      <div className="p-6 text-center"><h2 id="logout-title" className="text-lg font-bold text-slate-950">Are you sure you want to log out?</h2></div><div className="grid grid-cols-2 border-t border-slate-200"><form method="dialog" className="border-r border-slate-200"><button className="min-h-14 w-full font-semibold text-slate-600 hover:bg-slate-50">Cancel</button></form><SignOutForm action={signOutAction} onSubmit={() => window.sessionStorage.removeItem(desktopSidebarStorageKey)} className="min-h-14 w-full font-semibold text-blue-600 hover:bg-blue-50" /></div>
    </dialog>
  </div>
}
