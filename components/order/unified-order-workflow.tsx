'use client'

import { formatPhp } from '../../lib/order/registered-customer-book-binding-cost'
import { ItemizedLines } from './itemized-lines'
import type { DocumentCostDisplay } from '../../lib/order/document-cost-display'
import { FinishingSelection } from './finishing-selection'
import { finishingForPaper, type FinishingAvailability } from '../../lib/order/finishing-semantics'
import { ConfigurationSaveProvider } from './configuration-save-state'
import { cloneElement, isValidElement, createContext, useContext, useEffect, useLayoutEffect, useCallback, useRef, useState, useTransition, type ReactNode } from 'react'
import { useRouter } from '@/web/nav'
import { createPortal } from 'react-dom'
import { proceedBookBindingSubmission } from '../../app/order/draft/[submissionId]/review/actions'
import type { RegisteredCustomerServiceCode } from '../../lib/order/registered-customer-upload-context'
import type { UnifiedPreferences, UnifiedPhotoAuthority } from '../../lib/order/unified-order-state'
import { UnifiedOrderSection } from './unified-order-section'
import { isValidColoredStockSize } from '../../lib/order/registered-customer-colored-print'
import { createUnifiedRefreshFlight, type UnifiedRefreshPhase } from '../../lib/order/unified-refresh'
import { PHOTO_FILE_EVENT, type PhotoFileEvent } from '../../lib/order/photo-file-events'
import { useDocumentPreferences } from '../../lib/order/use-document-preferences'
import type { DocumentPreferenceScope } from '../../lib/order/document-preferences'

type PhotoRequest = { selection: string }
type TarpaulinDraft = {
  sizeId: string; materialId: string; quantity: number; landscape: boolean
  layout: boolean; instructions: string; eyelets: string; hemming: boolean
}
type TarpaulinStaging = {
  tarpaulinDraft: TarpaulinDraft | null
  stageTarpaulin: (draft: TarpaulinDraft) => void
  clearTarpaulin: () => void
}

type DocumentScope = DocumentPreferenceScope & {
  context?: { branch: string; files: string }
  prices?: Record<string, number>
}

type Workflow = {
  prices?: Record<string, number>
  acceptQuote?: (quote?: DocumentCostDisplay) => boolean
  analysisReady?: boolean
  autosave?: boolean
  preview?: DocumentCostDisplay
  showPreview?: (preview?: DocumentCostDisplay) => void
  removingId?: string | null
  onRemoval?: (id: string | null) => void
  checkingDraft?: boolean
  pricingDisplay?: DocumentCostDisplay
  beginPricing?: () => (quote?: DocumentCostDisplay) => void
  acknowledgePending?: () => void
  savingPreferences?: boolean
  beginPreferences?: () => void
  preferences: UnifiedPreferences
  preferencesReady?: boolean
  stage: (preferences: UnifiedPreferences) => void
  saved: (request?: PhotoRequest) => void
  invalidate: (customerEdit?: boolean) => void
  current: boolean
  recheck?: () => void
  frozen: boolean
  revision: string
  start: (request?: PhotoRequest) => void | boolean
  finish: (request?: PhotoRequest) => void
  photoChanged?: (selection: string) => void
  selectionChanged?: (selection: string) => void
  deferWhileRefreshing?: boolean
  reconcilePreferences?: boolean
  tarpaulinDraft?: TarpaulinDraft | null
  stageTarpaulin?: (draft: TarpaulinDraft) => void
  clearTarpaulin?: () => void
}
const Context = createContext<Workflow | null>(null)
export function useUnifiedOrder() { return useContext(Context) }

export function UnifiedOrderWorkflow({ children, revision, photo, tarpaulin, documentScope, hasSavedConfiguration = false }: { children: ReactNode; revision: string; hasSavedConfiguration?: boolean; photo?: UnifiedPhotoAuthority; tarpaulin?: UnifiedPhotoAuthority; documentScope?: DocumentScope }) {
  // This parent stays mounted while file validation switches the active workflow.
  // Keep unsaved Tarpaulin edits here rather than in the transient form component.
  const [tarpaulinDraft, setTarpaulinDraft] = useState<TarpaulinDraft | null>(null)
  const stageTarpaulin = useCallback((draft: TarpaulinDraft) => setTarpaulinDraft(draft), [])
  const clearTarpaulin = useCallback(() => setTarpaulinDraft(null), [])
  const staging = { tarpaulinDraft, stageTarpaulin, clearTarpaulin }
  const authority = photo ?? tarpaulin
  const content = <ConfigurationSaveProvider saved={hasSavedConfiguration} revision={revision}>{children}</ConfigurationSaveProvider>
  return authority
    ? <UnifiedPhotoWorkflow revision={revision} authority={authority} service={photo ? 'photo' : 'tarpaulin'} staging={staging}>{content}</UnifiedPhotoWorkflow>
    : documentScope ? <DocumentUnifiedOrderWorkflow revision={revision} staging={staging} scope={documentScope}>{content}</DocumentUnifiedOrderWorkflow>
      : <LegacyUnifiedOrderWorkflow revision={revision} staging={staging}>{content}</LegacyUnifiedOrderWorkflow>
}

