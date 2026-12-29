
'use client'

import { formatOrderDate } from '../../lib/presentation/order-date'

import Link from '@/web/link'
import { useEffect, useRef, useState, useTransition } from 'react'

import {
  createManualDraftAction,
  readManualDraftWorkspaceAction,
} from '../../app/staff/orders/create-manual/actions'
import { closeManualDraftAction } from '../../app/staff/orders/create-manual/operational-actions'
import type {
  ManualDraft,
  ManualDraftWorkspace,
  ManualService,
} from '../../lib/staff/manual-drafts'

const choices: { code: ManualService; label: string }[] = [
  { code: 'bw_print', label: 'B&W Print' },
  { code: 'colored_print', label: 'Colored Print' },
  { code: 'book_binding', label: 'Book Binding' },
  { code: 'photo_print', label: 'Photo Print' },
]

const uuid =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export function ManualDraftEntry({
  available,
  drafts,
  nextCursor,
  branchId,
}: ManualDraftWorkspace & { branchId: string }) {

  const [service, setService] = useState<ManualService>('bw_print')
  const [message, setMessage] = useState('')
  const [pending, startTransition] = useTransition()

  const creating = useRef(false)
  const refreshing = useRef(false)
  const refreshSequence = useRef(0)
  const refreshActiveDrafts = useRef<(force?: boolean) => Promise<boolean>>(
    async () => false
  )
  const discardDialog = useRef<HTMLDialogElement | null>(null)
  const discarding = useRef(false)

  const [dialogRestoreVersion, setDialogRestoreVersion] = useState(0)
  const [listRead, setListRead] = useState({
    source: drafts,
    cursor: nextCursor,
    value: { available, drafts, nextCursor },
  })

  const [syncError, setSyncError] = useState('')
  const [selectedDraft, setSelectedDraft] = useState<ManualDraft | null>(null)
  const [discardError, setDiscardError] = useState('')
  const [discardPending, setDiscardPending] = useState(false)

  const list =
    listRead.source === drafts && listRead.cursor === nextCursor
      ? listRead.value
      : { available, drafts, nextCursor }
  const current = list

  useEffect(() => {
    let disposed = false
    let lastStarted = 0

    const route = window.location.pathname + window.location.search

    async function refreshList(force = false): Promise<boolean> {
      if (
        disposed ||
        !available ||
        creating.current ||
        (!force && refreshing.current) ||
        document.visibilityState !== 'visible' ||
        window.location.pathname !== '/staff/orders/create-manual' ||
        window.location.pathname + window.location.search !== route ||
        (!force && Date.now() - lastStarted < 1000)
      ) {
        return false
      }

      refreshing.current = true
      lastStarted = Date.now()
      const requestSequence = ++refreshSequence.current

      const query = new URLSearchParams(window.location.search)

      try {
        const result = await readManualDraftWorkspaceAction(
          query.get('before_at'),
          query.get('before_id')
        )

        if (
          disposed ||
          requestSequence !== refreshSequence.current ||
          creating.current ||
          window.location.pathname + window.location.search !== route
        ) {
          return false
        }

        if (result.ok) {
          setListRead({
            source: drafts,
            cursor: nextCursor,
            value: result.workspace,
          })
          setSyncError('')
          return true
        } else {
          setSyncError(result.message)
          return false
        }
      } catch {
        if (
          !disposed &&
          requestSequence === refreshSequence.current &&
          !creating.current &&
          window.location.pathname + window.location.search === route
        ) {
          setSyncError(
            'The draft list could not be updated. Your saved drafts have been kept.'
          )
        }
        return false
      } finally {
        if (requestSequence === refreshSequence.current) {
          refreshing.current = false
        }
      }
    }

    refreshActiveDrafts.current = refreshList

    // Preserve the existing entry/return reconciliation.
    // Initial server render already contains the list. Do not issue background Server Actions that can restore an obsolete router tree.

    return () => {
      disposed = true
      refreshSequence.current += 1
      refreshing.current = false
      refreshActiveDrafts.current = async () => false
    }
  }, [available, branchId, drafts, nextCursor])

  useEffect(() => {
    const dialog = discardDialog.current

    if (!dialog) return

    if (selectedDraft && !dialog.open) {
      dialog.showModal()
    } else if (!selectedDraft && dialog.open && !discarding.current) {
      dialog.close()
    }
  }, [dialogRestoreVersion, selectedDraft])

  function openDiscardDialog(draft: ManualDraft) {
    if (discarding.current || discardPending) return
    setDiscardError('')
    setSelectedDraft(draft)
  }

  function cancelDiscard() {
    if (discarding.current) return
    setDiscardError('')
    setSelectedDraft(null)
    discardDialog.current?.close()
  }

  async function discardSelectedDraft() {
    const draft = selectedDraft

    if (!draft || discarding.current) return

    discarding.current = true
    setDiscardPending(true)
    setDiscardError('')

    const key = `swiftpress:manual-terminal:${draft.id}`
    let requestReady = false

    try {
      const saved = window.localStorage.getItem(key)

      if (saved && !uuid.test(saved)) {
        setDiscardError(
          'The saved discard request is invalid. No new request was sent.'
        )
        return
      }

      const requestId = saved ?? crypto.randomUUID()
      if (!saved) window.localStorage.setItem(key, requestId)
      requestReady = true
      const result = await closeManualDraftAction(draft.id, requestId)

      if (!result.ok) {
        setDiscardError(result.message)
        return
      }

      refreshSequence.current += 1
      refreshing.current = false

      let requestIdCleanupError = false
      try {
        window.localStorage.removeItem(key)
      } catch {
        requestIdCleanupError = true
      }

      discarding.current = false
      setDiscardPending(false)
      setDiscardError('')
      setSelectedDraft(null)
      discardDialog.current?.close()

      let refreshed = false
      try {
        refreshed = await refreshActiveDrafts.current(true)
      } catch {
        refreshed = false
      }

      if (!refreshed || requestIdCleanupError) {
        const messages: string[] = []
        if (!refreshed) {
          messages.push(
            'The draft was discarded successfully, but the list could not be refreshed. The displayed list may be out of date.'
          )
        }
        if (requestIdCleanupError) {
          messages.push(
            'Its saved retry request could not be cleared from this browser.'
          )
        }
        setSyncError(messages.join(' '))
      }
    } catch {
      setDiscardError(
        requestReady
          ? 'The result could not be confirmed. This draft remains in the list; retrying will reuse the saved request.'
          : 'A safe discard request could not be saved. No request was sent. Enable browser storage and try again.'
      )
    } finally {
      discarding.current = false
      setDiscardPending(false)
    }
  }

  function submit() {
    if (pending || creating.current || !current.available) return

    // Keep the existing durable creation request identity.
    const key = `swiftpress:manual-creation:${branchId}:${service}`

    let requestId: string

    try {
      const saved = window.localStorage.getItem(key)

      if (saved && !uuid.test(saved)) {
        throw new Error('Stored creation request is invalid.')
      }

      requestId = saved ?? crypto.randomUUID()
      window.localStorage.setItem(key, requestId)
    } catch {
      setMessage(
        'Secure draft recovery is unavailable in this browser. Enable local storage before creating a draft.'
      )
      return
    }

    setMessage('')
    creating.current = true

    startTransition(async () => {
      let navigating = false

      try {
        const result = await createManualDraftAction(service, requestId)

        if (result.ok) {
          try {
            window.localStorage.removeItem(key)
          } catch {
            // The durable database identity remains available.
          }

          refreshSequence.current += 1
          navigating = true
          window.location.assign(`/staff/orders/create-manual/${result.id}`)
        } else {
          setMessage(result.message)
        }
      } catch {
        setMessage('Creation could not be confirmed. Retry with the same request or open the saved draft.')
      } finally {
        if (!navigating) creating.current = false
      }
    })
  }

  const next = current.nextCursor
    ? `/staff/orders/create-manual?before_at=${encodeURIComponent(
        current.nextCursor.createdAt
      )}&before_id=${encodeURIComponent(current.nextCursor.id)}`
    : null

  return (
    <section
      aria-label="Manual order workspace"
      className="mt-6 space-y-6"
    >
      {/* NEW MANUAL ORDER */}
      <div className="overflow-hidden rounded-2xl border border-slate-200 bg-white">
        <div className="border-b border-slate-100 px-5 py-5 sm:px-6">
          <div className="flex items-start gap-3">
            <div className="flex size-11 shrink-0 items-center justify-center rounded-xl bg-[#4673FF]/10 text-[#4673FF]">
              <svg
                aria-hidden="true"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="1.8"
                strokeLinecap="round"
                strokeLinejoin="round"
                className="size-5"
              >
                <path d="M12 5v14M5 12h14" />
              </svg>
            </div>

            <div>
              <h2 className="text-lg font-bold text-[#111C3C]">
                New Manual Order
              </h2>
              <p className="mt-1 text-sm text-[#767F90]">
                Select a printing service to start a new walk-in order.
              </p>
            </div>
          </div>
        </div>

        <div className="px-5 py-5 sm:px-6">
          {!current.available ? (
            <div
              role="status"
              className="rounded-xl border border-amber-200 bg-amber-50 px-4 py-3 text-sm text-amber-900"
            >
              Protected Manual draft continuity is not installed.
              Creating drafts is unavailable.
            </div>
          ) : (
            <div className="flex flex-col gap-4 sm:flex-row sm:items-end">
              <div className="w-full sm:max-w-sm">
                <label
                  htmlFor="manual-order-service"
                  className="mb-2 block text-sm font-semibold text-[#111C3C]"
                >
                  Printing Service
                </label>

                <div className="relative">
                  <select
                    id="manual-order-service"
                    value={service}
                    onChange={(event) => {
                      setService(event.target.value as ManualService)
                      setMessage('')
                    }}
                    disabled={pending}
                    className="min-h-12 w-full appearance-none rounded-xl border border-slate-300 bg-white px-4 pr-11 text-sm font-medium text-[#111C3C] outline-none transition-colors hover:border-slate-400 focus-visible:border-[#4673FF] focus-visible:ring-2 focus-visible:ring-[#4673FF]/20 disabled:opacity-60"
                  >
                    {choices.map((choice) => (
                      <option key={choice.code} value={choice.code}>
                        {choice.label}
                      </option>
                    ))}
                  </select>

                  <svg
                    aria-hidden="true"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="1.8"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                    className="pointer-events-none absolute right-4 top-1/2 size-4 -translate-y-1/2 text-[#767F90]"
                  >
                    <path d="m6 9 6 6 6-6" />
                  </svg>
                </div>
              </div>

              <button
                type="button"
                onClick={submit}
                disabled={pending}
                className="inline-flex min-h-12 w-full items-center justify-center gap-2 rounded-xl bg-[#4673FF] px-5 py-3 text-sm font-semibold text-white transition-colors hover:bg-[#365FE0] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:w-auto"
              >
                {pending ? (
                  <>
                    <svg
                      aria-hidden="true"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="2"
                      className="size-4 animate-spin"
                    >
                      <path
                        d="M12 3a9 9 0 1 1-9 9"
                        strokeLinecap="round"
                      />
                    </svg>
                    Creating...
                  </>
                ) : (
                  <>
                    <svg
                      aria-hidden="true"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="2"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      className="size-4"
                    >
                      <path d="M12 5v14M5 12h14" />
                    </svg>
                    Create Manual Order
                  </>
                )}
              </button>
            </div>
          )}

          {message && (
            <p
              role="status"
              className="mt-2 flex items-start gap-1.5 text-xs leading-5 text-orange-700"
            >
              <svg
                aria-hidden="true"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="2"
                strokeLinecap="round"
                strokeLinejoin="round"
                className="mt-0.5 size-3.5 shrink-0"
              >
                <circle cx="12" cy="12" r="9" />
                <path d="M12 11v5" />
                <path d="M12 7.5h.01" />
              </svg>
              <span>{message}</span>
            </p>
          )}
        </div>
      </div>

      {/* ACTIVE DRAFTS */}
      <div className="overflow-hidden rounded-2xl border border-slate-200 bg-white">
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-100 px-5 py-5 sm:px-6">
          <div>
            <h2
              id="manual-draft-entry-title"
              className="text-lg font-bold text-[#111C3C]"
            >
              Active Drafts
            </h2>
            <p className="mt-1 text-sm text-[#767F90]">
              Resume an unfinished order.
            </p>
          </div>

          {current.available && (
            <span className="inline-flex items-center rounded-full bg-[#202D70]/[0.07] px-3 py-1.5 text-xs font-semibold text-[#202D70]">
              {current.drafts.length}{' '}
              {current.drafts.length === 1 ? 'draft' : 'drafts'} shown
            </span>
          )}
        </div>

        {current.available && (
          <>
            {current.drafts.length > 0 ? (
              <ul
                aria-label="Active Manual drafts"
                className="divide-y divide-slate-100"
              >
                {current.drafts.map((draft) => {
                  const serviceLabel =
                    choices.find(
                      (choice) => choice.code === draft.serviceCode
                    )?.label ?? draft.serviceCode

                  const shortId = `${draft.id.slice(0, 8)}...${draft.id.slice(-4)}`
                  const canDiscard =
                    draft.status === 'draft' ||
                    draft.status === 'payment_pending'

                  return (
                    <li key={draft.id}>
                      <div className="flex items-center transition-colors hover:bg-[#4673FF]/[0.035]">
                        <Link
                          href={`/staff/orders/create-manual/${draft.id}`}
                          title={`Open draft ${draft.id}`}
                          className="group flex min-h-20 min-w-0 flex-1 items-center gap-3 px-5 py-4 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-[#4673FF] sm:gap-4 sm:px-6"
                        >
                          <div className="flex size-11 shrink-0 items-center justify-center rounded-xl bg-slate-100 text-[#202D70]">
                            <svg
                              aria-hidden="true"
                              viewBox="0 0 24 24"
                              fill="none"
                              stroke="currentColor"
                              strokeWidth="1.7"
                              strokeLinecap="round"
                              strokeLinejoin="round"
                              className="size-5"
                            >
                              <path d="M8 3h7l5 5v12a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1Z" />
                              <path d="M15 3v6h5M10 13h7M10 17h7" />
                            </svg>
                          </div>

                          <div className="min-w-0 flex-1">
                            <div className="flex flex-wrap items-center gap-2">
                              <span className="text-sm font-bold text-[#111C3C] sm:text-base">
                                {serviceLabel}
                              </span>

                              <span className="inline-flex rounded-full bg-slate-100 px-2.5 py-1 text-xs font-medium capitalize text-slate-600">
                                {draft.status.replaceAll('_', ' ')}
                              </span>
                            </div>

                            <div className="mt-1.5 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-[#767F90]">
                              <time dateTime={draft.createdAt}>
                                Created{' '}
                                {formatOrderDate(draft.createdAt)}
                              </time>

                              <span className="hidden text-slate-300 sm:inline">
                                |
                              </span>

                              <span className="font-mono">{shortId}</span>
                            </div>
                          </div>

                          <span className="hidden shrink-0 text-sm font-semibold text-[#4673FF] group-hover:text-[#202D70] sm:inline">
                            Resume
                          </span>

                          <svg
                            aria-hidden="true"
                            viewBox="0 0 24 24"
                            fill="none"
                            stroke="currentColor"
                            strokeWidth="1.8"
                            strokeLinecap="round"
                            strokeLinejoin="round"
                            className="size-4 shrink-0 text-slate-400 transition-transform group-hover:translate-x-0.5 group-hover:text-[#4673FF]"
                          >
                            <path d="m9 18 6-6-6-6" />
                          </svg>
                        </Link>

                        {canDiscard && (
                          <button
                            type="button"
                            aria-label={`Discard ${serviceLabel} draft ${shortId}`}
                            title="Discard draft"
                            onClick={() => openDiscardDialog(draft)}
                            disabled={discardPending || pending}
                            className="mr-3 inline-flex size-11 shrink-0 items-center justify-center rounded-lg text-slate-500 transition-colors hover:bg-red-50 hover:text-red-700 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50 sm:mr-5"
                          >
                            <svg
                              aria-hidden="true"
                              viewBox="0 0 24 24"
                              fill="none"
                              stroke="currentColor"
                              strokeWidth="1.8"
                              strokeLinecap="round"
                              strokeLinejoin="round"
                              className="size-4"
                            >
                              <path d="M4 7h16M10 11v6M14 11v6M5 7l1 13h12l1-13M9 7V4h6v3" />
                            </svg>
                          </button>
                        )}
                      </div>
                    </li>
                  )
                })}
              </ul>
            ) : (
              <div className="flex flex-col items-center px-5 py-12 text-center">
                <div className="flex size-12 items-center justify-center rounded-xl bg-slate-100 text-slate-500">
                  <svg
                    aria-hidden="true"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="1.7"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                    className="size-6"
                  >
                    <path d="M8 3h7l5 5v12a1 1 0 0 1-1 1H8a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1Z" />
                    <path d="M15 3v6h5M10 14h7" />
                  </svg>
                </div>

                <p className="mt-3 text-sm font-semibold text-[#111C3C]">
                  No active drafts
                </p>
                <p className="mt-1 text-sm text-[#767F90]">
                  Your unfinished manual orders will appear here.
                </p>
              </div>
            )}

            {next && (
              <nav
                aria-label="Manual draft pages"
                className="border-t border-slate-100 px-5 py-4 sm:px-6"
              >
                <Link
                  href={next}
                  className="inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-200 bg-white px-4 text-sm font-semibold text-[#202D70] transition-colors hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF]"
                >
                  Older drafts
                  <svg
                    aria-hidden="true"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="1.8"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                    className="ml-2 size-4"
                  >
                    <path d="m9 18 6-6-6-6" />
                  </svg>
                </Link>
              </nav>
            )}
          </>
        )}

        {syncError && (
          <div className="border-t border-slate-100 px-5 py-4 sm:px-6">
            <p
              role="status"
              className="rounded-lg border border-amber-200 bg-amber-50 px-4 py-3 text-sm text-amber-900"
            >
              {syncError}
            </p>
          </div>
        )}
      </div>

      <dialog
        ref={discardDialog}
        aria-labelledby="manual-discard-title"
        aria-describedby="manual-discard-description"
        aria-busy={discardPending}
        onCancel={(event) => {
          if (discarding.current) event.preventDefault()
        }}
        onClick={(event) => {
          if (discarding.current && event.target === event.currentTarget) {
            event.preventDefault()
          }
        }}
        onClose={() => {
          if (discarding.current) {
            setDialogRestoreVersion((version) => version + 1)
            return
          }
          setSelectedDraft(null)
          setDiscardError('')
        }}
        className="m-auto w-[calc(100%-2rem)] max-w-md rounded-2xl border border-slate-200 bg-white p-0 text-[#111C3C] shadow-2xl backdrop:bg-slate-950/40"
      >
        <div className="p-6">
          <h2
            id="manual-discard-title"
            className="text-lg font-bold text-[#111C3C]"
          >
            Discard this Manual draft?
          </h2>
          <p
            id="manual-discard-description"
            className="mt-3 text-sm leading-6 text-[#767F90]"
          >
            {selectedDraft && (
              <>
                The unpaid {selectedDraft.serviceCode.replaceAll('_', ' ')}{' '}
                draft will be permanently abandoned and cannot be reopened.
              </>
            )}
          </p>

          {discardError && (
            <p
              role="alert"
              className="mt-4 rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800"
            >
              {discardError}
            </p>
          )}

          <div className="mt-6 flex flex-col-reverse gap-3 sm:flex-row sm:justify-end">
            <button
              type="button"
              onClick={cancelDiscard}
              disabled={discardPending}
              autoFocus
              className="inline-flex min-h-11 items-center justify-center rounded-lg border border-slate-200 bg-white px-4 text-sm font-semibold text-[#202D70] transition-colors hover:bg-slate-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#4673FF] disabled:cursor-not-allowed disabled:opacity-60"
            >
              Keep draft
            </button>
            <button
              type="button"
              onClick={() => void discardSelectedDraft()}
              disabled={discardPending || !selectedDraft}
              className="inline-flex min-h-11 items-center justify-center gap-2 rounded-lg bg-red-700 px-4 text-sm font-semibold text-white transition-colors hover:bg-red-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {discardPending ? 'Discarding...' : 'Discard Draft'}
            </button>
          </div>
        </div>
      </dialog>
    </section>
  )
}
