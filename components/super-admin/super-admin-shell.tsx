'use client'
import { SidebarLinkIcon } from '../layout/sidebar-link-icon'
import { SignOutForm } from '../layout/sign-out-form'
import type { SignOutResult } from '../../lib/auth/sign-out-result'

import { NotificationBadge, NotificationList } from '../notifications/notification-list'
import type { StaffNotificationRefresh } from '../../lib/notifications/staff-refresh'
import { useStaffNotificationRefresh } from '../../lib/notifications/use-staff-notification-refresh'

import Image from '@/web/image'
import Link from '@/web/link'
import { usePathname } from '@/web/nav'
import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react'

type IconName = 'dashboard' | 'branches' | 'staff' | 'configuration' | 'inventory' | 'reports' | 'menu' | 'close' | 'logout' | 'bell' | 'collapse' | 'expand' | 'account' | 'chevron'

function Icon({ name }: { name: IconName }) {
  const paths: Record<IconName, React.ReactNode> = {
    dashboard: <><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/></>,
    branches: <><path d="M3 21h18M5 21V8l7-5 7 5v13M9 21v-6h6v6"/><path d="M9 10h.01M15 10h.01"/></>,
    staff: <><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/></>,
    configuration: <><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .34 1.88l.06.06-2.83 2.83-.06-.06a1.7 1.7 0 0 0-1.88-.34 1.7 1.7 0 0 0-1.03 1.56V21h-4v-.09A1.7 1.7 0 0 0 8.94 19.4a1.7 1.7 0 0 0-1.88.34l-.06.06-2.83-2.83.06-.06A1.7 1.7 0 0 0 4.57 15 1.7 1.7 0 0 0 3 14H3v-4h.09A1.7 1.7 0 0 0 4.6 8.94a1.7 1.7 0 0 0-.34-1.88L4.2 7l2.83-2.83.06.06A1.7 1.7 0 0 0 9 4.57 1.7 1.7 0 0 0 10 3V3h4v.09A1.7 1.7 0 0 0 15.06 4.6a1.7 1.7 0 0 0 1.88-.34L17 4.2 19.83 7l-.06.06A1.7 1.7 0 0 0 19.43 9 1.7 1.7 0 0 0 21 10h.09v4H21a1.7 1.7 0 0 0-1.6 1Z"/></>,
    inventory: <><path d="m4 7 8-4 8 4-8 4-8-4Z"/><path d="M4 7v10l8 4 8-4V7M12 11v10"/></>,
    reports: <><path d="M4 19V9M10 19V5M16 19v-7M22 19V3"/><path d="M2 21h22"/></>,
    menu: <path d="M4 7h16M4 12h16M4 17h16"/>,
    close: <path d="m6 6 12 12M18 6 6 18"/>,
    logout: <><path d="M10 17l5-5-5-5M15 12H3"/><path d="M14 3h5a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-5"/></>,
    bell: <><path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9"/><path d="M10 21h4"/></>,
    collapse: <><path d="m14 17-5-5 5-5"/><path d="M19 4v16"/></>,
    expand: <><path d="m10 7 5 5-5 5"/><path d="M5 4v16"/></>,
    account: <><circle cx="12" cy="8" r="4"/><path d="M4.5 21a7.5 7.5 0 0 1 15 0"/></>,
    chevron: <path d="m8 10 4 4 4-4"/>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-[1.8]" strokeLinecap="round" strokeLinejoin="round">{paths[name]}</svg>
}

const navigation = [
  { section: 'Main', links: [
    { href: '/super-admin', label: 'Dashboard', icon: 'dashboard' as const },
  ] },
  { section: 'Management', links: [
    { href: '/super-admin/branches', label: 'Branch Management', icon: 'branches' as const },
    { href: '/super-admin/staff', label: 'Staff Management', icon: 'staff' as const },
    { href: '/super-admin/configuration', label: 'Global Configuration', icon: 'configuration' as const },
    { href: '/super-admin/inventory', label: 'Inventory Administration', icon: 'inventory' as const },
  ] },
  { section: 'Reports', links: [
    { href: '/super-admin/transactions', label: 'Transactions', icon: 'reports' as const },
    { href: '/super-admin/reports', label: 'Reporting & Export', icon: 'reports' as const },
  ] },
]

const configurationNavigation = [
  { id: 'general', group: 'General', links: [
    { id: 'shop', label: 'Shop Settings' },
    { id: 'services', label: 'Service Availability' },
  ] },
  { id: 'printing', group: 'Printing', links: [
    { id: 'pricing', label: 'Standard Pricing' },
    { id: 'book', label: 'Book Binding Rules' },
    { id: 'photo', label: 'Photo Print' },
    { id: 'finishing', label: 'Finishing' },
    { id: 'ink-configuration', label: 'Ink Configuration' },
    { id: 'inventory-units', label: 'Inventory Units' },
  ] },
  { id: 'tarpaulin', group: 'Tarpaulin', links: [
    { id: 'tarpaulin-settings', label: 'Tarpaulin Settings' },
    { id: 'tarpaulin-sizes', label: 'Tarpaulin Sizes' },
    { id: 'tarpaulin-materials', label: 'Tarpaulin Materials' },
    { id: 'tarpaulin-rates', label: 'Tarpaulin Rates' },
    { id: 'tarpaulin-addons', label: 'Tarpaulin Add-ons' },
    { id: 'etc', label: 'ETC Baselines' },
    { id: 'provisional', label: 'Provisional Review' },
  ] },
]

const configurationSectionIds = configurationNavigation.flatMap((group) => group.links.map((link) => link.id))

const desktopSidebarStorageKey = 'swiftpress-super-admin-sidebar-collapsed'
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
  return displayName.trim().split(/\s+/).slice(0, 2).map((part) => part[0]?.toUpperCase()).join('') || 'SA'
}