/** Only a read of an intermediate empty Photo draft may adopt a newly validated file. */
function replacementReadScope(previous: string | undefined, next: string) {
  try {
    const before: unknown = JSON.parse(previous ?? 'null'), after: unknown = JSON.parse(next)
    return Array.isArray(before) && Array.isArray(after) && before.length === 3 && after.length === 3 &&
      typeof before[0] === 'string' && before[0].length > 0 && before[0] === after[0] &&
      typeof before[1] === 'string' && before[1].length > 0 && before[1] === after[1] &&
      before[2] === null && typeof after[2] === 'string' && after[2].length > 0
  } catch { return false }
}

/** Artwork writes require a matching committed server projection, not a render ID or HTTP response. */
function UnifiedPhotoWorkflow({ children, revision, authority, service, staging }: { children: ReactNode; revision: string; authority: UnifiedPhotoAuthority; service: string; staging: TarpaulinStaging }) {
  const router = useRouter()
  const latest = useRef(authority)
  useLayoutEffect(() => { latest.current = authority }, [authority])
  const operation = useRef<PhotoRequest | null>(null)
  const busy = useRef(false)
  const fileRefreshPending = useRef(false)
  const [view, setView] = useState<string | null>(authority.configuration)
  const [state, setState] = useState<{ phase: 'clean' | 'dirty' | 'writing' | 'saved' | 'checking'; edited?: boolean; request?: PhotoRequest; scope?: string; baseline?: UnifiedPhotoAuthority }>({ phase: 'clean' })
  const [refreshPhase, setRefreshPhase] = useState<UnifiedRefreshPhase>('idle')
  const flight = useRef<ReturnType<typeof createUnifiedRefreshFlight> | null>(null)
  const sent = useRef<PhotoRequest | null>(null)
  useEffect(() => {
    flight.current = createUnifiedRefreshFlight(() => router.refresh(), setRefreshPhase)
    return () => { flight.current?.dispose(); flight.current = null }
  }, [router])
  useLayoutEffect(() => { flight.current?.committed(authority) }, [authority])
  useEffect(() => {
    if (service !== 'photo') return
    const receive = (event: PhotoFileEvent) => {
      if (!event || event.submissionId !== JSON.parse(latest.current.scope)[0] ||
          !['pending', 'changed'].includes(event.phase)) return
      setState(previous => ({ phase: 'dirty', edited: previous.edited }))
      if (event.phase === 'changed') fileRefreshPending.current = true
    }
    const local = (event: Event) => receive((event as CustomEvent<PhotoFileEvent>).detail)
    const channel = typeof BroadcastChannel === 'undefined' ? null : new BroadcastChannel(PHOTO_FILE_EVENT)
    if (channel) channel.onmessage = event => receive(event.data as PhotoFileEvent)
    window.addEventListener(PHOTO_FILE_EVENT, local)
    return () => { window.removeEventListener(PHOTO_FILE_EVENT, local); channel?.close() }
  }, [service])
  useEffect(() => {
    if (!fileRefreshPending.current || busy.current || refreshPhase !== 'idle' || state.edited) return
    const baseline = latest.current
    if (flight.current?.request(baseline)) {
      fileRefreshPending.current = false
      setState({ phase: 'checking', baseline, scope: baseline.scope })
    }
  }, [state, refreshPhase])
  const photoChanged = useCallback((selection: string) => setView(selection), [])
  const invalidate = (customerEdit = true) => { operation.current = null; setState(previous => ({ phase: 'dirty', edited: previous.edited || customerEdit })) }
  const start = (request?: PhotoRequest) => {
    if (refreshPhase !== 'idle' || busy.current) return false
    operation.current = request ?? null
    busy.current = true
    setState(previous => ({ phase: 'writing', edited: previous.edited, request, scope: latest.current.scope }))
  }
  const saved = (request?: PhotoRequest) => {
    if (!request || operation.current !== request) return
    const baseline = latest.current
    setState(previous => previous.phase === 'writing' && previous.request === request
      ? { ...previous, phase: 'saved', edited: false, baseline } : previous)
  }
  useEffect(() => {
    if (state.phase !== 'saved' || !state.request || busy.current || sent.current === state.request) return
    if (flight.current?.request(latest.current)) sent.current = state.request
  }, [state])
  const finish = (request?: PhotoRequest) => {
    if (request && operation.current !== request) return
    busy.current = false
    setState(previous => previous.phase === 'writing' ? { phase: 'dirty', edited: previous.edited } : fileRefreshPending.current ? { ...previous } : previous)
  }
  useEffect(() => {
    const reconcile = () => {
      if (document.visibilityState !== 'visible' || busy.current || refreshPhase !== 'idle' ||
          state.edited || state.phase === 'writing' || (state.phase === 'saved' && sent.current !== state.request)) return
      const baseline = latest.current
      if (flight.current?.request(baseline)) setState({ phase: 'checking', baseline, scope: baseline.scope })
    }
    window.addEventListener('focus', reconcile)
    window.addEventListener('pageshow', reconcile)
    document.addEventListener('visibilitychange', reconcile)
    return () => {
      window.removeEventListener('focus', reconcile)
      window.removeEventListener('pageshow', reconcile)
      document.removeEventListener('visibilitychange', reconcile)
    }
  }, [refreshPhase, state])
  const recheck = () => {
    if (busy.current || refreshPhase !== 'idle') return
    const baseline = latest.current
    // A read may retry a saved mutation's projection, but never replace its
    // original request/scope with a weaker read-only recovery state.
    if (state.phase === 'saved') { flight.current?.request(baseline); return }
    if (!view || view !== baseline.configuration || view !== baseline.quotation) return
    if (flight.current?.request(baseline)) setState({ phase: 'checking', edited: false, baseline, scope: baseline.scope })
  }
  const matches = !!view && view === authority.configuration && view === authority.quotation
  if (service === 'photo' && state.phase === 'checking' && !state.edited && !state.request &&
      refreshPhase === 'idle' && matches && authority !== state.baseline &&
      replacementReadScope(state.scope, authority.scope)) {
    // Pin the committed read to B before rendering it payable. Later responses cannot adopt another file.
    // Saved mutations never enter this branch and keep their exact request scope below.
    setState({ ...state, scope: authority.scope })
  }
  const reconciled = matches && (state.phase === 'clean' || (
    (state.phase === 'saved' || state.phase === 'checking') && authority !== state.baseline && authority.scope === state.scope &&
    (state.phase !== 'saved' || state.request?.selection === view)))
  const frozen = state.phase === 'writing' || refreshPhase === 'pending'
  const current = reconciled && !frozen && refreshPhase === 'idle'
  return <Context.Provider value={{ preferences: {}, stage: () => {}, saved, invalidate, current, frozen, revision, start, finish, recheck, photoChanged, selectionChanged: photoChanged, deferWhileRefreshing: true,
    reconcilePreferences: !state.edited && !frozen && state.phase !== 'saved', ...staging }}>
    <fieldset disabled={frozen} onSubmitCapture={() => invalidate(false)} onChangeCapture={event => { if (!(event.target instanceof HTMLInputElement) || event.target.type !== 'file') invalidate() }} className="min-w-0 border-0 p-0"><legend className="sr-only">Order setup</legend>{children}</fieldset>
    {refreshPhase === 'stalled' ? <div role="alert" className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">
      <p>We could not update your order cost. Reload the order before continuing.</p>
      <button type="button" className="mt-3 min-h-11 rounded-md border border-amber-300 bg-white px-4 font-semibold text-amber-950"
        onClick={() => { if (!state.edited || window.confirm('Reloading will discard unsaved changes. Reload this order?')) window.location.reload() }}>
        Reload order
      </button>
    </div> : null}
  </Context.Provider>
}

