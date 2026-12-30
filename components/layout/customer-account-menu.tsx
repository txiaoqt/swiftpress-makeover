'use client'

import Link from '@/web/link'
import { useEffect, useRef, useState } from 'react'

import { signOutRegisteredCustomerAction } from '../../lib/auth/customer-sign-out'
import { SignOutForm } from './sign-out-form'

type CustomerAccountMenuProps = {
  shopName: string
  active: boolean
  signOutOnly?: boolean
  activeSubmissionId?: string
}

export function CustomerAccountMenu({
  shopName,
  active,
  signOutOnly,
  activeSubmissionId,
}: CustomerAccountMenuProps) {
  const [menuOpen, setMenuOpen] = useState(false)
  const [confirmationOpen, setConfirmationOpen] = useState(false)
  const menuContainerRef = useRef<HTMLDivElement>(null)
  const triggerRef = useRef<HTMLButtonElement>(null)
  const dialogRef = useRef<HTMLDivElement>(null)
  const cancelRef = useRef<HTMLButtonElement>(null)

  useEffect(() => {
    if (!menuOpen) return

    function handlePointerDown(event: PointerEvent) {
      if (!menuContainerRef.current?.contains(event.target as Node)) {
        setMenuOpen(false)
      }
    }

    function handleKeyDown(event: KeyboardEvent) {
      if (event.key === 'Escape') {
        setMenuOpen(false)
        triggerRef.current?.focus()
      }
    }

    document.addEventListener('pointerdown', handlePointerDown)
    document.addEventListener('keydown', handleKeyDown)

    return () => {
      document.removeEventListener('pointerdown', handlePointerDown)
      document.removeEventListener('keydown', handleKeyDown)
    }
  }, [menuOpen])

  useEffect(() => {
    if (!confirmationOpen) return

    cancelRef.current?.focus()

    function handleKeyDown(event: KeyboardEvent) {
      if (event.key === 'Escape') {
        event.preventDefault()
        setConfirmationOpen(false)
        triggerRef.current?.focus()
        return
      }

      if (event.key !== 'Tab') return

      const focusableElements = dialogRef.current?.querySelectorAll<HTMLElement>(
        'button:not([disabled])',
      )

      if (!focusableElements?.length) return

      const firstElement = focusableElements[0]
      const lastElement = focusableElements[focusableElements.length - 1]

      if (event.shiftKey && document.activeElement === firstElement) {
        event.preventDefault()
        lastElement.focus()
      } else if (!event.shiftKey && document.activeElement === lastElement) {
        event.preventDefault()
        firstElement.focus()
      }
    }

    document.addEventListener('keydown', handleKeyDown)

    return () => document.removeEventListener('keydown', handleKeyDown)
  }, [confirmationOpen])

  function closeConfirmation() {
    setConfirmationOpen(false)
    triggerRef.current?.focus()
  }

  return (
    <>
      {signOutOnly ? (
        <button ref={triggerRef} type="button" onClick={() => setConfirmationOpen(true)}
          className="mt-4 min-h-11 w-full rounded-lg border border-red-200 bg-white font-semibold text-red-700 sm:hidden">
          Sign out
        </button>
      ) : (
      <div ref={menuContainerRef} className="customer-workspace-account sm:relative">
        <button
          ref={triggerRef}
          type="button"
          aria-haspopup="menu"
          aria-expanded={menuOpen}
          data-active={active}
          aria-controls="customer-account-menu"
          onClick={() => setMenuOpen((open) => !open)}
          className={`inline-flex min-h-10 items-center justify-center gap-2 rounded-md px-3 py-2 text-sm font-semibold text-white outline-none transition-colors hover:bg-white/15 focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-[#123f5b] ${active ? 'bg-white/10' : ''}`}
        >
          <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4" fill="none" stroke="currentColor" strokeWidth="1.8"><circle cx="12" cy="8" r="4"/><path d="M4.5 21a7.5 7.5 0 0 1 15 0"/></svg>
          Account
          <svg aria-hidden="true" viewBox="0 0 20 20" className={`customer-account-chevron size-3.5 transition-transform ${menuOpen ? 'rotate-180' : ''}`} fill="currentColor"><path fillRule="evenodd" d="M5.22 7.22a.75.75 0 0 1 1.06 0L10 10.94l3.72-3.72a.75.75 0 1 1 1.06 1.06l-4.25 4.25a.75.75 0 0 1-1.06 0L5.22 8.28a.75.75 0 0 1 0-1.06Z" clipRule="evenodd"/></svg>
        </button>

        <Link href="/account" aria-current={active ? 'page' : undefined} className="flex h-full flex-col items-center justify-center gap-1 text-xs sm:hidden">
          <svg aria-hidden="true" viewBox="0 0 24 24" className="size-[22px]" fill="none" stroke="currentColor" strokeWidth="1.8"><circle cx="12" cy="8" r="4"/><path d="M4.5 21a7.5 7.5 0 0 1 15 0"/></svg>
          Account
        </Link>
        {menuOpen ? (
          <div
            id="customer-account-menu"
            role="menu"
            className="absolute right-5 z-50 mt-2 w-52 sm:right-0 max-w-[calc(100vw-2.5rem)] overflow-hidden rounded-lg border border-slate-200 bg-white p-1.5 text-slate-900 shadow-lg"
          >
            <Link prefetch={false}
              href="/account"
              role="menuitem"
              onClick={() => setMenuOpen(false)}
              className="flex min-h-10 items-center gap-2.5 rounded-md px-3 py-2 text-sm font-semibold outline-none transition-colors hover:bg-blue-50 focus-visible:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-600"
            >
              <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4 text-blue-800" fill="none" stroke="currentColor" strokeWidth="1.8"><circle cx="12" cy="8" r="4"/><path d="M4.5 21a7.5 7.5 0 0 1 15 0"/></svg>
              Account Settings
            </Link>
            <div className="my-1 border-t border-slate-200" />
            <button
              type="button"
              role="menuitem"
              onClick={() => {
                setMenuOpen(false)
                setConfirmationOpen(true)
              }}
              className="flex min-h-10 w-full items-center gap-2.5 rounded-md px-3 py-2 text-left text-sm font-semibold text-red-700 outline-none transition-colors hover:bg-red-50 focus-visible:bg-red-50 focus-visible:ring-2 focus-visible:ring-red-600"
            >
              <svg aria-hidden="true" viewBox="0 0 24 24" className="size-4" fill="none" stroke="currentColor" strokeWidth="1.8"><path d="M10 5H5v14h5"/><path d="M14 8l4 4-4 4m4-4H9"/></svg>
              Log Out
            </button>
          </div>
        ) : null}
      </div>
      )}

      {confirmationOpen ? (
        <div
          className="fixed inset-0 z-[100] grid place-items-center bg-slate-950/50 px-5 py-8"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) closeConfirmation()
          }}
        >
          <div
            ref={dialogRef}
            role="dialog"
            aria-modal="true"
            aria-labelledby="logout-confirmation-title"
            className="w-full max-w-sm rounded-lg border border-slate-200 bg-white p-5 text-slate-950 shadow-xl sm:p-6"
          >
            <h2 id="logout-confirmation-title" className="text-xl font-bold tracking-tight text-[#1f306f]">
              Are you sure you want to log out?
            </h2>
            <p className="mt-2 text-sm leading-6 text-slate-600">
              You will need to sign in again to access your {shopName} account.
            </p>

            <div className="mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">
              <button
                ref={cancelRef}
                type="button"
                onClick={closeConfirmation}
                className="inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-800 outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
              >
                Cancel
              </button>
              <SignOutForm action={signOutRegisteredCustomerAction} activeSubmissionId={activeSubmissionId}
                className="inline-flex min-h-11 w-full items-center justify-center rounded-lg bg-red-700 px-4 py-2 text-sm font-semibold text-white outline-none transition-colors hover:bg-red-800 focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2 sm:w-auto" />
            </div>
          </div>
        </div>
      ) : null}
    </>
  )
}
