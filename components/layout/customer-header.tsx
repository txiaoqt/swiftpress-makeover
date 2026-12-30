'use client'

import { LinkProgress } from '@/components/layout/link-progress'
import Image from '@/web/image'
import { NotificationBell } from '../notifications/notification-list'
import type { NotificationSnapshot } from '../../lib/notifications/types'
import Link from '@/web/link'
import { usePathname } from '@/web/nav'
import { signOutRegisteredCustomerAction } from '../../lib/auth/customer-sign-out'
import { CustomerAccountMenu } from './customer-account-menu'
import { SignOutForm } from './sign-out-form'

export type CustomerHeaderProps = {
  shopName: string
  notifications?: NotificationSnapshot
  notificationProfileId?: string
  showBranchLink?: boolean
  variant?: 'default' | 'dashboard' | 'order'
  activeItem?: 'home' | 'account'
  activeSubmissionId?: string
}

type ActiveNavigationItem = 'upload' | 'home' | 'orders' | 'account'

function getActiveNavigationItem(pathname: string): ActiveNavigationItem | undefined {
  if (pathname === '/dashboard') return 'home'
  if (pathname === '/order' || pathname.startsWith('/order/')) return 'upload'
  if (pathname === '/orders' || pathname.startsWith('/orders/')) return 'orders'
  if (pathname === '/account' || pathname.startsWith('/account/')) return 'account'

  return undefined
}

export function CustomerHeader({
  shopName,
  notifications,
  notificationProfileId,
  showBranchLink = true,
  variant = 'default',
  activeItem,
  activeSubmissionId,
}: CustomerHeaderProps) {
  const pathname = usePathname()
  const routeActiveItem = getActiveNavigationItem(pathname)
  const resolvedActiveItem = routeActiveItem ?? activeItem

  if (variant === 'order') {
    return (
      <header className="sticky top-0 z-40 border-b border-white/10 bg-[#123f5b]/95 text-white backdrop-blur-sm">
        <div className="mx-auto flex w-full max-w-7xl items-center px-4 py-2 sm:px-8 sm:py-3 lg:px-10">
          <div aria-label={shopName} className="flex w-fit items-center gap-2">
            <span className="grid size-9 place-items-center sm:size-10 rounded-md bg-white p-0.5">
              <Image
                src="/branding/swiftpress-logo.png"
                alt=""
                width={32}
                height={32}
                priority
              />
            </span>
            <span className="min-w-0 break-words text-lg sm:text-xl font-bold tracking-tight text-white">
              {shopName}
            </span>
          </div>
        </div>
      </header>
    )
  }

  if (variant === 'dashboard') {
    return (
      <header className="customer-workspace-header sticky top-0 z-40 border-b border-white/10 bg-[#123f5b]/95 text-white backdrop-blur-sm">
        <div className="px-5 sm:px-8">
          <div className="customer-workspace-toolbar mx-auto flex w-full max-w-7xl flex-col gap-3 py-3 sm:flex-row sm:items-center sm:justify-between">
            <Link prefetch={false}
              href="/dashboard"
              aria-label={`${shopName} home`}
              className="flex w-fit items-center gap-2 rounded-md outline-none focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b]"
            >
              <span className="grid size-10 place-items-center rounded-md bg-white p-0.5">
                <Image
                  src="/branding/swiftpress-logo.png"
                  alt=""
                  width={32}
                  height={32}
                  priority
                />
              </span>
              <span className="min-w-0 break-words text-xl font-bold tracking-tight text-white">
                {shopName}
              </span>
            <LinkProgress /></Link>

            <nav
              aria-label="Customer navigation"
              className="customer-workspace-nav flex w-full flex-wrap items-center gap-1 sm:w-auto sm:justify-end"
            >
              <Link prefetch={false}
                href="/order/new"
                aria-current={resolvedActiveItem === 'upload' ? 'page' : undefined}
                className={`inline-flex min-h-10 items-center justify-center gap-2 rounded-md px-3 py-2 text-sm font-semibold text-white outline-none transition-colors hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b] ${resolvedActiveItem === 'upload' ? 'bg-white/10' : ''}`}
              >
                <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M12 16V4m0 0L7.5 8.5M12 4l4.5 4.5"/><path d="M5 13v5a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-5"/></svg>
                Upload
              <LinkProgress /></Link>
              <Link prefetch={false}
                href="/dashboard"
                aria-current={resolvedActiveItem === 'home' ? 'page' : undefined}
                className={`inline-flex min-h-10 items-center justify-center gap-2 rounded-md px-3 py-2 text-sm font-semibold text-white outline-none transition-colors hover:bg-white/15 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b] ${resolvedActiveItem === 'home' ? 'bg-white/10' : ''}`}
              >
                <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="m4 10 8-6 8 6"/><path d="M6 9.5V20h12V9.5M9.5 20v-6h5v6"/></svg>
                Home
              <LinkProgress /></Link>
              <Link prefetch={false}
                href="/orders"
                aria-current={resolvedActiveItem === 'orders' ? 'page' : undefined}
                className={`inline-flex min-h-10 items-center justify-center gap-2 rounded-md px-3 py-2 text-sm font-semibold text-white outline-none transition-colors hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b] ${resolvedActiveItem === 'orders' ? 'bg-white/10' : ''}`}
              >
                <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M5 6h16l-2 8H7L5 3H2"/><circle cx="9" cy="19" r="1.5"/><circle cx="18" cy="19" r="1.5"/></svg>
                Orders
              <LinkProgress /></Link>
              {notificationProfileId && notifications ? <div className="customer-workspace-bell" key={notificationProfileId}><NotificationBell profileId={notificationProfileId} initial={notifications} /></div> : null}
              <CustomerAccountMenu shopName={shopName}
                active={resolvedActiveItem === 'account'}
                activeSubmissionId={activeSubmissionId}
              />
            </nav>
          </div>
        </div>
      </header>
    )
  }

  return (
    <header className="customer-simple-header border-b border-slate-200 bg-white">
      <div className="mx-auto flex w-full max-w-7xl flex-col gap-3 px-5 py-3.5 sm:flex-row sm:items-center sm:justify-between sm:px-8 lg:px-10">
        <Link prefetch={false}
          href="/dashboard"
          aria-label={`${shopName} home`}
          className="flex w-fit items-center gap-2 rounded-md outline-none focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
        >
          <Image
            src="/branding/swiftpress-logo.png"
            alt=""
            width={40}
            height={40}
            priority
          />
          <span className="min-w-0 break-words text-xl font-bold tracking-tight text-[#123f5a]">
            {shopName}
          </span>
        <LinkProgress /></Link>

        <nav
          aria-label="Customer navigation"
          className="flex w-full flex-wrap items-center gap-2 sm:w-auto sm:justify-end"
        >
          {showBranchLink ? (
            <Link prefetch={false}
              href="/branch-selection"
              className="inline-flex min-h-10 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-800 outline-none transition-colors hover:border-blue-300 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
            >
              Change branch
            <LinkProgress /></Link>
          ) : null}

          {notificationProfileId && notifications ? <NotificationBell key={notificationProfileId} profileId={notificationProfileId} initial={notifications} /> : null}
          <SignOutForm action={signOutRegisteredCustomerAction} activeSubmissionId={activeSubmissionId} label="Sign out"
            className="inline-flex min-h-10 items-center justify-center rounded-lg bg-blue-950 px-4 py-2 text-sm font-semibold text-white outline-none transition-colors hover:bg-blue-900 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2" />
        </nav>
      </div>
    </header>
  )
}