function DocumentUnifiedOrderWorkflow({ children, revision, staging, scope }: { children: ReactNode; revision: string; staging: TarpaulinStaging; scope: DocumentScope }) {
  const retained = useDocumentPreferences(scope)
  return <LegacyUnifiedOrderWorkflow revision={revision} staging={staging} retained={retained} scope={scope} autosave={scope.role === 'registered'}>{children}</LegacyUnifiedOrderWorkflow>
}

export function LegacyUnifiedOrderWorkflow({ children, revision, staging, retained, scope, autosave = false }: { scope?: DocumentScope; autosave?: boolean; children: ReactNode; revision: string; staging?: TarpaulinStaging; retained?: ReturnType<typeof useDocumentPreferences> }) {
  const router = useRouter()
  const [preview, showPreview] = useState<DocumentCostDisplay>()
  const [accepted, setAccepted] = useState<{ revision: string; quote: DocumentCostDisplay }>()
  const latestRevision = useRef(revision)
  useLayoutEffect(() => { latestRevision.current = revision }, [revision])
  const acceptedQuote = accepted?.revision === revision ? accepted.quote : undefined
  function acceptQuote(quote?: DocumentCostDisplay) {
    if (!autosave || !scope?.context || !quote?.verified || latestRevision.current !== revision ||
        quote.submissionId !== scope.submissionId || quote.service !== scope.service ||
        quote.branch !== scope.context.branch || quote.files !== scope.context.files) return false
    retained?.clear()
    setAccepted({ revision, quote })
    setEdit({ dirty: false, awaiting: null })
    return true
  }
  const [removingId, onRemoval] = useState<string | null>(null)
  const [checkingDraft, setCheckingDraft] = useState(false)
  const checking = useRef(false)
  const pricingGeneration = useRef(0)
  const [pricing, setPricing] = useState<{revision: string; quote: DocumentCostDisplay}>()
  const [savingPreferences, setSavingPreferences] = useState(false)
  const [localPreferences, stageLocal] = useState<UnifiedPreferences>({})
  const preferences = retained?.preferences ?? localPreferences
  const preferencesReady = retained?.ready ?? true
  const [edit, setEdit] = useState<{ dirty: boolean; awaiting: string | null }>({ dirty: false, awaiting: null })
  const [refreshing, startRefresh] = useTransition()
  const [writing, setWriting] = useState(false)
  const current = !savingPreferences && preferencesReady && Object.keys(preferences).length === 0 && (!edit.dirty || (edit.awaiting !== null && edit.awaiting !== revision))
  const invalidate = () => { pricingGeneration.current++; setPricing(undefined); showPreview(undefined); setEdit({ dirty: true, awaiting: null }) }
  const stage = (next: UnifiedPreferences) => { invalidate(); if (retained) retained.stage(next); else stageLocal(previous => ({ ...previous, ...next })) }
  const saved = () => {
    if (retained) retained.clear(); else stageLocal({})
    setEdit({ dirty: true, awaiting: revision })
    startRefresh(() => autosave && router.refreshPage ? router.refreshPage() : router.refresh())
  }
  useEffect(() => {
    const reconcile = () => {
      if (document.visibilityState !== 'visible') return
      if (writing || savingPreferences || removingId) return
      if (autosave && router.refreshPage) {
        // Focus and visibility often fire together. Revalidate in the background
        // without treating the last confirmed selection as a customer edit.
        if (checking.current || !scope?.context || !current) return
        checking.current = true
        setCheckingDraft(true)
        void router.refreshPage().finally(() => {
          checking.current = false
          setCheckingDraft(false)
        })
        return
      }
      setEdit(previous => previous.dirty ? previous : { dirty: true, awaiting: revision })
      startRefresh(() => autosave && router.refreshPage ? router.refreshPage() : router.refresh())
    }
    window.addEventListener('focus', reconcile)
    window.addEventListener('pageshow', reconcile)
    document.addEventListener('visibilitychange', reconcile)
    return () => {
      window.removeEventListener('focus', reconcile)
      window.removeEventListener('pageshow', reconcile)
      document.removeEventListener('visibilitychange', reconcile)
    }
  }, [revision, router, writing, savingPreferences, autosave, scope?.context, current, removingId])
  const updating = refreshing || edit.awaiting === revision
  const frozen = !preferencesReady || writing || (!autosave && updating)
  return <Context.Provider value={{ autosave, checkingDraft, removingId, onRemoval, analysisReady: !!scope?.context, prices: scope?.prices, acceptQuote, showPreview, preview: edit.awaiting === revision ? preview : acceptedQuote, savingPreferences: savingPreferences || updating,
    pricingDisplay: pricing?.revision === revision && !savingPreferences && !Object.keys(preferences).length ? pricing.quote : undefined,
    beginPricing: () => {
      const generation = ++pricingGeneration.current
      return quote => {
        if (scope && preferencesReady && !savingPreferences && !Object.keys(preferences).length && quote?.verified && quote.submissionId === scope.submissionId && quote.service === scope.service &&
            generation === pricingGeneration.current && revision === latestRevision.current) {
          setPricing({ revision, quote })
          // Only the pending editor has no prior checkout that could be re-enabled.
          if (!scope.context) setEdit({ dirty: false, awaiting: null })
        }
      }
    },
    acknowledgePending: () => {
      if (scope?.context) return
      retained?.clear()
      setEdit({ dirty: false, awaiting: null })
    },
    beginPreferences: () => { invalidate(); setSavingPreferences(true) },
    preferences, preferencesReady, stage, saved, recheck: saved, invalidate, current, frozen, revision, start: () => { invalidate(); setWriting(true) }, finish: () => { setWriting(false); setSavingPreferences(false) }, ...staging }}><fieldset disabled={frozen} onSubmitCapture={invalidate} onChangeCapture={invalidate} className="min-w-0 border-0 p-0"><legend className="sr-only">Order setup</legend>{children}</fieldset></Context.Provider>
}