function Brand({ shopName, compact = false, close }: { shopName: string; compact?: boolean; close?: () => void }) {
  return <Link prefetch={false} href="/super-admin" aria-label={`${shopName} Super Admin Dashboard`} className="flex items-center gap-3 rounded-lg outline-none focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2" onClick={close}>
    <Image src="/branding/swiftpress-logo.png" alt="" width={40} height={40} priority />
    {compact ? null : <span className="min-w-0 break-words text-xl font-extrabold tracking-tight text-[#17365d]">{shopName}</span>}
  </Link>
}

function Sidebar({ shopName, close, openLogout, collapsed = false, toggleCollapsed }: { shopName: string; close?: () => void; openLogout: () => void; collapsed?: boolean; toggleCollapsed?: () => void }) {
  const pathname = usePathname()
  const [activeConfigurationSection, setActiveConfigurationSection] = useState('shop')

  useEffect(() => {
    if (pathname !== '/super-admin/configuration') return
    const validSections = new Set(configurationSectionIds)
    const updateActiveSectionFromHash = () => {
      const section = window.location.hash.slice(1)
      setActiveConfigurationSection(validSections.has(section) ? section : 'shop')
    }
    updateActiveSectionFromHash()

    const visibleSections = new Map<string, IntersectionObserverEntry>()
    const observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) visibleSections.set(entry.target.id, entry)
        else visibleSections.delete(entry.target.id)
      })
      const activeSection = [...visibleSections.values()]
        .sort((left, right) => Math.abs(left.boundingClientRect.top - 88) - Math.abs(right.boundingClientRect.top - 88))[0]
        ?.target.id
      if (!activeSection) return
      setActiveConfigurationSection(activeSection)
      if (window.location.hash !== `#${activeSection}`) {
        window.history.replaceState(window.history.state, '', `${window.location.pathname}${window.location.search}#${activeSection}`)
      }
    }, { root: null, rootMargin: '-88px 0px -65% 0px', threshold: [0, 0.01] })

    configurationSectionIds.forEach((id) => {
      const section = document.getElementById(id)
      if (section) observer.observe(section)
    })
    window.addEventListener('hashchange', updateActiveSectionFromHash)
    return () => {
      observer.disconnect()
      window.removeEventListener('hashchange', updateActiveSectionFromHash)
    }
  }, [pathname])

  return <div className="flex h-full flex-col bg-white">
    <div className={`flex h-[4.5rem] items-center justify-between border-b border-slate-200 ${collapsed ? 'px-2' : 'px-5'}`}><Brand shopName={shopName} compact={collapsed} close={close} />{close ? <button type="button" onClick={close} aria-label="Close navigation" className="grid size-11 place-items-center rounded-lg text-slate-600 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><Icon name="close" /></button> : toggleCollapsed ? <button type="button" onClick={toggleCollapsed} aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'} aria-expanded={!collapsed} title={collapsed ? 'Expand sidebar' : 'Collapse sidebar'} className="grid size-10 shrink-0 place-items-center rounded-lg text-slate-500 outline-none hover:bg-slate-100 hover:text-[#123f5b] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><Icon name={collapsed ? 'expand' : 'collapse'} /></button> : null}</div>
    <nav aria-label="Super Admin navigation" className={`flex-1 overflow-y-auto py-5 ${collapsed ? 'px-2' : 'px-4'}`}>
      {navigation.map((group) => <section key={group.section} className={collapsed ? 'mb-4' : 'mb-7'}>{collapsed ? null : <h2 className="px-3 text-xs font-bold uppercase tracking-[0.13em] text-slate-400">{group.section}</h2>}<ul className={`${collapsed ? '' : 'mt-2'} space-y-1`}>{group.links.map((item) => {
        const active = item.href === '/super-admin' ? pathname === item.href : pathname === item.href || pathname.startsWith(`${item.href}/`)
        const configurationItem = item.href === '/super-admin/configuration'
        const showConfigurationNavigation = configurationItem && active && !collapsed
        const mainItemClass = `flex min-h-11 w-full items-center rounded-[10px] py-2.5 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 ${collapsed ? 'justify-center px-2' : 'gap-3 px-3'} ${active ? 'bg-[#dff3f0] text-[#123f5b]' : 'text-slate-700 hover:bg-slate-100 hover:text-[#123f5b]'}`
        return <li key={item.href}><Link prefetch={false} href={item.href} onClick={close} aria-current={active ? 'page' : undefined} aria-label={collapsed ? item.label : undefined} title={collapsed ? item.label : undefined} className={mainItemClass}><SidebarLinkIcon><Icon name={item.icon} /></SidebarLinkIcon>{collapsed ? null : <span>{item.label}</span>}</Link>
          {showConfigurationNavigation ? <div className="ml-5 mt-2 border-l border-slate-200 pl-3">
            {configurationNavigation.map((configurationGroup) => <section key={configurationGroup.group} className="mb-1 last:mb-1">
              <h3 className="px-2 py-1.5 text-[0.65rem] font-bold uppercase tracking-[0.13em] text-slate-400">{configurationGroup.group}</h3>
              <ul className="mt-1 space-y-0.5">{configurationGroup.links.map((configurationLink) => {
                const sectionActive = activeConfigurationSection === configurationLink.id
                return <li key={configurationLink.id}><Link prefetch={false} href={`/super-admin/configuration#${configurationLink.id}`} onClick={() => { setActiveConfigurationSection(configurationLink.id); close?.() }} aria-current={sectionActive ? 'location' : undefined} className={`block border-l-2 py-1.5 pl-3 pr-2 text-xs font-semibold leading-5 outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${sectionActive ? 'border-teal-600 bg-[#dff3f0] text-[#123f5b]' : 'border-transparent text-slate-600 hover:bg-slate-100 hover:text-[#123f5b]'}`}>{configurationLink.label}</Link></li>
              })}</ul>
            </section>)}
          </div> : null}
        </li>
      })}</ul></section>)}
    </nav>
    <div className={`border-t border-slate-200 ${collapsed ? 'p-2' : 'p-4'}`}><button type="button" onClick={openLogout} aria-label={collapsed ? 'Log out' : undefined} title={collapsed ? 'Log out' : undefined} className={`flex min-h-11 w-full items-center rounded-[10px] text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-red-50 hover:text-red-700 focus-visible:ring-2 focus-visible:ring-red-700 focus-visible:ring-offset-2 ${collapsed ? 'justify-center px-2' : 'gap-3 px-3'}`}><Icon name="logout" />{collapsed ? null : <span>Log out</span>}</button></div>
  </div>
}

export function SuperAdminShell({ shopName, displayName, signOutAction, children, notifications }: {
  shopName: string; notifications: StaffNotificationRefresh; displayName: string; signOutAction: (form: FormData) => Promise<SignOutResult>; children: React.ReactNode
}) {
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
    setAccountMenuOpen(false)
    if (notificationsOpen) closeNotifications()
    else { setNotificationsOpen(true); staffNotifications.open() }
  }
  const [accountMenuOpen, setAccountMenuOpen] = useState(false)
  const dialogRef = useRef<HTMLDialogElement>(null)
  const notificationButtonRef = useRef<HTMLDivElement>(null)
  const notificationPanelRef = useRef<HTMLElement>(null)
  const accountMenuRef = useRef<HTMLDivElement>(null)
  const accountTriggerRef = useRef<HTMLButtonElement>(null)
  const openLogout = () => {
    setAccountMenuOpen(false)
    dialogRef.current?.showModal()
  }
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

  useEffect(() => {
    if (!accountMenuOpen) return
    const closeOnOutsideClick = (event: PointerEvent) => {
      if (!accountMenuRef.current?.contains(event.target as Node)) setAccountMenuOpen(false)
    }
    const closeOnEscape = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return
      setAccountMenuOpen(false)
      accountTriggerRef.current?.focus()
    }
    document.addEventListener('pointerdown', closeOnOutsideClick)
    document.addEventListener('keydown', closeOnEscape)
    return () => {
      document.removeEventListener('pointerdown', closeOnOutsideClick)
      document.removeEventListener('keydown', closeOnEscape)
    }
  }, [accountMenuOpen])

  return <div className={`admin-workspace min-h-screen bg-[#f7f9fc] transition-[padding] duration-200 motion-reduce:transition-none ${desktopCollapsed ? 'lg:pl-24' : 'lg:pl-72'}`}>
    <aside className={`fixed inset-y-0 left-0 z-30 hidden border-r border-slate-200 transition-[width] duration-200 motion-reduce:transition-none lg:block ${desktopCollapsed ? 'w-24' : 'w-72'}`}><Sidebar shopName={shopName} openLogout={openLogout} collapsed={desktopCollapsed} toggleCollapsed={toggleDesktopSidebar} /></aside>
    {mobileOpen ? <div className="admin-drawer fixed inset-0 z-40 lg:hidden"><button type="button" aria-label="Close navigation overlay" className="absolute inset-0 bg-slate-950/45" onClick={() => setMobileOpen(false)} /><aside className="relative h-full w-[min(20rem,88vw)] border-r border-slate-200 shadow-2xl"><Sidebar shopName={shopName} close={() => setMobileOpen(false)} openLogout={openLogout} /></aside></div> : null}
    <header className="sticky top-0 z-20 flex min-h-[4.5rem] items-center gap-3 border-b border-white/10 bg-[#103955]/[0.94] px-4 text-white shadow-sm backdrop-blur-sm supports-[backdrop-filter]:bg-[#103955]/[0.92] sm:gap-4 sm:px-6 lg:px-8">
      <button type="button" onClick={() => setMobileOpen(true)} aria-label="Open navigation" aria-expanded={mobileOpen} className="grid size-11 shrink-0 place-items-center rounded-lg outline-none hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#103955] lg:hidden"><Icon name="menu" /></button>
      <span className="truncate text-sm font-bold sm:hidden">Super Admin</span>
      <div className="ml-auto flex shrink-0 items-center gap-2">
        <div ref={notificationButtonRef} className="relative"><button type="button" onClick={toggleNotifications} aria-label="Notifications" aria-expanded={notificationsOpen} aria-controls="super-admin-notifications" className="relative grid size-11 shrink-0 place-items-center rounded-lg text-blue-100 outline-none transition hover:bg-white/10 hover:text-white focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#103955]"><Icon name="bell" /><NotificationBadge count={staffNotifications.snapshot.unreadCount} /></button></div>
        <span aria-hidden="true" className="h-7 w-px bg-white/20"/>
        <div ref={accountMenuRef} className="relative">
          <button ref={accountTriggerRef} type="button" title={displayName} aria-haspopup="menu" aria-expanded={accountMenuOpen} aria-controls="super-admin-account-menu" onClick={() => { closeNotifications(); setAccountMenuOpen((open) => !open) }} className={`flex min-h-11 min-w-0 items-center gap-2 rounded-lg px-1.5 outline-none transition-colors hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#103955] ${accountMenuOpen ? 'bg-white/10' : ''}`}><span aria-hidden="true" className="grid size-9 shrink-0 place-items-center rounded-full bg-[#dff3f0] text-xs font-extrabold text-[#123f5b]">{initials(displayName)}</span><span className="hidden min-w-0 sm:block"><span className="block max-w-48 truncate text-sm font-semibold">{displayName}</span><span className="block text-xs text-blue-100">Super Admin</span></span><span className={`shrink-0 transition-transform ${accountMenuOpen ? 'rotate-180' : ''}`}><Icon name="chevron" /></span></button>
          {accountMenuOpen ? <div id="super-admin-account-menu" role="menu" className="absolute right-0 z-50 mt-2 w-52 max-w-[calc(100vw-2rem)] overflow-hidden rounded-lg border border-slate-200 bg-white p-1.5 text-slate-900 shadow-lg">
            <Link prefetch={false} href="/super-admin/account" role="menuitem" aria-current={pathname === '/super-admin/account' ? 'page' : undefined} onClick={() => setAccountMenuOpen(false)} className="flex min-h-10 items-center gap-2.5 rounded-md px-3 py-2 text-sm font-semibold outline-none transition-colors hover:bg-blue-50 focus-visible:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-600"><span className="text-blue-800"><Icon name="account" /></span><span>Account Settings</span></Link>
            <div className="my-1 border-t border-slate-200" />
            <button type="button" role="menuitem" onClick={openLogout} className="flex min-h-10 w-full items-center gap-2.5 rounded-md px-3 py-2 text-left text-sm font-semibold text-red-700 outline-none transition-colors hover:bg-red-50 focus-visible:bg-red-50 focus-visible:ring-2 focus-visible:ring-red-600"><Icon name="logout" /><span>Log out</span></button>
          </div> : null}
        </div>
      </div>
    </header>
    {notificationsOpen ? <><div aria-hidden="true" className="pointer-events-none fixed inset-0 z-40 bg-slate-950/15 backdrop-blur-[1px]"/><section ref={notificationPanelRef} id="super-admin-notifications" aria-labelledby="super-admin-notifications-title" aria-busy={staffNotifications.loading} className="mobile-notification-panel fixed right-4 top-[4.75rem] z-50 w-[min(22rem,calc(100vw-2rem))] rounded-xl border border-slate-200 bg-white p-5 text-slate-800 shadow-2xl sm:right-40">
      <div className="flex items-center justify-between gap-3"><h2 id="super-admin-notifications-title" className="text-base font-extrabold text-[#19285f]">Notifications</h2><button type="button" onClick={closeNotifications} aria-label="Close notifications" className="grid size-8 shrink-0 place-items-center rounded-lg text-slate-500 outline-none transition-colors hover:bg-slate-100 hover:text-[#19285f] focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2"><Icon name="close" /></button></div>
      <NotificationList snapshot={staffNotifications.snapshot} role="super_admin" compact onNavigate={closeNotifications} onMarkedAll={staffNotifications.invalidate} />
    </section></> : null}
    <div className="admin-content">{children}</div>
    <dialog ref={dialogRef} aria-labelledby="super-admin-logout-title" className="m-auto w-[min(22rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60">
      <div className="p-6 text-center"><h2 id="super-admin-logout-title" className="text-lg font-bold text-slate-950">Are you sure you want to log out?</h2></div><div className="grid grid-cols-2 border-t border-slate-200"><form method="dialog" className="border-r border-slate-200"><button className="min-h-14 w-full font-semibold text-slate-600 hover:bg-slate-50">Cancel</button></form><SignOutForm action={signOutAction} onSubmit={() => window.sessionStorage.removeItem(desktopSidebarStorageKey)} className="min-h-14 w-full font-semibold text-blue-600 hover:bg-blue-50" /></div>
    </dialog>
  </div>
}