export function DocumentFileControls({ children }: { children: ReactNode }) {
  const order = useUnifiedOrder()
  if (!order?.autosave) return <>{children}</>
  return <fieldset className="min-w-0 border-0 p-0" disabled={order.savingPreferences}>
    {isValidElement<{ beginPricing?: Workflow['beginPricing']; onRemoval?: Workflow['onRemoval'] }>(children)
      ? cloneElement(children, { beginPricing: order.beginPricing, onRemoval: order.onRemoval }) : children}
  </fieldset>
}

/** Owns only presentation timing. The existing form and protected action own validation and writes. */
export function UnifiedAutoConfiguration({ children, explicitSave = false }: { children: ReactNode; explicitSave?: boolean }) {
  const workflow = useUnifiedOrder()
  const root = useRef<HTMLFieldSetElement>(null)
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const unsent = useRef(false)
  const customerScheduled = useRef(false)
  const quotationCurrent = workflow?.current
  const authoritativeCurrent = useRef(quotationCurrent)
  useLayoutEffect(() => { authoritativeCurrent.current = quotationCurrent }, [quotationCurrent])
  const deferred = !!workflow?.deferWhileRefreshing
  const submit = useCallback(() => {
    timer.current = null
    const form = root.current?.querySelector('form')
    if (deferred && root.current?.disabled) return // Keep the latest unsent edit, not a failed mutation.
    unsent.current = false
    // A mount/reload is a read, not a reason to invalidate an already matching protected quotation.
    if (deferred && !customerScheduled.current && authoritativeCurrent.current) return
    if (form && !root.current?.disabled && form.checkValidity()) form.requestSubmit()
  }, [deferred])
  const schedule = () => {
    workflow?.invalidate()
    if (explicitSave) return
    customerScheduled.current = true
    unsent.current = true
    if (timer.current) clearTimeout(timer.current)
    timer.current = setTimeout(submit, 1000)
  }
  useEffect(() => {
    if (explicitSave) return
    unsent.current = true
    timer.current = setTimeout(submit, 1000)
    return () => { if (timer.current) clearTimeout(timer.current) }
  }, [submit, explicitSave])
  useEffect(() => {
    if (!explicitSave && deferred && !workflow?.frozen && unsent.current && timer.current === null) timer.current = setTimeout(submit, 0)
  }, [deferred, workflow?.frozen, submit, explicitSave])
  return <fieldset key={workflow?.preferencesReady === false ? 'restoring' : 'ready'} ref={root} disabled={workflow?.frozen} onSubmitCapture={() => {
    if (deferred) { unsent.current = false; customerScheduled.current = false; if (timer.current) clearTimeout(timer.current); timer.current = null }
    workflow?.invalidate(false)
  }} onChangeCapture={schedule} onClickCapture={event => {
    const button = (event.target as HTMLElement).closest('button')
    if (explicitSave && workflow?.autosave) return
    if (button?.type === 'button' && button.closest('form')) schedule()
  }} className="min-w-0 border-0 p-0 [&_form>section]:mt-0 [&_form>section]:border-0 [&_form>section]:bg-[#edf0ff] [&_form>section]:shadow-none">
    <legend className="sr-only">Order preferences</legend>{children}
  </fieldset>
}

/** Recovery is a read only: no price, save, or payment authority is granted. */
export function UnifiedDraftReadRecovery({ reason = 'files' }: { reason?: 'files' | 'quotation' }) {
  const router = useRouter()
  const [pending, startTransition] = useTransition()
  return <div role="status" className="mt-4 rounded-lg border border-blue-200 bg-blue-50 p-4 text-sm text-slate-700">
    <p>{reason === 'quotation' ? 'The current quotation could not be verified. Your files remain saved. Refresh the order or save your printing preferences again to request a current quotation.' : 'Your files or analysis status changed while loading. Your order remains saved. We will show the current preferences and price after checking the updated file set.'}</p>
    <button type="button" disabled={pending} onClick={() => startTransition(() => router.refresh())} className="mt-3 min-h-11 rounded-md border border-blue-300 bg-white px-4 font-semibold text-[#315fdc] disabled:opacity-50">{pending ? 'Refreshing order…' : 'Refresh order'}</button>
  </div>
}

export function UnifiedPendingPreferences({ service, staged, onStage, disabled = false, finishingAvailability = null, footer }: { footer?: ReactNode; finishingAvailability?: FinishingAvailability[] | null; service: string; staged?: UnifiedPreferences; onStage?: (preferences: UnifiedPreferences) => void; disabled?: boolean }) {
  const workflow = useUnifiedOrder()
  if (service === 'photo_print' || service === 'tarpaulin_printing') {
    return <UnifiedOrderSection step={2} title={service === 'photo_print' ? 'Photo Print Options' : 'Tarpaulin Details'} description="Add a file to continue.">
      <p className="rounded-lg border border-[#d8def1] bg-[#edf0ff] p-5 text-sm leading-6 text-slate-700">
        {service === 'photo_print' ? 'Upload a valid photo to choose an existing Photo Print option, material, quantity, and available add-ons.' : 'Upload valid artwork to choose the existing tarpaulin dimensions, material, quantity, and finishing options.'}
      </p>
    </UnifiedOrderSection>
  }
  const preferences = staged ?? workflow?.preferences ?? {}
  const stage = (next: UnifiedPreferences) => {
    if (disabled || workflow?.frozen) return
    const matched = workflow?.autosave ? finishingForPaper(preferences.finishingCode, next.paperSize) : undefined
    const patch = matched ? { ...next, finishingCode: matched } : next
    if (workflow?.autosave && Object.entries(patch).every(([key, value]) =>
      preferences[key as keyof UnifiedPreferences] === value)) return
    const apply = onStage ?? workflow?.stage
    workflow?.invalidate()
    apply?.(patch)
  }
  return <UnifiedOrderSection step={2} title="Print Preferences" description="Choose your printing options.">
    <fieldset disabled={disabled || workflow?.preferencesReady === false} className="grid min-w-0 gap-6 [&>fieldset]:min-w-0 [&>label]:min-w-0 [&>div]:min-w-0 rounded-lg border border-[#d8def1] bg-[#edf0ff] p-5 sm:grid-cols-2"><legend className="sr-only">Pending document preferences</legend>
      <fieldset className="min-w-0"><legend className="text-sm font-semibold">Paper Size</legend><div className="mt-3 grid grid-cols-3 gap-2">{(['short', 'a4', 'long', ...(service === 'colored_print' ? ['a5'] as const : [])] as const).map(size => <button key={size} type="button" disabled={service === 'colored_print' && !isValidColoredStockSize(preferences.paperStock ?? null, size)} aria-pressed={preferences.paperSize === size} onClick={() => stage({ paperSize: size })} className={'min-h-11 rounded-lg border px-3 font-semibold focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-40 ' + (preferences.paperSize === size ? 'border-[#315fdc] bg-[#315fdc] text-white' : 'border-slate-300 bg-white text-slate-700')}>{size === 'a4' || size === 'a5' ? size.toUpperCase() : size === 'short' ? 'Short' : 'Long'}</button>)}</div></fieldset>
      <div><label htmlFor="unified-staged-copies" className="text-sm font-semibold">Copies</label><div className="mt-3 flex max-w-56"><button type="button" disabled={!preferences.copies || Number(preferences.copies) <= 1} onClick={() => stage({ copies: String(Math.max(1, Number(preferences.copies) - 1)) })} aria-label="Decrease copies" className="size-11 shrink-0 rounded-l-lg border border-slate-300 bg-white text-xl text-[#315fdc] disabled:opacity-40">&#8722;</button><input id="unified-staged-copies" type="number" min={1} max={2147483647} value={preferences.copies ?? ''} onChange={event => stage({ copies: event.target.value })} className="min-h-11 min-w-0 flex-1 border-y border-slate-300 bg-white px-3 text-center" /><button type="button" disabled={Number(preferences.copies) >= 2147483647} onClick={() => stage({ copies: String(Math.min(2147483647, Math.max(1, Number(preferences.copies || 0) + 1))) })} aria-label="Increase copies" className="size-11 shrink-0 rounded-r-lg border border-slate-300 bg-white text-xl text-[#315fdc]">+</button></div></div>
      {service === 'book_binding' && <>{(['titleLines', 'names'] as const).map(key => <label key={key} className="text-sm font-semibold">{key === 'titleLines' ? 'Title Lines on Cover' : 'Names on Cover'}<input type="number" min={0} max={32767} value={preferences[key] ?? ''} onChange={event => stage({ [key]: event.target.value })} className="mt-3 block min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3" /></label>)}</>}
      {service === 'colored_print' && <label className="text-sm font-semibold sm:col-span-2">Optional Paper<select value={preferences.paperStock ?? ''} onChange={event => {
        const stock = (event.target.value || null) as UnifiedPreferences['paperStock']
        stage({ paperStock: stock, ...(preferences.paperSize && !isValidColoredStockSize(stock ?? null, preferences.paperSize) ? { paperSize: 'a4' as const } : {}) })
      }} className="order-select mt-3 min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3"><option value="">Standard Bond</option><option value="c2s_glossy_120">C2S Glossy — 120 gsm</option><option value="c2s_glossy_150">C2S Glossy — 150 gsm</option><option value="c2s_matte_150">C2S Matte — 150 gsm</option></select></label>}
      {service !== 'book_binding' && <div className="sm:col-span-2">{finishingAvailability ? <FinishingSelection paperSize={workflow?.autosave ? preferences.paperSize : undefined} prices={workflow?.prices} value={preferences.finishingCode ?? 'none'} onChange={finishingCode => stage({ finishingCode: finishingCode as UnifiedPreferences['finishingCode'] })} availability={finishingAvailability} quantity={preferences.finishingQuantity ?? '1'} onQuantityChange={finishingQuantity => stage({ finishingQuantity })} /> : <p role="status" className="text-sm text-slate-600">Finishing options are temporarily unavailable.</p>}</div>}
      {footer}
    </fieldset>
  </UnifiedOrderSection>
}

export function UnifiedOrderCost({ children, mobileTotal, payable, submissionId, service, action, documentContext }: { mobileTotal?: number | null; documentContext?: { branch: string; files: string }; children: ReactNode; payable: boolean; submissionId: string; service: RegisteredCustomerServiceCode; action?: ReactNode }) {
  const workflow = useUnifiedOrder()
  const router = useRouter()
  const inFlight = useRef(false)
  const [locked, setLocked] = useState(false)
  const [message, setMessage] = useState('')
  // The refreshed file set can render before the old uploader's cleanup.
  // Discard only quotes that still reference the removed file ID.
  const removedKey = workflow?.removingId && JSON.stringify(workflow.removingId)
  const removing = !!removedKey && (!documentContext || documentContext.files.includes(removedKey))
  const display = workflow?.pricingDisplay
  const pricing = removedKey && display?.files.includes(removedKey) ? undefined : display
  const candidate = workflow?.preview
  const preview = !removing && candidate && documentContext && candidate.branch === documentContext.branch &&
    candidate.files === documentContext.files && candidate.submissionId === submissionId && candidate.service === service
    ? candidate : null
  const updatingCost = workflow?.autosave && workflow.preferencesReady && !workflow.current && !locked
  const current = !removing && !pricing && (payable || preview?.verified === true) && workflow?.current && !workflow.frozen && !locked
  async function proceed() {
    if (!current || workflow?.checkingDraft || inFlight.current) return
    inFlight.current = true
    if (workflow?.start() === false) { inFlight.current = false; return }
    setLocked(true)
    setMessage('Locking your order…')
    try {
      const result = await proceedBookBindingSubmission(submissionId, service)
      if (result.status === 'success') { router.push(result.paymentPath); return }
      setMessage(result.message)
    } catch { setMessage('The lock result could not be confirmed. Refresh this draft before continuing.') }
    // An uncertain lock never re-enables editing or submits a second lock automatically.
  }
  const breakdown = (
    <UnifiedOrderSection step={3} title="Itemized Cost" description="Review your order cost." status={<span className={'shrink-0 rounded-full px-3 py-1.5 text-xs font-bold ' + (current ? 'bg-emerald-100 text-emerald-800' : 'bg-amber-100 text-amber-800')}>{current ? 'Current quote' : pricing ? 'Verifying quote' : preview && !preview.verified ? 'Verifying quote' : updatingCost && (payable || preview) ? 'Previous quote' : 'Cost pending'}</span>}>
      {pricing ? <ItemizedLines quote={pricing} pageCosts={pricing.pageCosts} /> : preview ? <ItemizedLines quote={preview} pageCosts={preview.pageCosts} /> : current || (!removing && updatingCost && payable) ? children : <div role="status" className="py-5 text-sm text-slate-600"><table className="w-full text-left text-xs"><thead className="bg-[#c7d4ff] text-[11px] uppercase text-[#19285f]"><tr><th className="p-3">Description</th><th className="p-3 text-right">Quantity</th><th className="p-3 text-right">Amount</th></tr></thead><tbody><tr><td colSpan={3} className="border border-slate-200 p-4">Your order cost will appear here.</td></tr></tbody></table><div className="mt-6 flex justify-between border-t border-slate-200 pt-5 text-xl font-bold text-[#19285f]"><span>Total Amount</span><span>—</span></div></div>}
    </UnifiedOrderSection>
  )
  return <>
    {mobileTotal === undefined ? breakdown : (
      <MobileOrderSummary total={current ? preview?.total_amount ?? mobileTotal : pricing?.total_amount ?? null}>
        {breakdown}
      </MobileOrderSummary>
    )}
    <div className="mx-auto mt-6 max-w-[540px]">{action ? <fieldset disabled={!current || workflow?.checkingDraft}>{action}</fieldset> : <button type="button" disabled={!current || workflow?.checkingDraft || !!action} onClick={() => void proceed()} className="min-h-[52px] w-full rounded-lg bg-[#4774f6] px-5 font-bold text-white focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-40">Proceed to Payment</button>}{message || (!current && !removing && (payable || !!preview)) ? <p role="status" className="mt-2.5 text-center text-xs leading-5 text-slate-500">{message || (updatingCost ? 'Payment is paused until your latest preferences and price are verified.' : 'Save your changes to update the cost.')}</p> : null}</div>
    {locked && createPortal(<div className="fixed inset-0 z-50 grid place-items-center bg-white/90 p-5" role="status"><div className="max-w-md rounded-xl border border-slate-200 bg-white p-6 text-center"><p>{message}</p><button type="button" onClick={() => window.location.reload()} className="mt-4 min-h-11 rounded-lg border border-slate-300 px-4 font-semibold">Refresh order status</button></div></div>, document.body)}
  </>
}


function MobileOrderSummary({ total, children }: { total: number | null; children: ReactNode }) {
  const [expanded, setExpanded] = useState(false)
  const toggle = useRef<HTMLButtonElement>(null)
  return (
    <div className="order-summary contents"
      onBlur={event => {
        if (event.relatedTarget && !event.currentTarget.contains(event.relatedTarget)) setExpanded(false)
      }}
      onKeyDown={event => {
        if (expanded && event.key === 'Escape') {
          setExpanded(false)
          toggle.current?.focus()
        }
      }}>
      <button type="button" ref={toggle} className="hidden" aria-expanded={expanded}
        aria-controls="order-breakdown" onClick={() => setExpanded(open => !open)}>
        <span className="text-left text-sm font-semibold">
          Total Amount
          <span className="block text-xs text-blue-700">{expanded ? 'Hide' : 'View'} breakdown</span>
        </span>
        <strong aria-live="polite" className="ml-auto">{total == null ? 'Pending' : formatPhp(total)}</strong>
        <svg aria-hidden="true" width="18" height="18" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="2">
          <path d={expanded ? 'M4 7l6 6 6-6' : 'M4 13l6-6 6 6'} />
        </svg>
      </button>
      <div id="order-breakdown" className="contents">{children}</div>
    </div>
  )
}
