'use client'

import { PhysicalInventoryPrinting } from './physical-inventory-printing'
import type { PhysicalInventoryConfiguration } from '../../lib/super-admin/physical-inventory-configuration'

import { Fragment, useActionState, useEffect, useRef, useState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import { updateConfigurationAction, type ConfigurationActionState } from '../../app/super-admin/configuration/actions'
import type { BookBindingRate, ConfigService, ConfigurationRow, CoverageTier, DocumentRate, FinishingOption, FinishingRate, GlobalConfiguration, GlobalEtcBaseline, PhotoOption, PhotoRate, TarpaulinAddonOption, TarpaulinAddonRate, TarpaulinMaterial, TarpaulinRate, TarpaulinSize } from '../../lib/super-admin/global-configuration'
import { StatusBadge } from './status-badge'

const initial: ConfigurationActionState = { status: 'idle', message: '' }
const label = (value: unknown) => String(value ?? '—').replaceAll('_', ' ')
const inputValue = (value: unknown) => value === null || value === undefined ? '' : String(value)
const phpCurrency = (value: number) => `PHP ${value.toLocaleString('en-PH', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`
const asBoolean = (value: unknown) => value === true
const sectionClass = 'rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6'
const fieldClass = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const buttonClass = 'min-h-11 rounded-lg bg-teal-700 px-4 py-2 text-sm font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:opacity-60'
const destructiveOutlineButtonClass = 'min-h-10 whitespace-nowrap rounded-lg border border-red-200 bg-white px-4 py-2 text-sm font-semibold text-red-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 focus-visible:ring-2 focus-visible:ring-red-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:border-slate-200 disabled:bg-slate-50 disabled:text-slate-400 disabled:opacity-60'
const compactDestructiveOutlineButtonClass = 'min-h-9 whitespace-nowrap rounded-lg border border-red-200 bg-white px-3 text-sm font-semibold text-red-700 outline-none transition-colors hover:border-red-300 hover:bg-red-50 focus-visible:ring-2 focus-visible:ring-red-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:border-slate-200 disabled:bg-slate-50 disabled:text-slate-400 disabled:opacity-60'
const compactPositiveButtonClass = 'min-h-9 whitespace-nowrap rounded-lg bg-teal-700 px-3 text-sm font-semibold text-white outline-none transition-colors hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:opacity-60'
const shopControlClass = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 font-normal text-slate-950 shadow-sm outline-none transition-colors placeholder:font-normal placeholder:text-slate-400 focus:border-blue-500 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:cursor-not-allowed disabled:bg-slate-100 disabled:text-slate-500'
const shopButtonClass = 'min-h-11 rounded-lg bg-teal-700 px-5 font-semibold text-white outline-none transition-colors hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:bg-slate-300 disabled:text-slate-600'

function PanelCloseButton({ close, label = 'Close' }: { close: () => void; label?: string }) {
  return <button type="button" onClick={close} aria-label={label} className="-mr-1 -mt-1 flex size-9 shrink-0 items-center justify-center rounded-lg text-xl leading-none text-slate-500 outline-none transition-colors hover:bg-slate-200 hover:text-slate-800 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">×</button>
}

function Section({ id, title, description, children }: { id: string; title: string; description?: string; children: React.ReactNode }) {
  return <section id={id} aria-labelledby={`${id}-title`} className={`${sectionClass} scroll-mt-24`}>
    {description ? <div className="mb-5"><h2 id={`${id}-title`} className="text-xl font-bold text-[#17365d]">{title}</h2><p className="mt-1 text-sm leading-6 text-slate-500">{description}</p></div> : <h2 id={`${id}-title`} className="mb-4 text-xl font-bold text-[#17365d]">{title}</h2>}{children}
  </section>
}

function ActionForm({ operation, hidden = {}, button, children, className = '' }: {
  operation: string; hidden?: Record<string, string>; button: string; children?: React.ReactNode; className?: string
}) {
  const [state, action, pending] = useActionState(updateConfigurationAction, initial)
  return <form action={action} className={`space-y-3 ${className}`} aria-busy={pending}>
    <input type="hidden" name="operation" value={operation} />
    {Object.entries(hidden).map(([name, value]) => <input key={name} type="hidden" name={name} value={value} />)}
    {children}
    <button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Saving…' : button}</button>
    {state.status !== 'idle' && <StatusNotice tone={state.status === 'error' ? 'error' : 'success'}>{state.message}</StatusNotice>}
  </form>
}

function ShopSettingsSection({ settings }: { settings: GlobalConfiguration['shop_settings'] }) {
  const initialValues = {
    shopName: inputValue(settings.shop_name),
    tagline: inputValue(settings.tagline ?? ''),
    showPricing: asBoolean(settings.show_pricing),
  }
  const [editing, setEditing] = useState(false)
  const [savedValues, setSavedValues] = useState(initialValues)
  const [draftValues, setDraftValues] = useState(initialValues)
  const [showSuccess, setShowSuccess] = useState(false)
  const saveSettings = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') {
      const saved = {
        shopName: String(formData.get('shop_name') ?? ''),
        tagline: String(formData.get('tagline') ?? ''),
        showPricing: formData.get('show_pricing') === 'true',
      }
      setSavedValues(saved)
      setDraftValues(saved)
      setEditing(false)
      setShowSuccess(true)
    }
    return result
  }
  const [state, action, pending] = useActionState(saveSettings, initial)
  const startEditing = () => {
    setDraftValues(savedValues)
    setShowSuccess(false)
    setEditing(true)
  }
  const cancelEditing = () => {
    setDraftValues(savedValues)
    setEditing(false)
  }

  useEffect(() => {
    if (!showSuccess) return
    const timeout = window.setTimeout(() => setShowSuccess(false), 4000)
    return () => window.clearTimeout(timeout)
  }, [showSuccess])

  return <section id="shop" aria-labelledby="shop-title" className={`${sectionClass} scroll-mt-24`}>
    <div className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between">
      <div><h2 id="shop-title" className="text-xl font-bold text-[#17365d]">Shop Settings</h2><p className="mt-1 text-sm leading-6 text-slate-500">Manage the shop information displayed to customers.</p></div>
      <div className="flex shrink-0 gap-3">{editing ? <><button type="button" onClick={cancelEditing} disabled={pending} className="min-h-11 rounded-lg border border-slate-300 bg-white px-5 font-semibold text-slate-700 outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60">Cancel</button><button type="submit" form="shop-settings-form" disabled={pending} className={shopButtonClass}>{pending ? 'Saving…' : 'Save settings'}</button></> : <button type="button" onClick={startEditing} className="min-h-11 rounded-lg border border-blue-200 bg-white px-5 font-semibold text-[#1f3177] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2">Edit settings</button>}</div>
    </div>
    {showSuccess ? <StatusNotice tone="success" className="mt-4">Settings saved successfully.</StatusNotice> : null}
    <form id="shop-settings-form" action={action} className={`${showSuccess ? 'mt-3' : 'mt-5'} space-y-5`} aria-busy={pending}>
      <input type="hidden" name="operation" value="shop" />
      <input type="hidden" name="expected_updated_at" value={String(settings.updated_at)} />
      <input type="hidden" name="show_pricing" value={String(draftValues.showPricing)} />
      <div className="grid gap-4 sm:grid-cols-2">
        <label className="block text-sm font-semibold text-slate-700">Shop name{editing ? <input name="shop_name" type="text" value={draftValues.shopName} onChange={(event) => setDraftValues((current) => ({ ...current, shopName: event.target.value }))} required placeholder="Enter shop name" className={`mt-2 ${shopControlClass}`} /> : <span className="mt-2 flex min-h-11 items-center rounded-lg border border-slate-300 bg-white px-3 font-normal text-slate-950 shadow-sm">{savedValues.shopName}</span>}</label>
        <label className="block text-sm font-semibold text-slate-700">Tagline{editing ? <input name="tagline" type="text" value={draftValues.tagline} onChange={(event) => setDraftValues((current) => ({ ...current, tagline: event.target.value }))} placeholder="Enter tagline" className={`mt-2 ${shopControlClass}`} /> : <span className="mt-2 flex min-h-11 items-center rounded-lg border border-slate-300 bg-white px-3 font-normal text-slate-950 shadow-sm">{savedValues.tagline || '—'}</span>}</label>
      </div>
      <div className="border-t border-slate-200 pt-5">
        <div className="flex items-center justify-between gap-4"><div><p id="shop-show-pricing-label" className="text-sm font-semibold text-slate-700">Show customer pricing</p><p className="mt-1 text-sm leading-6 text-slate-500">Display configured prices on customer-facing pages. Order calculations and checkout totals remain active when hidden.</p></div><button type="button" role="switch" aria-labelledby="shop-show-pricing-label" aria-checked={draftValues.showPricing} disabled={!editing || pending} onClick={() => setDraftValues((current) => ({ ...current, showPricing: !current.showPricing }))} className={`relative inline-flex h-7 w-12 shrink-0 rounded-full outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-default disabled:opacity-100 ${draftValues.showPricing ? 'bg-teal-700' : 'bg-slate-300'}`}><span aria-hidden="true" className={`pointer-events-none absolute top-1 size-5 rounded-full bg-white shadow-sm transition-transform ${draftValues.showPricing ? 'translate-x-6' : 'translate-x-1'}`} /></button></div>
      </div>
      {state.status === 'error' && editing ? <StatusNotice tone="error">{state.message}</StatusNotice> : null}
    </form>
  </section>
}

function Field({ name, title, value, step = 'any', min = '0', type = 'number', required = true, placeholder }: {
  name: string; title: string; value: unknown; step?: string; min?: string; type?: 'number' | 'text'; required?: boolean; placeholder?: string
}) {
  return <label className="block text-sm font-medium text-slate-700">{title}
    <input name={name} type={type} step={type === 'number' ? step : undefined} min={type === 'number' ? min : undefined} defaultValue={inputValue(value)} placeholder={placeholder} required={required} className={`mt-1 ${fieldClass} placeholder:text-slate-400`} />
  </label>
}

function Flag({ name = 'is_provisional', value, title = 'Provisional state' }: { name?: string; value: unknown; title?: string }) {
  return <label className="block text-sm font-medium text-slate-700">{title}
    <span className="relative mt-1 block"><select name={name} defaultValue={String(value)} className={`${fieldClass} appearance-none pr-10`}>
      <option value="true">Provisional</option><option value="false">Approved</option>
    </select><SelectChevron /></span>
  </label>
}

function Badge({ provisional }: { provisional: unknown }) {
  return provisional === true ? <StatusBadge tone="amber">Provisional</StatusBadge> : null
}

const etcTitlePrefixes: Array<[string, string]> = [
  ['book_binding_', 'Book Binding'],
  ['colored_print_', 'Colored Print'],
  ['photo_print_', 'Photo Print'],
  ['bw_print_', 'B&W Print'],
  ['tarpaulin_', 'Tarpaulin'],
  ['finishing_', 'Finishing'],
]

function etcDisplayValue(value: string) {
  return value.split('_').map((word) => word === 'bw' ? 'B&W' : word.charAt(0).toUpperCase() + word.slice(1)).join(' ')
}

function etcBaselineTitle(code: string) {
  const match = etcTitlePrefixes.find(([prefix]) => code.startsWith(prefix))
  if (!match) return etcDisplayValue(code)
  return `${match[1]} — ${etcDisplayValue(code.slice(match[0].length))}`
}

function EtcBaselineStatusBadge({ provisional }: { provisional: boolean }) {
  return <StatusBadge tone={provisional ? 'amber' : 'emerald'}>{provisional ? 'Provisional' : 'Approved'}</StatusBadge>
}

function etcDurationValue(seconds: number) {
  if (seconds % 3600 === 0) return `${seconds / 3600} hr`
  if (seconds % 60 === 0) return `${seconds / 60} min`
  return `${seconds} sec`
}

function etcDurationSummary(baseline: GlobalEtcBaseline) {
  const minimum = etcDurationValue(baseline.minimum_duration_seconds)
  const maximum = etcDurationValue(baseline.maximum_duration_seconds)
  return minimum === maximum ? minimum : `${minimum}–${maximum}`
}

function etcBaselineShortTitle(baseline: GlobalEtcBaseline) {
  if (baseline.baseline_type === 'production_window') return 'Default Production Window'
  if (baseline.baseline_type === 'finishing' && baseline.finishing_code) return etcDisplayValue(baseline.finishing_code)
  const match = etcTitlePrefixes.find(([prefix]) => baseline.baseline_code.startsWith(prefix))
  return match ? etcDisplayValue(baseline.baseline_code.slice(match[0].length)) : etcBaselineTitle(baseline.baseline_code)
}

const etcBaselineSummaryGridClass = 'sm:grid-cols-[minmax(0,1.6fr)_minmax(8rem,1fr)_minmax(7rem,.8fr)_minmax(5rem,auto)]'

function EtcBaselineRows({ baselines, manage }: { baselines: GlobalEtcBaseline[]; manage: (baseline: GlobalEtcBaseline) => void }) {
  return <div>
    <div className={`hidden gap-4 border-b border-slate-200 px-5 py-2 text-left text-xs font-semibold uppercase tracking-wide text-slate-400 sm:grid ${etcBaselineSummaryGridClass}`}><span>Baseline</span><span>Estimated duration</span><span>Status</span><span>Action</span></div>
    {baselines.map((baseline) => <div key={baseline.id} className={`grid gap-2 border-b border-slate-100 px-5 py-3 last:border-b-0 sm:items-center sm:gap-4 ${etcBaselineSummaryGridClass}`}><p className="text-sm font-medium text-slate-700">{etcBaselineShortTitle(baseline)}</p><p className="text-sm font-medium text-slate-700"><span className="mr-2 text-slate-400 sm:hidden">Duration:</span>{etcDurationSummary(baseline)}</p><div><span className="mr-2 text-sm text-slate-400 sm:hidden">Status:</span><EtcBaselineStatusBadge provisional={baseline.is_provisional} /></div><button type="button" onClick={() => manage(baseline)} className="min-h-9 justify-self-start rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none transition-colors hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Manage</button></div>)}
  </div>
}

function EtcBaselineEditor({ baseline, close }: { baseline: GlobalEtcBaseline; close: () => void }) {
  const metadata = [
    ['Selector', baseline.service_code ?? baseline.finishing_code ?? '—'],
    ['Baseline type', baseline.baseline_type],
    ['Calculation basis', baseline.calculation_basis],
    ['Queue lane', baseline.queue_lane],
    ['Calculation mode', baseline.calculation_mode],
  ]
  const selector = baseline.service_code ?? baseline.finishing_code ?? 'this configuration'
  return <aside aria-labelledby="etc-baseline-editor-title" className="rounded-xl border border-slate-200 bg-slate-50 p-4 shadow-sm sm:p-5 lg:sticky lg:top-24 lg:self-start">
    <div className="flex items-start justify-between gap-3"><div><div className="flex flex-wrap items-center gap-2"><h4 id="etc-baseline-editor-title" className="text-lg font-bold text-[#17365d]">{etcBaselineTitle(baseline.baseline_code)}</h4><EtcBaselineStatusBadge provisional={baseline.is_provisional} /></div><p className="mt-2 text-sm leading-6 text-slate-600">Configure the {etcDisplayValue(baseline.calculation_basis).toLowerCase()} estimate baseline for {etcDisplayValue(selector)}.</p></div><PanelCloseButton close={close} label="Close baseline editor" /></div>
    <ActionForm key={baseline.id} operation="etc" hidden={{ id: String(baseline.id) }} button="Replace baseline" className="mt-5">
      <fieldset><legend className="text-sm font-bold text-[#17365d]">Estimate Duration</legend><p className="mt-2 text-sm text-slate-500">Current duration <span className="ml-1 font-semibold text-slate-800">{etcDurationSummary(baseline)}</span></p><div className="mt-3 grid gap-3 min-[440px]:grid-cols-2"><Field name="minimum_duration_seconds" title="New minimum seconds" value={baseline.minimum_duration_seconds} placeholder="Enter minimum seconds" step="1" /><Field name="maximum_duration_seconds" title="New maximum seconds" value={baseline.maximum_duration_seconds} placeholder="Enter maximum seconds" step="1" /></div></fieldset>
      <div><Flag value={baseline.is_provisional} title="Baseline Status" /></div>
      <section className="border-t border-slate-200 pt-4" aria-labelledby="etc-technical-details-title"><h5 id="etc-technical-details-title" className="text-sm font-bold text-[#17365d]">Technical Details</h5><dl className="mt-3 grid gap-x-4 gap-y-3 text-sm min-[440px]:grid-cols-2">{metadata.map(([term, value]) => <div key={term}><dt className="text-xs font-semibold uppercase tracking-wide text-slate-400">{term}</dt><dd className="mt-1 font-medium text-slate-700">{value === '—' ? value : etcDisplayValue(value)}</dd></div>)}</dl></section>
      <div className="rounded-lg border border-blue-100 bg-blue-50 px-4 py-3 text-sm leading-6 text-blue-900">Replacing this baseline creates a new active version. Historical estimates are not recalculated.</div>
    </ActionForm>
  </aside>
}

function EtcBaselinesSection({ baselines }: { baselines: GlobalEtcBaseline[] }) {
  type GroupId = 'standard-services' | 'finishing' | 'production-window'
  const [selectedGroup, setSelectedGroup] = useState<GroupId>('standard-services')
  const [managedBaselineId, setManagedBaselineId] = useState<string | null>(null)
  const groups = [
    { id: 'standard-services', title: 'Standard Services', rows: baselines.filter((baseline) => baseline.baseline_type !== 'finishing' && baseline.baseline_type !== 'production_window') },
    { id: 'finishing', title: 'Finishing', rows: baselines.filter((baseline) => baseline.baseline_type === 'finishing') },
    { id: 'production-window', title: 'Production Window', rows: baselines.filter((baseline) => baseline.baseline_type === 'production_window') },
  ] satisfies Array<{ id: GroupId; title: string; rows: GlobalEtcBaseline[] }>
  const activeGroup = groups.find((group) => group.id === selectedGroup) ?? groups[0]
  const managedBaseline = activeGroup.rows.find((baseline) => baseline.id === managedBaselineId) ?? null
  const serviceGroups = [
    { code: 'book_binding', title: 'Book Binding' },
    { code: 'bw_print', title: 'B&W Print' },
    { code: 'colored_print', title: 'Colored Print' },
    { code: 'photo_print', title: 'Photo Print' },
  ].map((service) => ({ ...service, rows: activeGroup.rows.filter((baseline) => baseline.service_code === service.code) }))
  const selectGroup = (id: GroupId) => {
    setSelectedGroup(id)
    setManagedBaselineId(null)
  }
  const summary = selectedGroup === 'standard-services'
    ? <div className="space-y-4">{serviceGroups.map((service) => service.rows.length > 0 ? <section key={service.code} className="overflow-hidden rounded-xl border border-slate-200 bg-white" aria-labelledby={`etc-service-${service.code}`}><div className="flex items-center justify-between bg-slate-50 px-4 py-3"><h4 id={`etc-service-${service.code}`} className="font-bold text-[#17365d]">{service.title}</h4><span className="rounded-full bg-white px-2 py-0.5 text-xs font-semibold text-slate-600 ring-1 ring-inset ring-slate-200">{service.rows.length}</span></div><EtcBaselineRows baselines={service.rows} manage={(baseline) => setManagedBaselineId(baseline.id)} /></section> : null)}</div>
    : <section className="overflow-hidden rounded-xl border border-slate-200 bg-white" aria-labelledby={`etc-summary-${activeGroup.id}`}><div className="flex items-center justify-between bg-slate-50 px-4 py-3"><h4 id={`etc-summary-${activeGroup.id}`} className="font-bold text-[#17365d]">{selectedGroup === 'production-window' ? 'Tarpaulin Printing' : activeGroup.title}</h4><span className="rounded-full bg-white px-2 py-0.5 text-xs font-semibold text-slate-600 ring-1 ring-inset ring-slate-200">{activeGroup.rows.length}</span></div><EtcBaselineRows baselines={activeGroup.rows} manage={(baseline) => setManagedBaselineId(baseline.id)} /></section>
  return <Section id="etc" title="Global ETC Baselines" description="Review global estimate baselines used for future estimates. Replacements do not recalculate historical estimates.">
    <div role="tablist" aria-label="ETC baseline categories" className="mb-5 flex max-w-full gap-1 overflow-x-auto rounded-xl bg-slate-100 p-1">{groups.map((group) => <button key={group.id} type="button" role="tab" id={`etc-tab-${group.id}`} aria-selected={selectedGroup === group.id} aria-controls={`etc-panel-${group.id}`} onClick={() => selectGroup(group.id)} className={`min-h-10 shrink-0 rounded-lg px-4 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${selectedGroup === group.id ? 'bg-white text-[#17365d] shadow-sm' : 'text-slate-600 hover:bg-white/60 hover:text-[#17365d]'}`}>{group.title} <span className="ml-1 text-xs text-slate-500">({group.rows.length})</span></button>)}</div>
    <div id={`etc-panel-${activeGroup.id}`} role="tabpanel" aria-labelledby={`etc-tab-${activeGroup.id}`} className={`grid gap-5 ${managedBaseline ? 'lg:grid-cols-[minmax(0,1fr)_minmax(22rem,.72fr)]' : ''}`}><div className="min-w-0">{summary}</div>{managedBaseline ? <EtcBaselineEditor baseline={managedBaseline} close={() => setManagedBaselineId(null)} /> : null}</div>
  </Section>
}

function formatFileSize(bytes: number) {
  const megabytes = bytes / (1024 * 1024)
  if (Number.isInteger(megabytes)) return `${megabytes} MB`
  const kilobytes = bytes / 1024
  if (Number.isInteger(kilobytes)) return `${kilobytes} KB`
  return `${bytes.toLocaleString()} bytes`
}

function ServiceStatusBadge({ active }: { active: boolean }) {
  return <StatusBadge tone={active ? 'emerald' : 'slate'}>{active ? 'Active' : 'Inactive'}</StatusBadge>
}

function ServiceActivationAction({ service, onSuccess }: { service: ConfigService; onSuccess: () => void }) {
  const activateService = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess()
    return result
  }
  const [state, action, pending] = useActionState(activateService, initial)
  return <form action={action} className="text-right" aria-busy={pending}>
    <input type="hidden" name="operation" value="service" /><input type="hidden" name="code" value={service.code} /><input type="hidden" name="expected" value="false" /><input type="hidden" name="target" value="true" />
    <button type="submit" disabled={pending} className="min-h-10 w-full rounded-lg border border-teal-200 bg-white px-4 text-sm font-semibold text-teal-800 outline-none transition-colors hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:opacity-60">{pending ? 'Saving…' : 'Activate service'}</button>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-2">{state.message}</StatusNotice> : null}
  </form>
}

function ServiceDeactivationPanel({ service, onCancel, onSuccess }: { service: ConfigService; onCancel: () => void; onSuccess: () => void }) {
  const [confirmed, setConfirmed] = useState(false)
  const submitServiceState = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') {
      setConfirmed(false)
      onSuccess()
    }
    return result
  }
  const [state, action, pending] = useActionState(submitServiceState, initial)
  const cancelDeactivation = () => {
    setConfirmed(false)
    onCancel()
  }
  return <form action={action} className="mt-4 rounded-xl border border-red-200 bg-red-50/60 p-4" aria-busy={pending}>
    <input type="hidden" name="operation" value="service" /><input type="hidden" name="code" value={service.code} /><input type="hidden" name="expected" value="true" /><input type="hidden" name="target" value="false" />
    <h4 className="font-bold text-red-950">Deactivate {service.display_name}?</h4>
    <p className="mt-1 text-sm leading-6 text-red-900">New submissions and unlocked drafts will be blocked. Existing locked and historical orders will not be affected.</p>
    <label className="mt-3 flex cursor-pointer items-start gap-3 text-sm font-semibold leading-5 text-red-900"><input type="checkbox" name="confirmation" value="deactivate" checked={confirmed} onChange={(event) => setConfirmed(event.target.checked)} required className="mt-0.5 size-4 shrink-0 rounded border-red-300 accent-red-700 focus-visible:ring-2 focus-visible:ring-red-700 focus-visible:ring-offset-2" /><span>I understand and want to deactivate this service</span></label>
    <div className="mt-4 flex flex-wrap justify-end gap-3"><button type="button" onClick={cancelDeactivation} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button><button type="submit" disabled={!confirmed || pending} className={destructiveOutlineButtonClass}>{pending ? 'Saving…' : 'Deactivate service'}</button></div>
    {state.status !== 'idle' ? <StatusNotice tone={state.status === 'error' ? 'error' : 'success'} className="mt-3">{state.message}</StatusNotice> : null}
  </form>
}

function ServiceAvailabilitySection({ services }: { services: ConfigService[] }) {
  const [expandedServices, setExpandedServices] = useState<Record<string, boolean>>({})
  const [confirmingService, setConfirmingService] = useState<string | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)

  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])

  return <Section id="services" title="Service Availability">
    <p className="mb-4 text-sm leading-6 text-slate-600">Deactivation blocks new submissions and unlocked drafts from Proceed. Existing locked and historical records are preserved.</p>
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <div className="divide-y divide-slate-200 border-y border-slate-200">{services.map((service) => {
      const expanded = expandedServices[service.code] === true
      const acceptedFiles = service.allowed_extensions.map((extension) => extension.replace(/^\./, '').toUpperCase()).join(', ')
      const lane = service.queue_lane === 'standard' ? 'Standard lane' : 'Tarpaulin lane'
      const estimate = service.estimate_mode === 'queue_based' ? 'Queue-based estimate' : 'Production-window estimate'
      return <article key={service.code} className="py-5">
        <div className="grid min-h-16 gap-3 sm:grid-cols-[minmax(0,1fr)_auto] sm:items-center lg:grid-cols-[minmax(0,1fr)_10rem_8.5rem_11rem] lg:gap-4">
          <div className="min-w-0"><h3 className="font-bold text-[#17365d]">{service.display_name}</h3><p className="mt-1 text-sm text-slate-500">{lane} <span aria-hidden="true">·</span> {estimate}</p></div>
          <div className="flex flex-wrap items-center gap-2 sm:justify-end lg:justify-start"><ServiceStatusBadge active={service.is_active} /><Badge provisional={service.is_provisional} /></div>
          <button type="button" onClick={() => setExpandedServices((current) => ({ ...current, [service.code]: !expanded }))} aria-expanded={expanded} aria-controls={`service-details-${service.code}`} className="inline-flex min-h-10 w-full items-center justify-center gap-2 whitespace-nowrap rounded-lg px-3 text-xs font-medium text-teal-700 outline-none transition-colors hover:bg-teal-50 hover:text-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"><span className="whitespace-nowrap">{expanded ? 'Hide details' : 'View details'}</span><svg aria-hidden="true" viewBox="0 0 20 20" className={`size-4 shrink-0 fill-none stroke-current stroke-2 transition-transform ${expanded ? 'rotate-180' : ''}`} strokeLinecap="round" strokeLinejoin="round"><path d="m5 7.5 5 5 5-5" /></svg></button>
          <div>{service.is_active ? <button type="button" onClick={() => { setFeedback(null); setConfirmingService(service.code) }} className={`${destructiveOutlineButtonClass} w-full`}>Deactivate service</button> : <ServiceActivationAction service={service} onSuccess={() => setFeedback(`${service.display_name} activated successfully.`)} />}</div>
        </div>
        {confirmingService === service.code ? <ServiceDeactivationPanel service={service} onCancel={() => setConfirmingService(null)} onSuccess={() => { setConfirmingService(null); setFeedback(`${service.display_name} deactivated successfully.`) }} /> : null}
        {expanded ? <div id={`service-details-${service.code}`} className="mt-4 bg-slate-50 px-4 py-4 sm:px-5">
          <div className="grid gap-5 md:grid-cols-[minmax(0,1fr)_1px_minmax(0,1fr)] md:gap-8">
            <div><h4 className="text-sm font-bold text-[#17365d]">Availability</h4><dl className="mt-2.5 space-y-1.5 text-sm"><div className="flex justify-between gap-4"><dt className="text-slate-500">Registered customers</dt><dd className="font-semibold text-slate-700">{service.allows_registered_orders ? 'Available' : 'Not available'}</dd></div><div className="flex justify-between gap-4"><dt className="text-slate-500">Walk-in customers</dt><dd className="font-semibold text-slate-700">{service.allows_walk_in_orders ? 'Available' : 'Not available'}</dd></div><div className="flex justify-between gap-4"><dt className="text-slate-500">AFA</dt><dd className="font-semibold text-slate-700">{service.requires_afa ? 'Enabled' : 'Disabled'}</dd></div></dl></div>
            <div aria-hidden="true" className="hidden w-px self-stretch bg-slate-200 md:block" />
            <div><h4 className="text-sm font-bold text-[#17365d]">File requirements</h4><dl className="mt-2.5 space-y-1.5 text-sm"><div className="flex justify-between gap-4"><dt className="text-slate-500">Maximum files</dt><dd className="font-semibold text-slate-700">{service.maximum_files}</dd></div><div className="flex justify-between gap-4"><dt className="text-slate-500">Maximum file size</dt><dd className="font-semibold text-slate-700">{formatFileSize(service.maximum_file_size_bytes)}</dd></div><div className="flex justify-between gap-4"><dt className="text-slate-500">Accepted files</dt><dd className="text-right font-semibold text-slate-700">{acceptedFiles}</dd></div></dl></div>
          </div>
        </div> : null}
      </article>
    })}</div>
  </Section>
}

function MatrixFields({ axis, rows }: { axis: 'material_id' | 'size_id'; rows: ConfigurationRow[] }) {
  const [rates, setRates] = useState<Record<string, { amount: string; is_provisional: boolean }>>({})
  return <fieldset className="space-y-2 rounded-lg border border-slate-200 p-3">
    <legend className="px-1 text-sm font-semibold text-slate-700">Complete active {axis === 'material_id' ? 'material' : 'size'} rate matrix</legend>
    {rows.map((row) => <div key={String(row.id)} className="grid gap-2 sm:grid-cols-[minmax(0,1fr)_8rem_9rem] sm:items-end">
      <span className="text-sm font-medium text-slate-700">{label(row.display_name ?? row.display_label ?? row.code)}</span>
      <label className="text-sm text-slate-700">Amount
        <input type="number" min="0.01" step="0.01" required value={rates[String(row.id)]?.amount ?? ''} onChange={(event) => setRates((current) => ({ ...current, [String(row.id)]: { amount: event.target.value, is_provisional: current[String(row.id)]?.is_provisional ?? true } }))} className={`mt-1 ${fieldClass}`} />
      </label>
      <label className="text-sm text-slate-700">State
        <span className="relative mt-1 block"><select value={String(rates[String(row.id)]?.is_provisional ?? true)} onChange={(event) => setRates((current) => ({ ...current, [String(row.id)]: { amount: current[String(row.id)]?.amount ?? '', is_provisional: event.target.value === 'true' } }))} className={`${fieldClass} appearance-none pr-10`}><option value="true">Provisional</option><option value="false">Approved</option></select><SelectChevron /></span>
      </label>
    </div>)}
    <input type="hidden" name="rates" value={JSON.stringify(rows.map((row) => ({ [axis]: String(row.id), amount: Number(rates[String(row.id)]?.amount ?? ''), is_provisional: rates[String(row.id)]?.is_provisional ?? true })))} />
  </fieldset>
}

function documentPaperSize(value: DocumentRate['paper_size']) {
  if (!value) return '—'
  if (value === 'a4' || value === 'a5') return value.toUpperCase()
  return value.charAt(0).toUpperCase() + value.slice(1)
}

function coverageRule(tier: CoverageTier) {
  if (tier.minimum_coverage_pct !== null && tier.maximum_coverage_pct !== null) return `${tier.minimum_coverage_pct}–${tier.maximum_coverage_pct}% coverage`
  if (tier.trigger_type === 'blank_content') return 'Blank content'
  if (tier.trigger_type === 'graphic_presence') return 'Graphic content classification'
  if (tier.trigger_type === 'minimum_text') return 'Minimum text classification'
  return label(tier.trigger_type)
}

const bwVisualDescriptions: Record<string, string> = {
  bw_visual_quarter: '8.58–13.29% visual coverage',
  bw_visual_medium: '13.30–19.95% visual coverage',
  bw_visual_whole: '19.96–100% visual coverage',
  bw_visual_low: 'Colored Print monochrome compatibility · 30–49.99% visual coverage',
  bw_visual_high: 'Colored Print monochrome compatibility · 50–100% visual coverage',
  bw_logo: 'Fixed confirmed-logo surcharge for mixed-content pages',
}

const bwVisualNames: Record<string, string> = {
  bw_visual_quarter: 'Quarter Visual',
  bw_visual_medium: 'Medium Visual',
  bw_visual_whole: 'Whole Visual',
}

function standardRateName(tier: CoverageTier | undefined) {
  if (!tier) return '—'
  return bwVisualNames[tier.tier_code] ?? tier.display_name
}

function standardRateDescription(tier: CoverageTier | undefined) {
  if (!tier) return '—'
  if (tier.tier_code === 'bw_blank') return 'Blank page/content'
  return bwVisualDescriptions[tier.tier_code] ?? coverageRule(tier)
}

function StandardRateStatus({ fixed, provisional }: { fixed: boolean; provisional: boolean }) {
  return <StatusBadge tone={fixed ? 'slate' : provisional ? 'amber' : 'emerald'}>{fixed ? 'Fixed' : provisional ? 'Provisional' : 'Approved'}</StatusBadge>
}

function StandardRateEditor({ rate, rateName, onCancel, onSuccess }: { rate: DocumentRate; rateName: string; onCancel: () => void; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const [confirmation, setConfirmation] = useState({ amount: '', provisional: rate.is_provisional })
  const replaceRate = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${rateName} rate replaced successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(replaceRate, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    const formData = new FormData(event.currentTarget)
    setConfirmation({ amount: String(formData.get('amount') ?? ''), provisional: formData.get('is_provisional') === 'true' })
    dialogRef.current?.showModal()
  }
  const confirmReplacement = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }

  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="rounded-lg bg-slate-50 p-4 sm:p-5" aria-busy={pending}>
    <input type="hidden" name="operation" value="document_rate" />
    <input type="hidden" name="id" value={rate.id} />
    <div className="grid gap-3 sm:grid-cols-2">
      <Field name="amount" title="New amount (PHP)" value={rate.amount} placeholder="Enter new amount" step="0.01" />
      <Flag value={rate.is_provisional} />
    </div>
    <p className="mt-3 text-sm leading-6 text-slate-500">Replacing this rate creates a new active rate while preserving the previous rate.</p>
    <div className="mt-4 flex flex-wrap justify-end gap-3">
      <button type="button" onClick={onCancel} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none transition-colors hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button>
      <button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Replace rate'}</button>
    </div>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <dialog ref={dialogRef} aria-labelledby={`replace-rate-title-${rate.id}`} aria-describedby={`replace-rate-description-${rate.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(28rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60">
      <div className="p-5 sm:p-6"><h3 id={`replace-rate-title-${rate.id}`} className="text-lg font-extrabold text-[#17365d]">Replace rate?</h3><p className="mt-3 font-semibold text-slate-800">{rateName}</p><p className="mt-1 text-sm text-slate-600">PHP {Number(rate.amount).toFixed(2)} <span aria-hidden="true">→</span> PHP {Number(confirmation.amount).toFixed(2)}</p><p className="mt-1 text-sm text-slate-600">Status: {confirmation.provisional ? 'Provisional' : 'Approved'}</p><p id={`replace-rate-description-${rate.id}`} className="mt-4 text-sm leading-6 text-slate-500">Replacing this rate will create a new active rate while preserving the previous rate.</p></div>
      <div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmReplacement} disabled={pending} className={buttonClass}>Replace rate</button></div>
    </dialog>
  </form>
}

function StandardPricingServiceCard({ code, tiers, rates, searchQuery, editingRateId, onEdit, onCancel, onSuccess }: {
  code: 'bw_print' | 'colored_print'
  tiers: CoverageTier[]
  rates: DocumentRate[]
  searchQuery: string
  editingRateId: string | null
  onEdit: (id: string) => void
  onCancel: () => void
  onSuccess: (message: string) => void
}) {
  type RateFilter = 'all' | 'base' | 'visual' | 'compatibility' | 'minimum' | 'quarter' | 'medium' | 'whole'
  const [rateFilter, setRateFilter] = useState<RateFilter>('all')
  const [amountSort, setAmountSort] = useState<'default' | 'ascending' | 'descending'>('default')
  const tierById = new Map(tiers.map((tier) => [tier.id, tier]))
  const title = code === 'bw_print' ? 'B&W Print' : 'Colored Print'
  const fixedTierCodes = new Set(['bw_blank', 'bw_logo', 'colored_blank'])

  const showPaperSize = code === 'colored_print'
  const columnCount = showPaperSize ? 5 : 4
  const bwRateCategories = {
    base: new Set(['bw_blank', 'bw_minimum', 'bw_quarter', 'bw_half', 'bw_whole']),
    visual: new Set(['bw_visual_quarter', 'bw_visual_medium', 'bw_visual_whole']),
    compatibility: new Set(['bw_visual_low', 'bw_visual_high', 'bw_logo']),
  }
  const coloredRateCategories = {
    minimum: new Set(['colored_minimum']),
    quarter: new Set(['colored_quarter']),
    medium: new Set(['colored_medium']),
    whole: new Set(['colored_whole']),
  }
  const categoryRates = rateFilter === 'all' ? rates : rates.filter((rate) => {
    const tierCode = tierById.get(rate.coverage_tier_id)?.tier_code ?? ''
    if (code === 'bw_print' && rateFilter in bwRateCategories) return bwRateCategories[rateFilter as keyof typeof bwRateCategories].has(tierCode)
    if (code === 'colored_print' && rateFilter in coloredRateCategories) return coloredRateCategories[rateFilter as keyof typeof coloredRateCategories].has(tierCode)
    return false
  })
  const normalizedSearch = searchQuery.trim().toLocaleLowerCase()
  const searchedRates = normalizedSearch ? categoryRates.filter((rate) => {
    const tier = tierById.get(rate.coverage_tier_id)
    const fixed = fixedTierCodes.has(tier?.tier_code ?? '')
    const amount = Number(rate.amount)
    const status = fixed ? 'Fixed' : rate.is_provisional ? 'Provisional' : 'Approved'
    return [standardRateName(tier), standardRateDescription(tier), documentPaperSize(rate.paper_size), `PHP ${amount.toFixed(2)}`, amount.toFixed(2), String(amount), status]
      .some((value) => value.toLocaleLowerCase().includes(normalizedSearch))
  }) : categoryRates
  const visibleRates = amountSort === 'default' ? searchedRates : [...searchedRates].sort((left, right) => {
    const difference = Number(left.amount) - Number(right.amount)
    return amountSort === 'ascending' ? difference : -difference
  })
  const cycleAmountSort = () => setAmountSort((current) => current === 'default' ? 'ascending' : current === 'ascending' ? 'descending' : 'default')
  const selectRateFilter = (filter: RateFilter) => {
    setRateFilter(filter)
    onCancel()
  }
  const rateFilters: ReadonlyArray<readonly [RateFilter, string]> = code === 'bw_print' ? [
    ['all', 'All'],
    ['base', 'Base Page'],
    ['visual', 'Visual Surcharges'],
    ['compatibility', 'Compatibility'],
  ] : [
    ['all', 'All'],
    ['minimum', 'Minimum'],
    ['quarter', 'Quarter'],
    ['medium', 'Medium'],
    ['whole', 'Whole'],
  ]

  return <article id={`standard-pricing-panel-${code}`} role="tabpanel" className="overflow-hidden rounded-xl border border-slate-200 bg-white">
    <div className="p-4 sm:p-5"><h3 className="font-bold text-[#17365d]">{title}</h3><p className="mt-1 text-sm text-slate-500">Standard document printing rates.</p><div aria-label={`${title} rate type`} className="mt-4 flex flex-wrap gap-2">{rateFilters.map(([value, text]) => <button key={value} type="button" aria-pressed={rateFilter === value} onClick={() => selectRateFilter(value)} className={`min-h-8 rounded-full px-3 py-1 text-xs font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${rateFilter === value ? 'bg-teal-100 text-teal-800' : 'bg-slate-100 text-slate-600 hover:bg-slate-200 hover:text-slate-800'}`}>{text}</button>)}</div></div>
    <div className="overflow-x-auto">
      <table className={`${showPaperSize ? 'min-w-[46rem]' : 'min-w-[38rem]'} w-full border-collapse text-left text-sm`}>
        <thead className="bg-slate-50 text-xs font-semibold text-slate-500"><tr><th scope="col" className="px-4 py-3 sm:px-5">Rate / Coverage Tier</th>{showPaperSize ? <th scope="col" className="px-4 py-3">Paper Size</th> : null}<th scope="col" aria-sort={amountSort === 'default' ? 'none' : amountSort} className="px-4 py-3"><button type="button" onClick={cycleAmountSort} aria-label={`Sort Current Amount; currently ${amountSort}`} className="inline-flex items-center gap-1.5 rounded-sm text-left outline-none hover:text-slate-700 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"><span>Current Amount</span><svg aria-hidden="true" viewBox="0 0 16 16" className="size-3.5 shrink-0 fill-none stroke-current stroke-[1.5]" strokeLinecap="round" strokeLinejoin="round">{amountSort === 'ascending' ? <path d="m4.5 10 3.5-4 3.5 4" /> : amountSort === 'descending' ? <path d="m4.5 6 3.5 4 3.5-4" /> : <><path d="m4.5 6.5 3.5-3 3.5 3" /><path d="m4.5 9.5 3.5 3 3.5-3" /></>}</svg></button></th><th scope="col" className="px-4 py-3">Status</th><th scope="col" className="px-4 py-3 text-right sm:px-5">Action</th></tr></thead>
        <tbody className="divide-y divide-slate-200">{visibleRates.map((rate) => {
          const tier = tierById.get(rate.coverage_tier_id)
          const fixed = fixedTierCodes.has(tier?.tier_code ?? '')
          const editing = editingRateId === rate.id
          return <Fragment key={rate.id}><tr className="align-top">
              <td className="px-4 py-3.5 sm:px-5"><p className="font-semibold text-slate-800">{standardRateName(tier)}</p><p className="mt-0.5 text-xs text-slate-500">{standardRateDescription(tier)}</p></td>
              {showPaperSize ? <td className="px-4 py-3.5 font-medium text-slate-700">{documentPaperSize(rate.paper_size)}</td> : null}
              <td className="px-4 py-3.5 whitespace-nowrap font-semibold text-slate-800">PHP {Number(rate.amount).toFixed(2)}</td>
              <td className="px-4 py-3.5"><StandardRateStatus fixed={fixed} provisional={rate.is_provisional} /></td>
              <td className="px-4 py-3.5 text-right sm:px-5">{fixed ? <span className="text-slate-400" aria-label="No action available">—</span> : <button type="button" onClick={() => onEdit(rate.id)} aria-expanded={editing} className="min-h-9 rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none transition-colors hover:bg-teal-50 hover:text-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Edit</button>}</td>
            </tr>
            {editing ? <tr><td colSpan={columnCount} className="px-6 py-4 sm:px-8 sm:py-5"><StandardRateEditor rate={rate} rateName={standardRateName(tier)} onCancel={onCancel} onSuccess={onSuccess} /></td></tr> : null}
          </Fragment>
        })}{visibleRates.length === 0 ? <tr><td colSpan={columnCount} className="px-4 py-8 text-center text-sm text-slate-500 sm:px-5">No rates match your search.</td></tr> : null}</tbody>
      </table>
    </div>
  </article>
}

function StandardPricingSection({ tiers, rates }: { tiers: CoverageTier[]; rates: DocumentRate[] }) {
  const [selectedService, setSelectedService] = useState<'bw_print' | 'colored_print'>('bw_print')
  const [searchQuery, setSearchQuery] = useState('')
  const [editingRateId, setEditingRateId] = useState<string | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  const selectService = (service: 'bw_print' | 'colored_print') => {
    setSelectedService(service)
    setSearchQuery('')
    setEditingRateId(null)
  }
  const searchRates = (value: string) => {
    setSearchQuery(value)
    setEditingRateId(null)
  }
  return <Section id="pricing" title="Standard Pricing" description="Manage B&W and colored printing rates used for future or unlocked submissions.">
    <div className="mb-5 flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between"><div role="tablist" aria-label="Standard Pricing service" className="inline-flex self-start rounded-lg bg-slate-100 p-1">{(['bw_print', 'colored_print'] as const).map((service) => <button key={service} type="button" role="tab" aria-selected={selectedService === service} aria-controls={`standard-pricing-panel-${service}`} onClick={() => selectService(service)} className={`min-h-10 rounded-md px-4 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${selectedService === service ? 'bg-white text-[#17365d] shadow-sm' : 'text-slate-600 hover:text-slate-900'}`}>{service === 'bw_print' ? 'B&W Print' : 'Colored Print'}</button>)}</div><label className="relative block w-full sm:w-64"><span className="sr-only">Search rates</span><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-400 stroke-2" strokeLinecap="round"><circle cx="8.5" cy="8.5" r="5.5" /><path d="m13 13 4 4" /></svg><input type="search" value={searchQuery} onChange={(event) => searchRates(event.target.value)} placeholder="Search rates..." className="min-h-10 w-full rounded-lg border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 outline-none placeholder:text-slate-400 focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700" /></label></div>
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <StandardPricingServiceCard key={selectedService} code={selectedService} tiers={tiers.filter((tier) => tier.service_code === selectedService)} rates={rates.filter((rate) => rate.service_code === selectedService)} searchQuery={searchQuery} editingRateId={editingRateId} onEdit={(id) => { setFeedback(null); setEditingRateId(id) }} onCancel={() => setEditingRateId(null)} onSuccess={(message) => { setEditingRateId(null); setFeedback(message) }} />
  </Section>
}

function bookPaperName(paperSize: BookBindingRate['paper_size']) {
  return paperSize === 'a4' ? 'A4' : paperSize.charAt(0).toUpperCase() + paperSize.slice(1)
}

function BookBindingRuleEditor({ rule, onCancel, onSuccess }: { rule: BookBindingRate; onCancel: () => void; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const [confirmation, setConfirmation] = useState<Record<string, string>>({})
  const replaceRule = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${bookPaperName(rule.paper_size)} Paper rule updated successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(replaceRule, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    const formData = new FormData(event.currentTarget)
    setConfirmation(Object.fromEntries([...formData.entries()].filter(([, value]) => typeof value === 'string')) as Record<string, string>)
    dialogRef.current?.showModal()
  }
  const confirmReplacement = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }
  const changes = [
    ['Base page limit', `${rule.base_page_limit} pages`, confirmation.base_page_limit ? `${confirmation.base_page_limit} pages` : ''],
    ['Base amount', `PHP ${Number(rule.base_amount).toFixed(2)}`, confirmation.base_amount ? `PHP ${Number(confirmation.base_amount).toFixed(2)}` : ''],
    ['Block size', `${rule.additional_block_pages} pages`, confirmation.additional_block_pages ? `${confirmation.additional_block_pages} pages` : ''],
    ['Additional block amount', `PHP ${Number(rule.additional_block_amount).toFixed(2)}`, confirmation.additional_block_amount ? `PHP ${Number(confirmation.additional_block_amount).toFixed(2)}` : ''],
    ['Partial block policy', rule.partial_block_policy === 'started_block' ? 'Started block' : 'Completed block', confirmation.partial_block_policy === 'started_block' ? 'Started block' : confirmation.partial_block_policy === 'completed_block' ? 'Completed block' : ''],
    ['Title line threshold', `${rule.title_line_threshold} lines`, confirmation.title_line_threshold ? `${confirmation.title_line_threshold} lines` : ''],
    ['Name count threshold', `${rule.name_count_threshold} names`, confirmation.name_count_threshold ? `${confirmation.name_count_threshold} names` : ''],
    ['Cover surcharge', `PHP ${Number(rule.cover_surcharge_amount).toFixed(2)}`, confirmation.cover_surcharge_amount ? `PHP ${Number(confirmation.cover_surcharge_amount).toFixed(2)}` : ''],
    ['Provisional state', rule.is_provisional ? 'Provisional' : 'Approved', confirmation.is_provisional === 'true' ? 'Provisional' : confirmation.is_provisional === 'false' ? 'Approved' : ''],
  ].filter(([, current, next]) => next && current !== next)

  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="space-y-5" aria-busy={pending}>
    <input type="hidden" name="operation" value="book_rate" /><input type="hidden" name="id" value={rule.id} />
    <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
      <fieldset className="space-y-3 rounded-lg bg-white/70 p-4"><legend className="px-1 text-sm font-bold text-[#17365d]">Base Pricing</legend><Field name="base_page_limit" title="Base page limit" value={rule.base_page_limit} step="1" /><Field name="base_amount" title="Base amount (PHP)" value={rule.base_amount} step="0.01" /></fieldset>
      <fieldset className="space-y-3 rounded-lg bg-white/70 p-4"><legend className="px-1 text-sm font-bold text-[#17365d]">Additional Pages</legend><Field name="additional_block_pages" title="Block size (pages)" value={rule.additional_block_pages} step="1" /><Field name="additional_block_amount" title="Additional block amount (PHP)" value={rule.additional_block_amount} step="0.01" /><label className="block text-sm font-medium text-slate-700">Partial block policy<span className="relative mt-1 block"><select name="partial_block_policy" defaultValue={rule.partial_block_policy} className={`${fieldClass} appearance-none pr-10`}><option value="started_block">Started block</option><option value="completed_block">Completed block</option></select><SelectChevron /></span><span className="mt-1.5 block text-xs leading-5 text-slate-500">Started block charges any partial block; completed block charges only complete blocks.</span></label></fieldset>
      <fieldset className="space-y-3 rounded-lg bg-white/70 p-4"><legend className="px-1 text-sm font-bold text-[#17365d]">Cover Surcharge</legend><Field name="title_line_threshold" title="Title line threshold" value={rule.title_line_threshold} step="1" /><Field name="name_count_threshold" title="Name count threshold" value={rule.name_count_threshold} step="1" /><Field name="cover_surcharge_amount" title="Cover surcharge (PHP)" value={rule.cover_surcharge_amount} step="0.01" /><div className="border-t border-slate-200 pt-3"><h4 className="mb-2 text-sm font-bold text-[#17365d]">Rule Status</h4><Flag value={rule.is_provisional} /></div></fieldset>
    </div>
    <div className="flex flex-wrap justify-end gap-3"><button type="button" onClick={onCancel} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Replace rule'}</button></div>
    {state.status === 'error' ? <StatusNotice tone="error">{state.message}</StatusNotice> : null}
    <dialog ref={dialogRef} aria-labelledby={`replace-book-rule-${rule.id}`} aria-describedby={`replace-book-rule-description-${rule.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(38rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><div className="flex items-start justify-between gap-4"><h3 id={`replace-book-rule-${rule.id}`} className="text-lg font-extrabold text-[#17365d]">Replace {bookPaperName(rule.paper_size)} Paper rule?</h3><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} aria-label="Close confirmation" className="-mr-1 -mt-1 flex size-9 shrink-0 items-center justify-center rounded-lg text-xl leading-none text-slate-500 outline-none hover:bg-slate-100 hover:text-slate-800 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">×</button></div><p className="mt-4 rounded-lg bg-amber-50 px-3 py-2.5 text-sm leading-6 text-amber-900">You’re about to replace the current {bookPaperName(rule.paper_size)} Paper Book Binding rule with these values.</p>{changes.length > 0 ? <dl className="mt-4 space-y-2 rounded-lg bg-slate-50 p-4">{changes.map(([field, current, next]) => <div key={field} className="grid gap-1 text-sm sm:grid-cols-[10.5rem_minmax(0,1fr)]"><dt className="font-medium text-slate-600">{field}</dt><dd className="font-medium text-slate-800">{current} <span className="mx-1 text-slate-400" aria-hidden="true">→</span> {next}</dd></div>)}</dl> : <p className="mt-4 rounded-lg bg-slate-50 p-4 text-sm text-slate-600">No values were changed. Confirming will still create a replacement version.</p>}<p id={`replace-book-rule-description-${rule.id}`} className="mt-4 text-sm leading-6 text-slate-500">This will create a new active rule while preserving the previous rule for historical records.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmReplacement} disabled={pending} className={buttonClass}>Replace rule</button></div></dialog>
  </form>
}

function BookBindingRulesSection({ rules }: { rules: BookBindingRate[] }) {
  const orderedRules = [...rules].sort((left, right) => ['short', 'a4', 'long'].indexOf(left.paper_size) - ['short', 'a4', 'long'].indexOf(right.paper_size))
  const [selectedPaper, setSelectedPaper] = useState<BookBindingRate['paper_size'] | null>(orderedRules[0]?.paper_size ?? null)
  const [editing, setEditing] = useState(false)
  const [feedback, setFeedback] = useState<string | null>(null)
  const selectedRule = orderedRules.find((rule) => rule.paper_size === selectedPaper) ?? orderedRules[0]
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  const selectPaper = (paperSize: BookBindingRate['paper_size']) => {
    setSelectedPaper(paperSize)
    setEditing(false)
    setFeedback(null)
  }

  return <Section id="book" title="Book Binding Rules" description="Changes apply to future and unlocked calculations only.">
    <div role="tablist" aria-label="Book Binding paper size" className="mb-5 inline-flex rounded-lg bg-slate-100 p-1">{orderedRules.map((rule) => <button key={rule.paper_size} type="button" role="tab" aria-selected={selectedRule?.paper_size === rule.paper_size} aria-controls={`book-rule-${rule.paper_size}`} onClick={() => selectPaper(rule.paper_size)} className={`min-h-10 rounded-md px-4 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${selectedRule?.paper_size === rule.paper_size ? 'bg-white text-[#17365d] shadow-sm' : 'text-slate-600 hover:text-slate-900'}`}>{bookPaperName(rule.paper_size)}</button>)}</div>
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    {selectedRule ? <article id={`book-rule-${selectedRule.paper_size}`} role="tabpanel" className="rounded-xl border border-slate-200 bg-white p-4 sm:p-5">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between"><div className="flex flex-wrap items-center gap-2"><h3 className="font-bold text-[#17365d]">{bookPaperName(selectedRule.paper_size)} Paper</h3><StandardRateStatus fixed={false} provisional={selectedRule.is_provisional} /></div>{!editing ? <button type="button" onClick={() => { setFeedback(null); setEditing(true) }} className="min-h-10 self-start rounded-lg px-4 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 sm:self-auto">Edit rule</button> : null}</div>
      {editing ? <><p className="mt-2 text-sm leading-6 text-slate-500">Edit the rule details. Changes will create a new active rule while preserving the previous one.</p><div className="mt-4 rounded-lg bg-slate-50 p-4 sm:p-5"><BookBindingRuleEditor key={selectedRule.id} rule={selectedRule} onCancel={() => setEditing(false)} onSuccess={(message) => { setEditing(false); setFeedback(message) }} /></div></> : <div className="mt-4 grid border-t border-slate-200 pt-4 md:grid-cols-2 lg:grid-cols-3">
        <div className="pb-4 md:pr-5 lg:pb-0"><h4 className="text-sm font-bold text-[#17365d]">Base Pricing</h4><dl className="mt-2 space-y-1 text-sm"><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Base page limit</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">{selectedRule.base_page_limit} pages</dd></div><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Base amount</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">PHP {Number(selectedRule.base_amount).toFixed(2)}</dd></div></dl></div>
        <div className="border-t border-slate-200 py-4 md:border-l md:border-t-0 md:py-0 md:pl-5 lg:px-5"><h4 className="text-sm font-bold text-[#17365d]">Additional Pages</h4><dl className="mt-2 space-y-1 text-sm"><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Block size</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">{selectedRule.additional_block_pages} pages</dd></div><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Additional block amount</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">PHP {Number(selectedRule.additional_block_amount).toFixed(2)}</dd></div><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Partial block policy</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">{selectedRule.partial_block_policy === 'started_block' ? 'Started block' : 'Completed block'}</dd></div></dl></div>
        <div className="border-t border-slate-200 pt-4 md:col-span-2 md:mt-4 lg:col-span-1 lg:mt-0 lg:border-l lg:border-t-0 lg:pl-5 lg:pt-0"><h4 className="text-sm font-bold text-[#17365d]">Cover Surcharge</h4><dl className="mt-2 space-y-1 text-sm"><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Title line threshold</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">{selectedRule.title_line_threshold} lines</dd></div><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Name count threshold</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">{selectedRule.name_count_threshold} names</dd></div><div className="grid min-h-7 grid-cols-[minmax(0,1fr)_auto] items-baseline gap-x-3 py-1"><dt className="text-slate-500">Cover surcharge</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">PHP {Number(selectedRule.cover_surcharge_amount).toFixed(2)}</dd></div></dl></div>
      </div>}
    </article> : <p className="text-sm text-slate-500">No active Book Binding rules are available.</p>}
  </Section>
}

type PhotoView = 'options' | 'rates'
type PhotoCategoryFilter = 'all' | PhotoOption['category']
type PhotoRateFilter = 'all' | 'package' | 'loose_print'
type PhotoAmountSort = 'ascending' | 'descending'

function PhotoStatusBadge({ provisional }: { provisional: boolean }) {
  return <StatusBadge tone={provisional ? 'amber' : 'emerald'}>{provisional ? 'Provisional' : 'Approved'}</StatusBadge>
}

function photoCategoryLabel(category: PhotoOption['category']) {
  if (category === 'package') return 'Package'
  if (category === 'loose_print') return 'Loose Print'
  return 'Display Only'
}

function photoMaterialLabel(material: PhotoRate['material'] | PhotoOption['default_material']) {
  if (!material) return '—'
  return material.charAt(0).toUpperCase() + material.slice(1)
}

const photoConfigurationLabels: Record<string, string> = {
  add_ons: 'Available Add-ons',
  components: 'Included Pieces',
  dimensions: 'Dimensions',
  material_display_name: 'Material',
  per_piece_seconds: 'Time per Piece',
  per_set_seconds: 'Time per Package Set',
  preparation_seconds: 'Preparation Time',
  white_background_required: 'White Background Required',
}

function photoConfigurationLabel(field: string) {
  return photoConfigurationLabels[field] ?? field.split('_').map((word) => word.charAt(0).toUpperCase() + word.slice(1)).join(' ')
}

function PhotoDetail({ title, children }: { title: string; children: React.ReactNode }) {
  return <div><dt className="text-xs font-medium text-slate-500">{title}</dt><dd className="mt-1 text-sm font-semibold text-slate-800">{children}</dd></div>
}

function PhotoDetailGroup({ title, children, className = '' }: { title: string; children: React.ReactNode; className?: string }) {
  return <section className={`min-w-0 md:border-l md:border-slate-200 md:pl-5 first:md:border-l-0 first:md:pl-0 ${className}`}><h4 className="text-xs font-bold uppercase tracking-[0.08em] text-[#17365d]">{title}</h4>{children}</section>
}

function PhotoOptionDetails({ option, v5 }: { option: PhotoOption; v5: boolean }) {
  const configuration = option.configuration
  const components = Array.isArray(configuration.components) ? configuration.components : []
  const addOns = typeof configuration.add_ons === 'object' && configuration.add_ons !== null && !Array.isArray(configuration.add_ons) ? Object.entries(configuration.add_ons as Record<string, unknown>) : []
  const hasPrintDetails = configuration.dimensions !== undefined || components.length > 0 || configuration.material_display_name !== undefined || option.default_material !== null
  const hasProcessing = configuration.preparation_seconds !== undefined || configuration.per_piece_seconds !== undefined || configuration.per_set_seconds !== undefined
  const isPackage = option.category === 'package'
  const hasRequirements = !isPackage && configuration.white_background_required !== undefined
  const knownFields = new Set(Object.keys(photoConfigurationLabels))
  const additionalDetails = Object.entries(configuration).filter(([field]) => !knownFields.has(field))
  const value = (field: string, detail: unknown) => {
    if (typeof detail === 'boolean') return detail ? 'Yes' : 'No'
    if (field.endsWith('_seconds') && typeof detail === 'number') return `${detail} seconds`
    if (detail === null || detail === undefined || detail === '') return '—'
    return typeof detail === 'object' ? JSON.stringify(detail) : String(detail)
  }

  return <div className="border-t border-slate-200 bg-slate-50/80 px-4 py-4 sm:px-5">
    <div className={`grid gap-5 md:grid-cols-2 ${isPackage ? 'xl:grid-cols-3' : 'xl:grid-cols-4'}`}>
      {hasPrintDetails || (isPackage && hasProcessing) ? <PhotoDetailGroup title={isPackage ? 'Package Details' : 'Print Details'}><dl className="mt-3 space-y-3">{configuration.dimensions !== undefined ? <PhotoDetail title="Dimensions">{value('dimensions', configuration.dimensions)}</PhotoDetail> : null}{components.length > 0 ? <PhotoDetail title="Included Pieces"><ul className="space-y-1">{components.map((component, index) => { const item = typeof component === 'object' && component !== null ? component as Record<string, unknown> : {}; return <li key={`${String(item.size_code ?? index)}-${index}`}>{String(item.display_name ?? item.size_code ?? '—')} · {String(item.quantity ?? '—')} pieces</li> })}</ul></PhotoDetail> : null}{configuration.material_display_name !== undefined || option.default_material !== null ? <PhotoDetail title="Material">{configuration.material_display_name !== undefined ? value('material_display_name', configuration.material_display_name) : photoMaterialLabel(option.default_material)}</PhotoDetail> : null}{isPackage ? <>{configuration.preparation_seconds !== undefined ? <PhotoDetail title="Preparation Time">{value('preparation_seconds', configuration.preparation_seconds)}</PhotoDetail> : null}{configuration.per_set_seconds !== undefined ? <PhotoDetail title="Time per Package Set">{value('per_set_seconds', configuration.per_set_seconds)}</PhotoDetail> : null}</> : null}</dl></PhotoDetailGroup> : null}
      <PhotoDetailGroup title="Availability"><div className="mt-3 flex flex-wrap gap-2"><StatusBadge tone={option.is_orderable ? 'teal' : 'slate'}>{option.is_orderable ? 'Orderable' : 'Display only'}</StatusBadge><StatusBadge tone={option.is_active ? 'emerald' : 'slate'}>{option.is_active ? 'Active' : 'Inactive'}</StatusBadge></div></PhotoDetailGroup>
      {hasProcessing ? <PhotoDetailGroup title="Processing">{v5 && option.is_orderable ? <ActionForm operation="photo_etc" hidden={{ id: option.id, expected: JSON.stringify(configuration), mode: option.category }} button="Save Photo ETC"><Field name="print_seconds" title={option.category === 'package' ? 'Print seconds per package set' : 'Print seconds per piece'} value={option.category === 'package' ? configuration.per_set_seconds : configuration.per_piece_seconds} step="1" />{option.category === 'package' ? <Field name="preparation_seconds" title="Preparation seconds per order" value={configuration.preparation_seconds} step="1" /> : null}</ActionForm> : null}{!isPackage ? <dl className="mt-3 space-y-3">{configuration.preparation_seconds !== undefined ? <PhotoDetail title="Preparation Time">{value('preparation_seconds', configuration.preparation_seconds)}</PhotoDetail> : null}{configuration.per_set_seconds !== undefined ? <PhotoDetail title="Time per Package Set">{value('per_set_seconds', configuration.per_set_seconds)}</PhotoDetail> : null}{configuration.per_piece_seconds !== undefined ? <PhotoDetail title="Time per Piece">{value('per_piece_seconds', configuration.per_piece_seconds)}</PhotoDetail> : null}</dl> : null}</PhotoDetailGroup> : null}
      {hasRequirements ? <PhotoDetailGroup title="Requirements"><dl className="mt-3"><PhotoDetail title="White Background Required">{value('white_background_required', configuration.white_background_required)}</PhotoDetail></dl></PhotoDetailGroup> : null}
      {additionalDetails.length > 0 ? <PhotoDetailGroup title="Additional Details"><dl className="mt-3 space-y-3">{additionalDetails.map(([field, detail]) => <PhotoDetail key={field} title={photoConfigurationLabel(field)}>{value(field, detail)}</PhotoDetail>)}</dl></PhotoDetailGroup> : null}
      {addOns.length > 0 ? <PhotoDetailGroup title="Available Add-ons" className={`md:col-span-2 ${isPackage ? 'xl:col-span-3' : 'xl:col-span-4'} md:border-l-0 md:pl-0 md:border-t md:pt-4`}><div className="mt-3 grid gap-3 sm:grid-cols-2 lg:grid-cols-3">{addOns.map(([code, detail]) => { const item = typeof detail === 'object' && detail !== null ? detail as Record<string, unknown> : {}; const amount = typeof item.amount === 'number' ? `PHP ${item.amount.toFixed(2)}` : '—'; const seconds = typeof item.etc_seconds === 'number' ? `${item.etc_seconds} seconds` : '—'; return <div key={code} className="min-w-0"><p className="text-sm font-semibold text-slate-800">{String(item.display_name ?? photoConfigurationLabel(code))}</p><p className="mt-0.5 text-sm text-slate-500">{amount} · {seconds}</p></div> })}</div></PhotoDetailGroup> : null}
    </div>
  </div>
}

function PhotoRateEditor({ rate, rateName, onCancel, onSuccess }: { rate: PhotoRate; rateName: string; onCancel: () => void; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const [confirmation, setConfirmation] = useState({ amount: '', provisional: rate.is_provisional })
  const replaceRate = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${rateName} rate replaced successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(replaceRate, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    const formData = new FormData(event.currentTarget)
    setConfirmation({ amount: String(formData.get('amount') ?? ''), provisional: formData.get('is_provisional') === 'true' })
    dialogRef.current?.showModal()
  }
  const confirmReplacement = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }

  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="space-y-4" aria-busy={pending}>
    <input type="hidden" name="operation" value="photo_rate" /><input type="hidden" name="id" value={rate.id} />
    <div className="grid gap-4 sm:grid-cols-2"><Field name="amount" title="New amount (PHP)" value={rate.amount} placeholder="Enter new amount" step="0.01" /><Flag value={rate.is_provisional} title="Rate status" /></div>
    <p className="text-sm leading-6 text-slate-500">Replacing this rate creates a new active rate while preserving the previous rate.</p>
    <div className="flex flex-wrap justify-end gap-3"><button type="button" onClick={onCancel} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Replace rate'}</button></div>
    {state.status === 'error' ? <StatusNotice tone="error">{state.message}</StatusNotice> : null}
    <dialog ref={dialogRef} aria-labelledby={`replace-photo-rate-${rate.id}`} aria-describedby={`replace-photo-rate-description-${rate.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(34rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60">
      <div className="p-5 sm:p-6"><div className="flex items-start justify-between gap-4"><h3 id={`replace-photo-rate-${rate.id}`} className="text-lg font-extrabold text-[#17365d]">Replace {rateName} rate?</h3><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} aria-label="Close confirmation" className="-mr-1 -mt-1 flex size-9 shrink-0 items-center justify-center rounded-lg text-xl leading-none text-slate-500 outline-none hover:bg-slate-100 hover:text-slate-800 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">×</button></div><p className="mt-4 rounded-lg bg-amber-50 px-3 py-2.5 text-sm leading-6 text-amber-900">You’re about to replace the current Photo Print rate with these values.</p><dl className="mt-4 space-y-2 rounded-lg bg-slate-50 p-4"><div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="font-medium text-slate-600">Current amount</dt><dd className="font-medium text-slate-800">PHP {Number(rate.amount).toFixed(2)} <span className="mx-1 text-slate-400" aria-hidden="true">→</span> PHP {Number(confirmation.amount).toFixed(2)}</dd></div>{rate.is_provisional !== confirmation.provisional ? <div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="font-medium text-slate-600">Status</dt><dd className="font-medium text-slate-800">{rate.is_provisional ? 'Provisional' : 'Approved'} <span className="mx-1 text-slate-400" aria-hidden="true">→</span> {confirmation.provisional ? 'Provisional' : 'Approved'}</dd></div> : null}</dl><p id={`replace-photo-rate-description-${rate.id}`} className="mt-4 text-sm leading-6 text-slate-500">This will create a new active rate while preserving the previous rate for historical records.</p></div>
      <div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmReplacement} disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Replace rate'}</button></div>
    </dialog>
  </form>
}

function photoOptionDimensions(option: PhotoOption) {
  return typeof option.configuration.dimensions === 'string' ? option.configuration.dimensions : '—'
}

function photoOptionMaterial(option: PhotoOption) {
  return typeof option.configuration.material_display_name === 'string' ? option.configuration.material_display_name : photoMaterialLabel(option.default_material)
}

function photoIncludedDisplay(option: PhotoOption) {
  const components = Array.isArray(option.configuration.components) ? option.configuration.components : []
  if (components.length > 1) return components.map((component) => {
    const item = typeof component === 'object' && component !== null ? component as Record<string, unknown> : {}
    return `${String(item.quantity ?? '—')} × ${String(item.display_name ?? item.size_code ?? 'photo')}`
  }).join(' + ')
  return option.included_quantity === null ? '—' : `${option.included_quantity} photos`
}

function PhotoOptionStatus({ option }: { option: PhotoOption }) {
  return <PhotoStatusBadge provisional={option.is_provisional} />
}

function PhotoDetailsButton({ option, expanded, onToggle }: { option: PhotoOption; expanded: boolean; onToggle: () => void }) {
  return <button type="button" aria-expanded={expanded} aria-controls={`photo-option-details-${option.id}`} onClick={onToggle} className="inline-flex min-h-9 items-center gap-1.5 whitespace-nowrap rounded-lg px-2.5 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"><span>{expanded ? 'Hide details' : 'View details'}</span><svg aria-hidden="true" viewBox="0 0 20 20" className={`size-4 shrink-0 fill-none stroke-current stroke-2 transition-transform ${expanded ? 'rotate-180' : ''}`} strokeLinecap="round" strokeLinejoin="round"><path d="m5 7.5 5 5 5-5" /></svg></button>
}

function PhotoOptionsTable({ options, filter, expandedOptionId, onToggle, v5 }: { v5: boolean; options: PhotoOption[]; filter: PhotoCategoryFilter; expandedOptionId: string | null; onToggle: (id: string) => void }) {
  const grid = filter === 'all'
    ? 'md:grid-cols-[minmax(0,1.55fr)_minmax(0,1.2fr)_minmax(10.5rem,.8fr)_minmax(8rem,.6fr)]'
    : filter === 'package'
      ? 'md:grid-cols-[minmax(0,1.5fr)_minmax(0,.75fr)_minmax(0,.9fr)_minmax(10.5rem,.8fr)_minmax(8rem,.6fr)]'
      : filter === 'loose_print'
        ? 'md:grid-cols-[minmax(0,1.6fr)_minmax(0,.8fr)_minmax(10.5rem,.8fr)_minmax(8rem,.6fr)]'
        : 'md:grid-cols-[minmax(0,1fr)_minmax(10.5rem,.8fr)_minmax(8rem,.6fr)]'
  const headers = filter === 'all' ? ['Photo Option', 'Details', 'Status', 'Action'] : filter === 'package' ? ['Photo Option', 'Included Photos', 'Material', 'Status', 'Action'] : filter === 'loose_print' ? ['Photo Option', 'Dimensions', 'Status', 'Action'] : ['Photo Option', 'Status', 'Action']

  return <div className="overflow-hidden rounded-xl border border-slate-200"><div className={`hidden items-center gap-4 bg-slate-50 px-4 py-2.5 text-left text-xs font-semibold text-slate-500 md:grid ${grid}`}>{headers.map((header) => <span key={header}>{header}</span>)}</div>{options.length > 0 ? options.map((option) => {
    const expanded = expandedOptionId === option.id
    const allDetails = option.category === 'package' ? `Package · ${photoIncludedDisplay(option)} · ${photoOptionMaterial(option)}` : option.category === 'loose_print' ? `Loose Print · ${photoOptionDimensions(option)}` : option.description ?? 'Display only'
    return <Fragment key={option.id}><div className={`grid gap-2.5 border-t border-slate-200 px-4 py-3 first:border-t-0 md:items-center md:gap-4 ${grid}`}><div><p className="text-sm font-semibold text-[#17365d]">{option.display_name}</p>{option.description ? <p className="mt-0.5 text-xs leading-5 text-slate-500">{option.description}</p> : null}</div>{filter === 'all' ? <p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Details:</span>{allDetails}</p> : filter === 'package' ? <><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Included photos:</span>{photoIncludedDisplay(option)}</p><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Material:</span>{photoOptionMaterial(option)}</p></> : filter === 'loose_print' ? <p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Dimensions:</span>{photoOptionDimensions(option)}</p> : null}<PhotoOptionStatus option={option} /><div className="justify-self-start"><PhotoDetailsButton option={option} expanded={expanded} onToggle={() => onToggle(option.id)} /></div></div>{expanded ? <div id={`photo-option-details-${option.id}`}><PhotoOptionDetails option={option} v5={v5} /></div> : null}</Fragment>
  }) : <p className="px-5 py-8 text-center text-sm text-slate-500">No Photo options match the current search and filter.</p>}</div>
}

function PhotoPrintSection({ options, rates, v5 }: { options: PhotoOption[]; rates: PhotoRate[]; v5: boolean }) {
  const [view, setView] = useState<PhotoView>('options')
  const [optionSearch, setOptionSearch] = useState('')
  const [optionFilter, setOptionFilter] = useState<PhotoCategoryFilter>('all')
  const [expandedOptionId, setExpandedOptionId] = useState<string | null>(null)
  const [rateSearch, setRateSearch] = useState('')
  const [rateFilter, setRateFilter] = useState<PhotoRateFilter>('all')
  const [amountSort, setAmountSort] = useState<PhotoAmountSort>('ascending')
  const [editingRateId, setEditingRateId] = useState<string | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)
  const optionById = new Map(options.map((option) => [option.id, option]))
  const normalizedOptionSearch = optionSearch.trim().toLowerCase()
  const normalizedRateSearch = rateSearch.trim().toLowerCase()
  const visibleOptions = options.filter((option) => {
    if (optionFilter !== 'all' && option.category !== optionFilter) return false
    if (!normalizedOptionSearch) return true
    const dimensions = typeof option.configuration.dimensions === 'string' ? option.configuration.dimensions : ''
    return [option.display_name, option.description, photoCategoryLabel(option.category), option.default_material, option.included_quantity, dimensions, option.is_active ? 'active' : 'inactive', option.is_provisional ? 'provisional' : 'approved'].some((value) => String(value ?? '').toLowerCase().includes(normalizedOptionSearch))
  })
  const filteredRates = rates.filter((rate) => {
    const option = optionById.get(rate.photo_option_id)
    if (!option || (rateFilter !== 'all' && option.category !== rateFilter)) return false
    if (!normalizedRateSearch) return true
    const amount = Number(rate.amount)
    return [option.display_name, option.description, photoCategoryLabel(option.category), photoMaterialLabel(rate.material), `PHP ${amount.toFixed(2)}`, amount.toFixed(2), rate.is_provisional ? 'provisional' : 'approved'].some((value) => String(value ?? '').toLowerCase().includes(normalizedRateSearch))
  })
  const visibleRates = [...filteredRates].sort((left, right) => amountSort === 'ascending' ? Number(left.amount) - Number(right.amount) : Number(right.amount) - Number(left.amount))
  const switchView = (next: PhotoView) => { setView(next); setEditingRateId(null); setFeedback(null) }

  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])

  return <Section id="photo" title="Photo Print" description="Review Photo Print options and manage current active rates.">
    <div role="tablist" aria-label="Photo Print management view" className="mb-5 inline-flex rounded-lg bg-slate-100 p-1">{([['options', 'Photo Details'], ['rates', 'Photo Rates']] as const).map(([id, title]) => <button key={id} type="button" role="tab" aria-selected={view === id} aria-controls={`photo-${id}-panel`} onClick={() => switchView(id)} className={`min-h-10 rounded-md px-4 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${view === id ? 'bg-white text-[#17365d] shadow-sm' : 'text-slate-600 hover:text-slate-900'}`}>{title}</button>)}</div>

    {view === 'options' ? <div id="photo-options-panel" role="tabpanel">
      <div className="mb-3 flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between"><div className="flex flex-wrap items-center gap-2">{([['all', 'All'], ['package', 'Packages'], ['loose_print', 'Loose Prints'], ['studio_display_only', 'Display Only']] as const).map(([id, title]) => <button key={id} type="button" aria-pressed={optionFilter === id} onClick={() => { setOptionFilter(id); setExpandedOptionId(null) }} className={`min-h-10 rounded-full px-3.5 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${optionFilter === id ? 'bg-teal-50 text-teal-800' : 'bg-slate-100 text-slate-600 hover:bg-slate-200'}`}>{title}</button>)}</div><label className="relative block w-full lg:w-64"><span className="sr-only">Search Photo options</span><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-400 stroke-2" strokeLinecap="round"><circle cx="8.5" cy="8.5" r="5.5" /><path d="m13 13 4 4" /></svg><input type="search" value={optionSearch} onChange={(event) => { setOptionSearch(event.target.value); setExpandedOptionId(null) }} placeholder="Search options..." className="min-h-10 w-full rounded-lg border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 outline-none placeholder:text-slate-400 focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700" /></label></div>
      <PhotoOptionsTable v5={v5} options={visibleOptions} filter={optionFilter} expandedOptionId={expandedOptionId} onToggle={(id) => setExpandedOptionId((current) => current === id ? null : id)} />
      <div className="hidden">
      <div className="mb-4 flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between"><div className="flex flex-wrap gap-2">{([['all', 'All'], ['package', 'Packages'], ['loose_print', 'Loose Prints'], ['studio_display_only', 'Display Only']] as const).map(([id, title]) => <button key={id} type="button" aria-pressed={optionFilter === id} onClick={() => { setOptionFilter(id); setExpandedOptionId(null) }} className={`min-h-9 rounded-full px-3.5 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${optionFilter === id ? 'bg-teal-50 text-teal-800' : 'bg-slate-100 text-slate-600 hover:bg-slate-200'}`}>{title}</button>)}</div><label className="relative block w-full lg:w-64"><span className="sr-only">Search Photo options</span><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-400 stroke-2" strokeLinecap="round"><circle cx="8.5" cy="8.5" r="5.5" /><path d="m13 13 4 4" /></svg><input type="search" value={optionSearch} onChange={(event) => { setOptionSearch(event.target.value); setExpandedOptionId(null) }} placeholder="Search options..." className="min-h-10 w-full rounded-lg border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 outline-none placeholder:text-slate-400 focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700" /></label></div>
      <div className="overflow-hidden rounded-xl border border-slate-200"><div className="hidden grid-cols-[minmax(0,1.6fr)_minmax(7rem,.8fr)_minmax(6rem,.65fr)_minmax(6rem,.7fr)_minmax(8rem,.8fr)_auto] gap-4 bg-slate-50 px-5 py-3 text-xs font-semibold text-slate-500 md:grid"><span>Photo Option</span><span>Type</span><span>Included</span><span>Material</span><span>Status</span><span className="text-right">Action</span></div>{visibleOptions.length > 0 ? visibleOptions.map((option) => <Fragment key={option.id}><div className="grid gap-3 border-t border-slate-200 px-4 py-4 first:border-t-0 md:grid-cols-[minmax(0,1.6fr)_minmax(7rem,.8fr)_minmax(6rem,.65fr)_minmax(6rem,.7fr)_minmax(8rem,.8fr)_auto] md:items-center md:gap-4 md:px-5"><div><p className="font-semibold text-[#17365d]">{option.display_name}</p>{option.description ? <p className="mt-0.5 text-sm text-slate-500">{option.description}</p> : null}</div><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Type:</span>{photoCategoryLabel(option.category)}</p><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Included:</span>{option.included_quantity ?? '—'}</p><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Material:</span>{photoMaterialLabel(option.default_material)}</p><PhotoStatusBadge provisional={option.is_provisional} /><button type="button" aria-expanded={expandedOptionId === option.id} aria-controls={`photo-option-details-${option.id}`} onClick={() => setExpandedOptionId((current) => current === option.id ? null : option.id)} className="min-h-9 justify-self-start rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 md:justify-self-end">{expandedOptionId === option.id ? 'Hide configuration' : 'Review configuration'}</button></div>{expandedOptionId === option.id ? <div id={`photo-option-details-${option.id}`}><PhotoOptionDetails option={option} v5={v5} /></div> : null}</Fragment>) : <p className="px-5 py-8 text-center text-sm text-slate-500">No Photo options match the current search and filter.</p>}</div>
      </div>
    </div> : <div id="photo-rates-panel" role="tabpanel">
      <div className="mb-4 flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between"><div className="flex flex-wrap gap-2">{([['all', 'All'], ['package', 'Packages'], ['loose_print', 'Loose Prints']] as const).map(([id, title]) => <button key={id} type="button" aria-pressed={rateFilter === id} onClick={() => { setRateFilter(id); setEditingRateId(null) }} className={`min-h-9 rounded-full px-3.5 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${rateFilter === id ? 'bg-teal-50 text-teal-800' : 'bg-slate-100 text-slate-600 hover:bg-slate-200'}`}>{title}</button>)}</div><label className="relative block w-full lg:w-64"><span className="sr-only">Search Photo rates</span><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-400 stroke-2" strokeLinecap="round"><circle cx="8.5" cy="8.5" r="5.5" /><path d="m13 13 4 4" /></svg><input type="search" value={rateSearch} onChange={(event) => { setRateSearch(event.target.value); setEditingRateId(null) }} placeholder="Search rates..." className="min-h-10 w-full rounded-lg border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 outline-none placeholder:text-slate-400 focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700" /></label></div>
      {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
      <div className="overflow-hidden rounded-xl border border-slate-200"><div className="hidden grid-cols-[minmax(0,1.5fr)_minmax(7rem,.7fr)_minmax(9rem,.8fr)_minmax(7rem,.65fr)_auto] items-center gap-4 bg-slate-50 px-5 py-3 text-xs font-semibold text-slate-500 md:grid"><span>Photo Option</span><span>Material</span><button type="button" onClick={() => setAmountSort((current) => current === 'ascending' ? 'descending' : 'ascending')} aria-label={`Sort Current Amount; currently ${amountSort}`} className="inline-flex items-center gap-1.5 justify-self-start rounded-sm outline-none hover:text-slate-700 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"><span>Current Amount</span><svg aria-hidden="true" viewBox="0 0 16 16" className="size-3.5 shrink-0 fill-none stroke-current stroke-[1.5]" strokeLinecap="round" strokeLinejoin="round"><path d={amountSort === 'ascending' ? 'm4.5 10 3.5-4 3.5 4' : 'm4.5 6 3.5 4 3.5-4'} /></svg></button><span>Status</span><span className="text-right">Action</span></div>{visibleRates.length > 0 ? visibleRates.map((rate) => {
        const option = optionById.get(rate.photo_option_id)
        const rateName = `${option?.display_name ?? 'Photo rate'}${rate.material ? ` · ${photoMaterialLabel(rate.material)}` : ''}`
        return <Fragment key={rate.id}><div className="grid gap-3 border-t border-slate-200 px-4 py-4 first:border-t-0 md:grid-cols-[minmax(0,1.5fr)_minmax(7rem,.7fr)_minmax(9rem,.8fr)_minmax(7rem,.65fr)_auto] md:items-center md:gap-4 md:px-5"><div><p className="font-semibold text-[#17365d]">{option?.display_name ?? 'Unknown Photo option'}</p><p className="mt-0.5 text-sm text-slate-500">{option ? photoCategoryLabel(option.category) : '—'}</p></div><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 md:hidden">Material:</span>{photoMaterialLabel(rate.material)}</p><p className="font-semibold text-slate-900"><span className="mr-2 font-normal text-slate-500 md:hidden">Current amount:</span>PHP {Number(rate.amount).toFixed(2)}</p><div><PhotoStatusBadge provisional={rate.is_provisional} /></div><button type="button" onClick={() => { setEditingRateId(rate.id); setFeedback(null) }} className="min-h-9 justify-self-start rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 md:justify-self-end">Edit</button></div>{editingRateId === rate.id ? <div className="border-t border-slate-200 bg-slate-50 px-4 py-4 sm:px-5"><PhotoRateEditor rate={rate} rateName={rateName} onCancel={() => setEditingRateId(null)} onSuccess={(message) => { setEditingRateId(null); setFeedback(message) }} /></div> : null}</Fragment>
      }) : <p className="px-5 py-8 text-center text-sm text-slate-500">No Photo rates match the current search and filter.</p>}</div>
    </div>}
  </Section>
}

function finishingBasisLabel(basis: FinishingOption['charging_basis']) {
  if (basis === 'per_copy') return 'Per copy'
  if (basis === 'manual_quantity') return 'Manual quantity'
  return 'Per selected piece'
}

function FinishingRateEditor({ option, rate, onSuccess }: { option: FinishingOption; rate: FinishingRate; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const [confirmation, setConfirmation] = useState({ amount: '', provisional: rate.is_provisional })
  const replaceRate = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${option.display_name} rate replaced successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(replaceRate, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    const data = new FormData(event.currentTarget)
    setConfirmation({ amount: String(data.get('amount') ?? ''), provisional: data.get('is_provisional') === 'true' })
    dialogRef.current?.showModal()
  }
  const confirmReplacement = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }

  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="space-y-4" aria-busy={pending}>
    <input type="hidden" name="operation" value="finishing_rate" /><input type="hidden" name="id" value={rate.id} />
    <div className="grid gap-4 sm:grid-cols-2"><Field name="amount" title="New amount (PHP)" value={rate.amount} placeholder="Enter new amount" step="0.01" /><Flag value={rate.is_provisional} /></div>
    <button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Replacing…' : 'Replace rate'}</button>
    {state.status === 'error' ? <StatusNotice tone="error">{state.message}</StatusNotice> : null}
    <dialog ref={dialogRef} aria-labelledby={`replace-finishing-rate-${rate.id}`} aria-describedby={`replace-finishing-rate-description-${rate.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(34rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><div className="flex items-start justify-between gap-4"><h3 id={`replace-finishing-rate-${rate.id}`} className="text-lg font-extrabold text-[#17365d]">Replace {option.display_name} rate?</h3><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} aria-label="Close confirmation" className="-mr-1 -mt-1 flex size-9 shrink-0 items-center justify-center rounded-lg text-xl leading-none text-slate-500 outline-none hover:bg-slate-100 hover:text-slate-800 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">×</button></div><dl className="mt-4 space-y-2 rounded-lg bg-slate-50 p-4"><div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="text-slate-500">Current rate</dt><dd className="font-semibold text-slate-800">PHP {Number(rate.amount).toFixed(2)}</dd></div><div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="text-slate-500">New rate</dt><dd className="font-semibold text-slate-800">PHP {Number(confirmation.amount).toFixed(2)}</dd></div><div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="text-slate-500">Rate status</dt><dd className="font-semibold text-slate-800">{confirmation.provisional ? 'Provisional' : 'Approved'}</dd></div></dl><p id={`replace-finishing-rate-description-${rate.id}`} className="mt-4 text-sm leading-6 text-slate-500">Replacing this rate creates a new active rate while preserving the previous rate for historical records.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmReplacement} disabled={pending} className={buttonClass}>{pending ? 'Replacing…' : 'Replace rate'}</button></div></dialog>
  </form>
}

function FinishingAvailabilityEditor({ option, onSuccess }: { option: FinishingOption; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const target = !option.is_active
  const changeAvailability = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${option.display_name} ${target ? 'activated' : 'deactivated'} successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(changeAvailability, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    dialogRef.current?.showModal()
  }
  const confirmAvailability = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }

  return <form ref={formRef} action={action} onSubmit={requestConfirmation} aria-busy={pending}>
    <input type="hidden" name="operation" value="finishing_active" /><input type="hidden" name="code" value={option.code} /><input type="hidden" name="expected" value={String(option.is_active)} /><input type="hidden" name="target" value={String(target)} />
    <button type="submit" disabled={pending} className={target ? buttonClass : destructiveOutlineButtonClass}>{pending ? target ? 'Activating…' : 'Deactivating…' : target ? 'Activate' : 'Deactivate'}</button>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <dialog ref={dialogRef} aria-labelledby={`finishing-availability-${option.code}`} aria-describedby={`finishing-availability-description-${option.code}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><div className="flex items-start justify-between gap-4"><h3 id={`finishing-availability-${option.code}`} className="text-lg font-extrabold text-[#17365d]">{target ? 'Activate' : 'Deactivate'} {option.display_name}?</h3><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} aria-label="Close confirmation" className="-mr-1 -mt-1 flex size-9 shrink-0 items-center justify-center rounded-lg text-xl leading-none text-slate-500 outline-none hover:bg-slate-100 hover:text-slate-800 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">×</button></div><p id={`finishing-availability-description-${option.code}`} className="mt-4 text-sm leading-6 text-slate-600">{target ? `${option.display_name} will become available for new selections.` : `${option.display_name} will no longer be available for new selections. Existing historical records are not removed.`}</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmAvailability} disabled={pending} className={target ? buttonClass : destructiveOutlineButtonClass}>{pending ? target ? 'Activating…' : 'Deactivating…' : target ? 'Activate' : 'Deactivate'}</button></div></dialog>
  </form>
}

function FinishingConfigurationSection({ options, rates }: { options: FinishingOption[]; rates: FinishingRate[] }) {
  const [editingCode, setEditingCode] = useState<FinishingOption['code'] | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  const complete = (message: string) => { setEditingCode(null); setFeedback(message) }

  return <Section id="finishing" title="Finishing Configuration" description="Manage finishing availability and current rates for future or unlocked calculations.">
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <div className="overflow-hidden rounded-xl border border-slate-200"><div className="hidden grid-cols-[minmax(10rem,1.35fr)_minmax(10rem,1fr)_minmax(8rem,.75fr)_minmax(7rem,.7fr)_minmax(6rem,auto)] items-center gap-4 bg-slate-50 px-5 py-3 text-left text-xs font-semibold text-slate-500 lg:grid"><span>Finishing Option</span><span>Charging Basis</span><span>Current Rate</span><span>Status</span><span className="text-right">Action</span></div>{options.map((option) => {
      const rate = rates.find((item) => item.finishing_code === option.code)
      const editing = editingCode === option.code
      return <Fragment key={option.code}><div className="grid gap-3 border-t border-slate-200 px-4 py-4 first:border-t-0 lg:grid-cols-[minmax(10rem,1.35fr)_minmax(10rem,1fr)_minmax(8rem,.75fr)_minmax(7rem,.7fr)_minmax(6rem,auto)] lg:items-center lg:gap-4 lg:px-5"><p className="font-semibold text-[#17365d]">{option.display_name}</p><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 lg:hidden">Charging basis:</span>{finishingBasisLabel(option.charging_basis)}</p><p className="font-semibold text-slate-900"><span className="mr-2 font-normal text-slate-500 lg:hidden">Current rate:</span>{rate ? `PHP ${Number(rate.amount).toFixed(2)}` : '—'}</p><div><span className="mr-2 text-sm text-slate-500 lg:hidden">Status:</span>{rate ? <StandardRateStatus fixed={false} provisional={rate.is_provisional} /> : <span className="text-sm text-slate-500">Unavailable</span>}</div><button type="button" onClick={() => { setEditingCode(option.code); setFeedback(null) }} aria-expanded={editing} aria-controls={`finishing-editor-${option.code}`} className="min-h-9 justify-self-start rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 lg:justify-self-end">Edit</button></div>{editing ? <div id={`finishing-editor-${option.code}`} className="border-t border-slate-200 bg-slate-50 px-4 py-4 sm:px-5"><div className="flex items-start justify-between gap-4"><div><h3 className="font-bold text-[#17365d]">Edit {option.display_name}</h3><p className="mt-1 text-sm text-slate-500">Rate replacement and availability are independent actions.</p></div><PanelCloseButton close={() => setEditingCode(null)} label="Close finishing editor" /></div><div className="mt-4 grid gap-5 lg:grid-cols-2"><section className="rounded-lg bg-white/80 p-4"><h4 className="text-sm font-bold text-[#17365d]">Rate</h4><p className="mt-2 text-sm text-slate-500">Current rate <span className="ml-2 font-semibold text-slate-900">{rate ? `PHP ${Number(rate.amount).toFixed(2)}` : 'Unavailable'}</span></p>{rate ? <div className="mt-4"><FinishingRateEditor option={option} rate={rate} onSuccess={complete} /></div> : null}</section><section className="rounded-lg bg-white/80 p-4"><h4 className="text-sm font-bold text-[#17365d]">Availability</h4><p className="mt-2 text-sm text-slate-500">Current availability <span className="ml-2 font-semibold text-slate-900">{option.is_active ? 'Active' : 'Inactive'}</span></p><div className="mt-4"><FinishingAvailabilityEditor option={option} onSuccess={complete} /></div></section></div></div> : null}</Fragment>
    })}</div>
  </Section>
}

type TarpaulinSettings = GlobalConfiguration['tarpaulin_settings']

function TarpaulinSettingRows({ settings }: { settings: TarpaulinSettings }) {
  const groups = [
    { title: 'Dimensions', rows: [
      ['Minimum short side', `${inputValue(settings.minimum_short_side_ft)} ft`],
      ['Minimum long side', `${inputValue(settings.minimum_long_side_ft)} ft`],
      ['Maximum short side', `${inputValue(settings.maximum_short_side_ft)} ft`],
      ['Maximum long side', `${inputValue(settings.maximum_long_side_ft)} ft`],
    ] },
    { title: 'Ordering & Billing', rows: [
      ['Minimum billable area', `${inputValue(settings.minimum_billable_area_sq_ft)} sq ft`],
      ['Dimension increment', `${inputValue(settings.dimension_increment_ft)} ft`],
      ['Maximum quantity', inputValue(settings.maximum_quantity)],
    ] },
    { title: 'Production Guidance', rows: [
      ['Recommended resolution', `${inputValue(settings.recommended_resolution_dpi)} DPI`],
    ] },
  ]
  return <div className="grid border-t border-slate-200 pt-5 md:grid-cols-2 lg:grid-cols-3">{groups.map((group, index) => <section key={group.title} className={`${index > 0 ? 'border-t border-slate-200 pt-5 md:border-t-0 md:pt-0' : ''} ${index === 1 ? 'md:border-l md:pl-6 lg:pr-6' : ''} ${index === 2 ? 'md:col-span-2 md:mt-5 lg:col-span-1 lg:mt-0 lg:border-l lg:pl-6' : ''} ${index === 0 ? 'pb-5 md:pr-6 md:pb-0' : ''}`}><h3 className="text-sm font-bold text-[#17365d]">{group.title}</h3><dl className="mt-3 space-y-2">{group.rows.map(([name, value]) => <div key={name} className="grid grid-cols-[minmax(0,1fr)_auto] items-baseline gap-4 text-sm"><dt className="text-slate-500">{name}</dt><dd className="whitespace-nowrap text-right font-semibold text-slate-800">{value}</dd></div>)}</dl></section>)}</div>
}

function TarpaulinSettingsSection({ settings }: { settings: TarpaulinSettings }) {
  const [editing, setEditing] = useState(false)
  const [showSuccess, setShowSuccess] = useState(false)
  const saveSettings = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') {
      setEditing(false)
      setShowSuccess(true)
    }
    return result
  }
  const [state, action, pending] = useActionState(saveSettings, initial)
  useEffect(() => {
    if (!showSuccess) return
    const timeout = window.setTimeout(() => setShowSuccess(false), 4000)
    return () => window.clearTimeout(timeout)
  }, [showSuccess])

  return <section id="tarpaulin-settings" aria-labelledby="tarpaulin-settings-title" className={`${sectionClass} scroll-mt-24`}>
    <div className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between"><div><h2 id="tarpaulin-settings-title" className="text-xl font-bold text-[#17365d]">Tarpaulin Settings</h2><p className="mt-1 text-sm leading-6 text-slate-500">Configure size limits, billing rules, and production guidance.</p></div>{!editing ? <button type="button" onClick={() => { setShowSuccess(false); setEditing(true) }} className="min-h-10 self-start rounded-lg px-4 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Edit</button> : null}</div>
    {showSuccess ? <StatusNotice tone="success" className="mt-4 font-medium">Tarpaulin settings saved successfully.</StatusNotice> : null}
    {!editing ? <div className="mt-5"><TarpaulinSettingRows settings={settings} /></div> : <form action={action} aria-busy={pending} className="mt-5 space-y-5">
      <input type="hidden" name="operation" value="tarpaulin_settings" /><input type="hidden" name="expected_updated_at" value={String(settings.updated_at)} />
      <fieldset><legend className="text-sm font-bold text-[#17365d]">Dimensions</legend><div className="mt-3 grid gap-4 sm:grid-cols-2 lg:grid-cols-4"><Field name="minimum_short_side_ft" title="Minimum short side (ft)" value={settings.minimum_short_side_ft} step="0.01" /><Field name="minimum_long_side_ft" title="Minimum long side (ft)" value={settings.minimum_long_side_ft} step="0.01" /><Field name="maximum_short_side_ft" title="Maximum short side (ft)" value={settings.maximum_short_side_ft} step="0.01" /><Field name="maximum_long_side_ft" title="Maximum long side (ft)" value={settings.maximum_long_side_ft} step="0.01" /></div></fieldset>
      <fieldset className="border-t border-slate-200 pt-5"><legend className="text-sm font-bold text-[#17365d]">Ordering & Billing</legend><div className="mt-3 grid gap-4 sm:grid-cols-2 lg:grid-cols-3"><Field name="minimum_billable_area_sq_ft" title="Minimum billable area (sq ft)" value={settings.minimum_billable_area_sq_ft} step="0.01" /><Field name="dimension_increment_ft" title="Dimension increment (ft)" value={settings.dimension_increment_ft} step="0.01" /><Field name="maximum_quantity" title="Maximum quantity" value={settings.maximum_quantity} step="1" /></div></fieldset>
      <fieldset className="border-t border-slate-200 pt-5"><legend className="text-sm font-bold text-[#17365d]">Production Guidance</legend><div className="mt-3 max-w-sm"><Field name="recommended_resolution_dpi" title="Recommended resolution (DPI)" value={settings.recommended_resolution_dpi} step="1" /></div></fieldset>
      {state.status === 'error' ? <StatusNotice tone="error">{state.message}</StatusNotice> : null}
      <div className="flex flex-wrap justify-end gap-3 border-t border-slate-200 pt-5"><button type="button" onClick={() => setEditing(false)} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Save settings'}</button></div>
    </form>}
  </section>
}

function TarpaulinSizeStatus({ size }: { size: TarpaulinSize }) {
  return <div className="flex flex-wrap gap-1.5"><StatusBadge tone={size.is_provisional ? 'amber' : 'emerald'}>{size.is_provisional ? 'Provisional' : 'Approved'}</StatusBadge><StatusBadge tone={size.is_active ? 'teal' : 'slate'}>{size.is_active ? 'Active' : 'Inactive'}</StatusBadge></div>
}

function TarpaulinSizeDeactivationAction({ size, onSuccess }: { size: TarpaulinSize; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const submitSizeState = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    dialogRef.current?.close()
    if (result.status === 'success') {
      onSuccess(`${size.display_label} deactivated successfully.`)
    }
    return result
  }
  const [state, action, pending] = useActionState(submitSizeState, initial)
  return <form action={action} aria-busy={pending}>
    <input type="hidden" name="operation" value="size_active" /><input type="hidden" name="id" value={size.id} /><input type="hidden" name="expected" value="true" /><input type="hidden" name="target" value="false" /><input type="hidden" name="confirmation" value="deactivate" />
    <button type="button" onClick={() => dialogRef.current?.showModal()} disabled={pending} className={compactDestructiveOutlineButtonClass}>Deactivate</button>
    <dialog ref={dialogRef} aria-labelledby={`deactivate-size-title-${size.id}`} aria-describedby={`deactivate-size-description-${size.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h3 id={`deactivate-size-title-${size.id}`} className="text-lg font-extrabold text-[#17365d]">Deactivate {size.display_label}?</h3><p id={`deactivate-size-description-${size.id}`} className="mt-3 text-sm leading-6 text-slate-600">This size will no longer be available for future selections. Existing historical records are not changed.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={destructiveOutlineButtonClass}>{pending ? 'Deactivating…' : 'Deactivate'}</button></div></dialog>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-2">{state.message}</StatusNotice> : null}
  </form>
}

function TarpaulinSizeActivationPanel({ size, activeMaterials, onCancel, onSuccess }: { size: TarpaulinSize; activeMaterials: ConfigurationRow[]; onCancel: () => void; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const activateSize = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    dialogRef.current?.close()
    if (result.status === 'success') {
      onSuccess(`${size.display_label} activated successfully.`)
    }
    return result
  }
  const [state, action, pending] = useActionState(activateSize, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    dialogRef.current?.showModal()
  }
  const confirmActivation = () => {
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }
  return <form ref={formRef} action={action} onSubmit={requestConfirmation} aria-busy={pending} className="border-t border-slate-200 bg-slate-50 px-4 py-4 sm:px-5">
    <input type="hidden" name="operation" value="size_active" /><input type="hidden" name="id" value={size.id} /><input type="hidden" name="expected" value="false" /><input type="hidden" name="target" value="true" />
    <h3 className="font-bold text-[#17365d]">Activate {size.display_label}</h3><p className="mt-1 text-sm leading-6 text-slate-500">Provide a new complete rate matrix for every active material. Historical rates are not reused.</p><div className="mt-4"><MatrixFields axis="material_id" rows={activeMaterials} /></div>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <div className="mt-4 flex flex-wrap justify-end gap-3"><button type="button" onClick={onCancel} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={buttonClass}>Activate</button></div>
    <dialog ref={dialogRef} aria-labelledby={`activate-size-title-${size.id}`} aria-describedby={`activate-size-description-${size.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h3 id={`activate-size-title-${size.id}`} className="text-lg font-extrabold text-[#17365d]">Activate {size.display_label}?</h3><p id={`activate-size-description-${size.id}`} className="mt-3 text-sm leading-6 text-slate-600">This size will become available for future selections using the new material rates provided.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmActivation} disabled={pending} className={buttonClass}>{pending ? 'Activating…' : 'Activate'}</button></div></dialog>
  </form>
}

function SelectChevron() {
  return <svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute right-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-500 stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="m6 8 4 4 4-4" /></svg>
}

function TarpaulinCreateSizeForm({ activeMaterials, onCancel, onSuccess }: { activeMaterials: ConfigurationRow[]; onCancel: () => void; onSuccess: (message: string) => void }) {
  const [rates, setRates] = useState<Record<string, { amount: string; is_provisional: boolean }>>({})
  const createSize = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess('Tarpaulin size and initial rates created successfully.')
    return result
  }
  const [state, action, pending] = useActionState(createSize, initial)
  return <form action={action} aria-busy={pending} className="mt-5 space-y-5">
    <input type="hidden" name="operation" value="create_size" />
    <section><h4 className="text-sm font-bold text-[#17365d]">Size Details</h4><div className="mt-3 grid gap-4 sm:grid-cols-2 lg:grid-cols-4"><Field name="code" title="Code" value="" type="text" /><Field name="display_label" title="Display label" value="" type="text" /><Field name="short_side_ft" title="Short side (ft)" value="" step="0.01" /><Field name="long_side_ft" title="Long side (ft)" value="" step="0.01" /><div className="lg:max-w-48"><Field name="sort_order" title="Sort order" value="0" step="1" /></div><label className="block text-sm font-medium text-slate-700 lg:max-w-48">Status<div className="relative mt-1"><select name="is_provisional" defaultValue="true" className={`${fieldClass} appearance-none pr-10`}><option value="true">Provisional</option><option value="false">Approved</option></select><SelectChevron /></div></label></div></section>
    <section className="border-t border-slate-200 pt-5"><h4 className="text-sm font-bold text-[#17365d]">Initial Material Rates</h4><p className="mt-1 text-sm leading-6 text-slate-500">Set the initial rate for each active Tarpaulin material.</p><div className="mt-3 overflow-hidden rounded-lg border border-slate-200"><div className="hidden grid-cols-[minmax(12rem,1fr)_9rem_10rem] gap-4 bg-white/70 px-4 py-2.5 text-xs font-semibold text-slate-500 sm:grid"><span>Material</span><span>Amount (PHP)</span><span>Status</span></div>{activeMaterials.map((material) => {
      const id = String(material.id)
      return <div key={id} className="grid gap-3 border-t border-slate-200 px-4 py-3 first:border-t-0 sm:grid-cols-[minmax(12rem,1fr)_9rem_10rem] sm:items-end sm:gap-4"><p className="self-center text-sm font-semibold text-slate-700">{label(material.display_name ?? material.code)}</p><label className="text-sm text-slate-700"><span className="sm:hidden">Amount (PHP)</span><input type="number" min="0.01" step="0.01" required value={rates[id]?.amount ?? ''} onChange={(event) => setRates((current) => ({ ...current, [id]: { amount: event.target.value, is_provisional: current[id]?.is_provisional ?? true } }))} className={`mt-1 ${fieldClass}`} /></label><label className="text-sm text-slate-700"><span className="sm:hidden">Status</span><div className="relative mt-1"><select value={String(rates[id]?.is_provisional ?? true)} onChange={(event) => setRates((current) => ({ ...current, [id]: { amount: current[id]?.amount ?? '', is_provisional: event.target.value === 'true' } }))} className={`${fieldClass} appearance-none pr-10`}><option value="true">Provisional</option><option value="false">Approved</option></select><SelectChevron /></div></label></div>
    })}</div><input type="hidden" name="rates" value={JSON.stringify(activeMaterials.map((material) => ({ material_id: String(material.id), amount: Number(rates[String(material.id)]?.amount ?? ''), is_provisional: rates[String(material.id)]?.is_provisional ?? true })))} /></section>
    {state.status === 'error' ? <StatusNotice tone="error">{state.message}</StatusNotice> : null}
    <div className="flex flex-wrap justify-end gap-3 border-t border-slate-200 pt-5"><button type="button" onClick={onCancel} disabled={pending} className="min-h-11 rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Create size and rates'}</button></div>
  </form>
}

const tarpaulinSizesGridClass = 'md:grid-cols-[minmax(12rem,1.5fr)_8rem_minmax(10rem,.9fr)_8rem]'

function TarpaulinSizesSection({ sizes, activeMaterials }: { sizes: TarpaulinSize[]; activeMaterials: ConfigurationRow[] }) {
  const [search, setSearch] = useState('')
  const [status, setStatus] = useState<'all' | 'active' | 'inactive'>('all')
  const [activatingId, setActivatingId] = useState<string | null>(null)
  const [creating, setCreating] = useState(false)
  const [feedback, setFeedback] = useState<string | null>(null)
  const normalizedSearch = search.trim().toLocaleLowerCase()
  const visibleSizes = sizes.filter((size) => (status === 'all' || (status === 'active') === size.is_active) && (!normalizedSearch || [size.display_label, size.code, `${size.short_side_ft} x ${size.long_side_ft}`, `${size.short_side_ft} × ${size.long_side_ft}`].some((value) => String(value).toLocaleLowerCase().includes(normalizedSearch))))
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])

  return <Section id="tarpaulin-sizes" title="Tarpaulin Sizes" description="Review and manage the available configured tarpaulin sizes.">
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <div className="mb-4 flex flex-col gap-3 lg:flex-row lg:items-center lg:justify-between"><div className="flex w-full flex-col gap-3 sm:flex-row lg:w-auto"><label className="relative block w-full sm:w-64"><span className="sr-only">Search sizes</span><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-400 stroke-2" strokeLinecap="round"><circle cx="8.5" cy="8.5" r="5.5" /><path d="m13 13 4 4" /></svg><input type="search" value={search} onChange={(event) => setSearch(event.target.value)} placeholder="Search sizes..." className="min-h-10 w-full rounded-lg border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 outline-none placeholder:text-slate-400 focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700" /></label><label className="relative block w-full sm:w-40"><span className="sr-only">Filter by status</span><select value={status} onChange={(event) => setStatus(event.target.value as typeof status)} className="min-h-10 w-full appearance-none rounded-lg border border-slate-300 bg-white py-2 pl-3 pr-10 text-sm text-slate-700 outline-none focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700"><option value="all">All</option><option value="active">Active</option><option value="inactive">Inactive</option></select><SelectChevron /></label></div>{!creating ? <button type="button" onClick={() => setCreating(true)} aria-expanded={false} aria-controls="create-tarpaulin-size" className="min-h-10 self-start rounded-lg bg-teal-700 px-4 text-sm font-semibold text-white outline-none hover:bg-teal-800 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 lg:self-auto">Add Size</button> : null}</div>
    {creating ? <div id="create-tarpaulin-size" className="mb-5 rounded-xl bg-slate-50 p-4 sm:p-5"><h3 className="font-bold text-[#17365d]">Add Tarpaulin Size</h3><p className="mt-1 text-sm leading-6 text-slate-500">Create a fixed size and provide initial rates for every active material.</p><TarpaulinCreateSizeForm activeMaterials={activeMaterials} onCancel={() => setCreating(false)} onSuccess={(message) => { setCreating(false); setFeedback(message) }} /></div> : null}
    <div className="overflow-hidden rounded-xl border border-slate-200"><div className={`hidden items-center gap-4 bg-slate-50 px-5 py-3 text-left text-xs font-semibold text-slate-500 md:grid ${tarpaulinSizesGridClass}`}><span>Size</span><span>Area</span><span>Status</span><span className="text-right">Action</span></div>{visibleSizes.length > 0 ? visibleSizes.map((size) => {
      const activating = activatingId === size.id
      return <Fragment key={size.id}><div className={`grid gap-3 border-t border-slate-200 px-4 py-3 first:border-t-0 md:items-center md:gap-4 md:px-5 ${tarpaulinSizesGridClass}`}><div><p className="text-sm font-semibold text-[#17365d]">{size.display_label}</p><p className="mt-0.5 text-xs text-slate-500">{size.code}</p></div><p className="text-sm font-semibold text-slate-800"><span className="mr-2 font-normal text-slate-500 md:hidden">Area:</span>{inputValue(size.area_sq_ft)} sq ft</p><div><span className="mr-2 text-sm text-slate-500 md:hidden">Status:</span><TarpaulinSizeStatus size={size} /></div><div className="justify-self-start md:justify-self-end">{size.is_active ? <TarpaulinSizeDeactivationAction size={size} onSuccess={setFeedback} /> : <button type="button" onClick={() => setActivatingId(size.id)} aria-expanded={activating} aria-controls={`activate-tarpaulin-size-${size.id}`} className={compactPositiveButtonClass}>Activate</button>}</div></div>{activating ? <div id={`activate-tarpaulin-size-${size.id}`}><TarpaulinSizeActivationPanel size={size} activeMaterials={activeMaterials} onCancel={() => setActivatingId(null)} onSuccess={(message) => { setActivatingId(null); setFeedback(message) }} /></div> : null}</Fragment>
    }) : <p className="px-5 py-8 text-center text-sm text-slate-500">No Tarpaulin sizes match the current search and status filter.</p>}</div>
  </Section>
}

function TarpaulinMaterialDeactivationAction({ material, onSuccess }: { material: TarpaulinMaterial; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const deactivateMaterial = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    dialogRef.current?.close()
    if (result.status === 'success') onSuccess(`${material.display_name} deactivated successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(deactivateMaterial, initial)
  return <form action={action} aria-busy={pending}>
    <input type="hidden" name="operation" value="material_active" /><input type="hidden" name="id" value={material.id} /><input type="hidden" name="expected" value="true" /><input type="hidden" name="target" value="false" /><input type="hidden" name="confirmation" value="deactivate" />
    <button type="button" onClick={() => dialogRef.current?.showModal()} disabled={pending} className={compactDestructiveOutlineButtonClass}>Deactivate</button>
    <dialog ref={dialogRef} aria-labelledby={`deactivate-material-title-${material.id}`} aria-describedby={`deactivate-material-description-${material.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h3 id={`deactivate-material-title-${material.id}`} className="text-lg font-extrabold text-[#17365d]">Deactivate {material.display_name}?</h3><p id={`deactivate-material-description-${material.id}`} className="mt-3 text-sm leading-6 text-slate-600">This material will no longer be available for future selections. Its current active rates will be deactivated.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={destructiveOutlineButtonClass}>{pending ? 'Deactivating…' : 'Deactivate'}</button></div></dialog>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-2">{state.message}</StatusNotice> : null}
  </form>
}

function TarpaulinMaterialDefaultAction({ material, currentDefaultId, onSuccess }: { material: TarpaulinMaterial; currentDefaultId: string; onSuccess: (message: string) => void }) {
  const makeDefault = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${material.display_name} is now the default material.`)
    return result
  }
  const [state, action, pending] = useActionState(makeDefault, initial)
  return <form action={action} aria-busy={pending}><input type="hidden" name="operation" value="default_material" /><input type="hidden" name="expected" value={currentDefaultId} /><input type="hidden" name="target" value={material.id} /><button type="submit" disabled={pending} className="min-h-9 whitespace-nowrap rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:opacity-60">{pending ? 'Saving…' : 'Make default'}</button>{state.status === 'error' ? <StatusNotice tone="error" className="mt-2">{state.message}</StatusNotice> : null}</form>
}

function TarpaulinMaterialActivationPanel({ material, activeSizes, onCancel, onSuccess }: { material: TarpaulinMaterial; activeSizes: TarpaulinSize[]; onCancel: () => void; onSuccess: (message: string) => void }) {
  const [rates, setRates] = useState<Record<string, { amount: string; is_provisional: boolean }>>({})
  const activateMaterial = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${material.display_name} activated successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(activateMaterial, initial)
  return <form action={action} aria-busy={pending} className="mt-4 border-t border-slate-200 pt-4">
    <input type="hidden" name="operation" value="material_active" /><input type="hidden" name="id" value={material.id} /><input type="hidden" name="expected" value="false" /><input type="hidden" name="target" value="true" />
    <h4 className="text-sm font-bold text-[#17365d]">Activation rates</h4><p className="mt-1 text-sm leading-6 text-slate-500">Set a new rate for every active Tarpaulin size. Historical rates are not reused.</p>
    <div className="mt-4 overflow-hidden rounded-lg border border-slate-200"><div className="hidden grid-cols-[minmax(12rem,1fr)_9rem_10rem] gap-4 bg-white/70 px-4 py-2.5 text-xs font-semibold text-slate-500 sm:grid"><span>Size</span><span>Amount (PHP)</span><span>Status</span></div>{activeSizes.map((size) => {
      const id = size.id
      return <div key={id} className="grid gap-3 border-t border-slate-200 px-4 py-3 first:border-t-0 sm:grid-cols-[minmax(12rem,1fr)_9rem_10rem] sm:items-end sm:gap-4"><p className="self-center text-sm font-semibold text-slate-700">{size.display_label}</p><label className="text-sm text-slate-700"><span className="sm:hidden">Amount (PHP)</span><input type="number" min="0.01" step="0.01" required value={rates[id]?.amount ?? ''} onChange={(event) => setRates((current) => ({ ...current, [id]: { amount: event.target.value, is_provisional: current[id]?.is_provisional ?? true } }))} className={`mt-1 ${fieldClass}`} /></label><label className="text-sm text-slate-700"><span className="sm:hidden">Status</span><div className="relative mt-1"><select value={String(rates[id]?.is_provisional ?? true)} onChange={(event) => setRates((current) => ({ ...current, [id]: { amount: current[id]?.amount ?? '', is_provisional: event.target.value === 'true' } }))} className={`${fieldClass} appearance-none pr-10`}><option value="true">Provisional</option><option value="false">Approved</option></select><SelectChevron /></div></label></div>
    })}</div><input type="hidden" name="rates" value={JSON.stringify(activeSizes.map((size) => ({ size_id: size.id, amount: Number(rates[size.id]?.amount ?? ''), is_provisional: rates[size.id]?.is_provisional ?? true })))} />
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <div className="mt-4 flex flex-wrap justify-end gap-3"><button type="button" onClick={onCancel} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Activating…' : 'Activate material'}</button></div>
  </form>
}

function TarpaulinMaterialManagementPanel({ material, activeSizes, currentDefaultId, onClose, onSuccess }: { material: TarpaulinMaterial; activeSizes: TarpaulinSize[]; currentDefaultId: string | null; onClose: () => void; onSuccess: (message: string) => void }) {
  return <div className="border-t border-slate-200 bg-slate-50 px-4 py-4 sm:px-5 sm:py-5">
    <div className="flex items-start justify-between gap-3"><h3 className="font-bold text-[#17365d]">Manage {material.display_name}</h3><PanelCloseButton close={onClose} label="Close material management" /></div>
    <div className="mt-4 grid gap-5 md:grid-cols-[minmax(0,1fr)_1px_minmax(0,1fr)] md:gap-6">
      <section><h4 className="text-sm font-bold text-[#17365d]">Availability</h4><dl className="mt-2 flex items-center justify-between gap-4 text-sm"><dt className="text-slate-500">Current availability</dt><dd className="font-semibold text-slate-800">{material.is_active ? 'Active' : 'Inactive'}</dd></dl>{material.is_active && !material.is_default ? <div className="mt-4"><TarpaulinMaterialDeactivationAction material={material} onSuccess={onSuccess} /></div> : null}</section>
      <div aria-hidden="true" className="hidden bg-slate-200 md:block" />
      <section><h4 className="text-sm font-bold text-[#17365d]">Default Material</h4><dl className="mt-2 flex items-center justify-between gap-4 text-sm"><dt className="text-slate-500">Current default</dt><dd className="font-semibold text-slate-800">{material.is_default ? 'Yes' : 'No'}</dd></dl>{material.is_active && !material.is_default && currentDefaultId ? <div className="mt-4"><TarpaulinMaterialDefaultAction material={material} currentDefaultId={currentDefaultId} onSuccess={onSuccess} /></div> : null}</section>
    </div>
    {!material.is_active ? <TarpaulinMaterialActivationPanel material={material} activeSizes={activeSizes} onCancel={onClose} onSuccess={onSuccess} /> : null}
  </div>
}

const tarpaulinMaterialsGridClass = 'md:grid-cols-[minmax(13rem,1.6fr)_7rem_minmax(8rem,.7fr)_7rem_8rem]'

function TarpaulinMaterialsSection({ materials, activeSizes }: { materials: TarpaulinMaterial[]; activeSizes: TarpaulinSize[] }) {
  const [managedId, setManagedId] = useState<string | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)
  const currentDefault = materials.find((material) => material.is_active && material.is_default)
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  return <Section id="tarpaulin-materials" title="Tarpaulin Materials" description="Manage material availability and the default Tarpaulin material.">
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <div className="overflow-hidden rounded-xl border border-slate-200"><div className={`hidden items-center gap-4 bg-slate-50 px-5 py-3 text-left text-xs font-semibold text-slate-500 md:grid ${tarpaulinMaterialsGridClass}`}><span>Material</span><span>Weight</span><span>Status</span><span>Default</span><span className="text-right">Action</span></div>{materials.map((material) => {
      const managed = managedId === material.id
      return <Fragment key={material.id}><div className={`grid gap-3 border-t border-slate-200 px-4 py-3 first:border-t-0 md:items-center md:gap-4 md:px-5 ${tarpaulinMaterialsGridClass}`}><p className="text-sm font-semibold text-[#17365d]">{material.display_name}</p><p className="text-sm font-semibold text-slate-800"><span className="mr-2 font-normal text-slate-500 md:hidden">Weight:</span>{inputValue(material.weight_oz)} oz</p><div><span className="mr-2 text-sm text-slate-500 md:hidden">Status:</span><PhotoStatusBadge provisional={material.is_provisional} /></div><div><span className="mr-2 text-sm text-slate-500 md:hidden">Default:</span>{material.is_default ? <StatusBadge tone="slate">Default</StatusBadge> : <span className="text-sm text-slate-500">No</span>}</div><div className="justify-self-start md:justify-self-end"><button type="button" onClick={() => setManagedId(managed ? null : material.id)} aria-expanded={managed} aria-controls={`manage-tarpaulin-material-${material.id}`} className="min-h-9 rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">{managed ? 'Hide details' : 'Manage'}</button></div></div>{managed ? <div id={`manage-tarpaulin-material-${material.id}`}><TarpaulinMaterialManagementPanel material={material} activeSizes={activeSizes} currentDefaultId={currentDefault?.id ?? null} onClose={() => setManagedId(null)} onSuccess={(message) => { setManagedId(null); setFeedback(message) }} /></div> : null}</Fragment>
    })}</div>
  </Section>
}

function TarpaulinRateEditor({ rate, rateName, onCancel, onSuccess }: { rate: TarpaulinRate; rateName: string; onCancel: () => void; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const [confirmation, setConfirmation] = useState({ amount: '', provisional: rate.is_provisional })
  const replaceRate = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess('Tarpaulin rate replaced successfully.')
    return result
  }
  const [state, action, pending] = useActionState(replaceRate, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    const formData = new FormData(event.currentTarget)
    setConfirmation({ amount: String(formData.get('amount') ?? ''), provisional: formData.get('is_provisional') === 'true' })
    dialogRef.current?.showModal()
  }
  const confirmReplacement = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }

  return <form ref={formRef} action={action} onSubmit={requestConfirmation} aria-busy={pending}>
    <input type="hidden" name="operation" value="tarpaulin_rate" /><input type="hidden" name="id" value={rate.id} />
    <div><h3 className="font-bold text-[#17365d]">Edit Rate</h3><p className="mt-1 text-sm text-slate-600">{rateName}</p></div>
    <p className="mt-4 text-sm text-slate-500">Current rate <span className="ml-2 font-semibold text-slate-900">{phpCurrency(rate.amount)}</span></p>
    <div className="mt-4 grid gap-4 sm:grid-cols-2"><Field name="amount" title="New amount (PHP)" value={rate.amount} placeholder="Enter new rate" step="0.01" /><label className="block text-sm font-medium text-slate-700">State<div className="relative mt-1"><select name="is_provisional" defaultValue={String(rate.is_provisional)} className={`${fieldClass} appearance-none pr-10`}><option value="false">Approved</option><option value="true">Provisional</option></select><SelectChevron /></div></label></div>
    <label className="mt-4 block text-sm font-medium text-slate-700">Provisional note<input name="provisional_note" type="text" defaultValue={rate.provisional_note ?? ''} maxLength={500} className={`mt-1 ${fieldClass}`} /></label>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <div className="mt-5 flex flex-wrap justify-end gap-3"><button type="button" onClick={onCancel} disabled={pending} className="min-h-11 rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2 disabled:opacity-60">Cancel</button><button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Replacing…' : 'Replace rate'}</button></div>
    <dialog ref={dialogRef} aria-labelledby={`replace-tarpaulin-rate-${rate.id}`} aria-describedby={`replace-tarpaulin-rate-description-${rate.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(34rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h3 id={`replace-tarpaulin-rate-${rate.id}`} className="text-lg font-extrabold text-[#17365d]">Replace Tarpaulin rate?</h3><p id={`replace-tarpaulin-rate-description-${rate.id}`} className="mt-3 text-sm leading-6 text-slate-600">You are replacing the current rate for <span className="font-semibold text-slate-800">{rateName}</span>.</p><dl className="mt-4 space-y-2 rounded-lg bg-slate-50 p-4"><div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="text-slate-500">Current rate</dt><dd className="font-semibold text-slate-800">{phpCurrency(rate.amount)}</dd></div><div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="text-slate-500">New rate</dt><dd className="font-semibold text-slate-800">{phpCurrency(Number(confirmation.amount))}</dd></div><div className="grid gap-1 text-sm sm:grid-cols-[8rem_minmax(0,1fr)]"><dt className="text-slate-500">State</dt><dd className="font-semibold text-slate-800">{confirmation.provisional ? 'Provisional' : 'Approved'}</dd></div></dl><p className="mt-4 text-sm leading-6 text-slate-500">Replacing this rate creates a new active rate while preserving the previous rate for historical records.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmReplacement} disabled={pending} className={buttonClass}>{pending ? 'Replacing…' : 'Replace rate'}</button></div></dialog>
  </form>
}

function TarpaulinRatesSection({ rates, sizes, materials }: { rates: TarpaulinRate[]; sizes: TarpaulinSize[]; materials: TarpaulinMaterial[] }) {
  const [editingId, setEditingId] = useState<string | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)
  const [search, setSearch] = useState('')
  const [materialId, setMaterialId] = useState('all')
  const [status, setStatus] = useState<'all' | 'approved' | 'provisional'>('all')
  const [sortDirection, setSortDirection] = useState<'ascending' | 'descending' | null>(null)
  const [page, setPage] = useState(1)
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  const sizeById = new Map(sizes.map((size) => [size.id, size]))
  const materialById = new Map(materials.map((material) => [material.id, material]))
  const normalizedSearch = search.trim().toLocaleLowerCase()
  const visibleRates = rates.filter((rate) => {
    const size = sizeById.get(rate.tarpaulin_size_id)
    const material = materialById.get(rate.tarpaulin_material_id)
    const matchesSearch = !normalizedSearch || [size?.display_label, material?.display_name].some((value) => value?.toLocaleLowerCase().includes(normalizedSearch))
    const matchesMaterial = materialId === 'all' || rate.tarpaulin_material_id === materialId
    const matchesStatus = status === 'all' || (status === 'provisional') === rate.is_provisional
    return matchesSearch && matchesMaterial && matchesStatus
  })
  if (sortDirection) visibleRates.sort((a, b) => sortDirection === 'ascending' ? a.amount - b.amount : b.amount - a.amount)
  const pageSize = 10
  const pageCount = Math.max(1, Math.ceil(visibleRates.length / pageSize))
  const currentPage = Math.min(page, pageCount)
  const pageRates = visibleRates.slice((currentPage - 1) * pageSize, currentPage * pageSize)
  const resetView = () => { setPage(1); setEditingId(null); setFeedback(null) }
  const toggleSort = () => {
    setSortDirection((current) => current === 'ascending' ? 'descending' : 'ascending')
    resetView()
  }
  const firstResult = visibleRates.length === 0 ? 0 : (currentPage - 1) * pageSize + 1
  const lastResult = Math.min(currentPage * pageSize, visibleRates.length)
  return <Section id="tarpaulin-rates" title="Tarpaulin Rates" description="Review and replace current rates for configured Tarpaulin sizes and materials.">
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <div className="mb-4 flex flex-col gap-3 md:flex-row md:items-center"><label className="relative block w-full md:w-64"><span className="sr-only">Search rates</span><svg aria-hidden="true" viewBox="0 0 20 20" className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 fill-none stroke-slate-400 stroke-2" strokeLinecap="round"><circle cx="8.5" cy="8.5" r="5.5" /><path d="m13 13 4 4" /></svg><input type="search" value={search} onChange={(event) => { setSearch(event.target.value); resetView() }} placeholder="Search rates..." className="min-h-10 w-full rounded-lg border border-slate-300 bg-white py-2 pl-9 pr-3 text-sm text-slate-900 outline-none placeholder:text-slate-400 focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700" /></label><label className="relative block w-full md:w-64"><span className="sr-only">Filter by material</span><select value={materialId} onChange={(event) => { setMaterialId(event.target.value); resetView() }} className="min-h-10 w-full appearance-none rounded-lg border border-slate-300 bg-white py-2 pl-3 pr-10 text-sm text-slate-700 outline-none focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700"><option value="all">All Materials</option>{materials.map((material) => <option key={material.id} value={material.id}>{material.display_name}</option>)}</select><SelectChevron /></label><label className="relative block w-full md:w-44"><span className="sr-only">Filter by rate status</span><select value={status} onChange={(event) => { setStatus(event.target.value as typeof status); resetView() }} className="min-h-10 w-full appearance-none rounded-lg border border-slate-300 bg-white py-2 pl-3 pr-10 text-sm text-slate-700 outline-none focus:border-teal-600 focus-visible:ring-2 focus-visible:ring-teal-700"><option value="all">All Statuses</option><option value="approved">Approved</option><option value="provisional">Provisional</option></select><SelectChevron /></label></div>
    <div className="overflow-hidden rounded-xl border border-slate-200"><div className="hidden grid-cols-[minmax(9rem,.8fr)_minmax(15rem,1.35fr)_minmax(9rem,.7fr)_minmax(8rem,.6fr)_minmax(6rem,.4fr)] items-center gap-4 bg-slate-50 px-5 py-3 text-left text-xs font-semibold text-slate-500 lg:grid"><span>Size</span><span>Material</span><span role="columnheader" aria-sort={sortDirection ?? 'none'}><button type="button" onClick={toggleSort} className="inline-flex items-center gap-1.5 rounded-sm text-left font-semibold outline-none hover:text-slate-700 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2" aria-label={`Sort Current Rate; currently ${sortDirection ?? 'none'}`}><span>Current Rate</span><svg aria-hidden="true" viewBox="0 0 16 16" className="size-3.5 shrink-0 fill-none stroke-current stroke-[1.5]" strokeLinecap="round" strokeLinejoin="round">{sortDirection === 'ascending' ? <path d="m4.5 10 3.5-4 3.5 4" /> : sortDirection === 'descending' ? <path d="m4.5 6 3.5 4 3.5-4" /> : <><path d="m4.5 6.5 3.5-3 3.5 3" /><path d="m4.5 9.5 3.5 3 3.5-3" /></>}</svg></button></span><span>Status</span><span>Action</span></div>{pageRates.length > 0 ? pageRates.map((rate) => {
      const size = sizeById.get(rate.tarpaulin_size_id)
      const material = materialById.get(rate.tarpaulin_material_id)
      const editing = editingId === rate.id
      const rateName = `${size?.display_label ?? 'Unknown size'} · ${material?.display_name ?? 'Unknown material'}`
      return <Fragment key={rate.id}><div className="grid gap-3 border-t border-slate-200 px-4 py-3 first:border-t-0 lg:grid-cols-[minmax(9rem,.8fr)_minmax(15rem,1.35fr)_minmax(9rem,.7fr)_minmax(8rem,.6fr)_minmax(6rem,.4fr)] lg:items-center lg:gap-4 lg:px-5"><p className="text-sm font-semibold text-[#17365d]"><span className="mr-2 font-normal text-slate-500 lg:hidden">Size:</span>{size?.display_label ?? 'Unavailable'}</p><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 lg:hidden">Material:</span>{material?.display_name ?? 'Unavailable'}</p><p className="text-sm font-semibold text-slate-900"><span className="mr-2 font-normal text-slate-500 lg:hidden">Current rate:</span>{phpCurrency(rate.amount)}</p><div><span className="mr-2 text-sm text-slate-500 lg:hidden">Status:</span><PhotoStatusBadge provisional={rate.is_provisional} /></div><button type="button" onClick={() => { setEditingId(editing ? null : rate.id); setFeedback(null) }} aria-expanded={editing} aria-controls={`tarpaulin-rate-editor-${rate.id}`} className="min-h-9 justify-self-start rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">{editing ? 'Hide details' : 'Edit'}</button></div>{editing ? <div id={`tarpaulin-rate-editor-${rate.id}`} className="border-t border-slate-200 bg-slate-50 px-4 py-4 sm:px-5"><TarpaulinRateEditor rate={rate} rateName={rateName} onCancel={() => setEditingId(null)} onSuccess={(message) => { setEditingId(null); setFeedback(message) }} /></div> : null}</Fragment>
    }) : <p className="px-5 py-10 text-center text-sm text-slate-500">No rates found.</p>}
      <div className="flex flex-col gap-3 border-t border-slate-200 bg-white px-4 py-3 text-sm sm:flex-row sm:items-center sm:justify-between sm:px-5"><p className="text-slate-500">{firstResult}–{lastResult} of {visibleRates.length} rates</p>{pageCount > 1 ? <nav aria-label="Tarpaulin rate pages" className="flex flex-wrap items-center gap-1"><button type="button" onClick={() => { setPage((current) => Math.max(1, current - 1)); setEditingId(null) }} disabled={currentPage === 1} className="min-h-9 rounded-lg px-3 font-semibold text-slate-600 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-teal-700 disabled:cursor-not-allowed disabled:text-slate-300">Previous</button>{Array.from({ length: pageCount }, (_, index) => index + 1).map((pageNumber) => <button key={pageNumber} type="button" onClick={() => { setPage(pageNumber); setEditingId(null) }} aria-current={pageNumber === currentPage ? 'page' : undefined} className={`size-9 rounded-lg text-sm font-semibold outline-none focus-visible:ring-2 focus-visible:ring-teal-700 ${pageNumber === currentPage ? 'bg-teal-700 text-white' : 'text-slate-600 hover:bg-slate-100'}`}>{pageNumber}</button>)}<button type="button" onClick={() => { setPage((current) => Math.min(pageCount, current + 1)); setEditingId(null) }} disabled={currentPage === pageCount} className="min-h-9 rounded-lg px-3 font-semibold text-slate-600 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-teal-700 disabled:cursor-not-allowed disabled:text-slate-300">Next</button></nav> : null}</div>
    </div>
  </Section>
}

function tarpaulinAddonBasisLabel(basis: TarpaulinAddonOption['charging_basis']) {
  const labels: Record<TarpaulinAddonOption['charging_basis'], string> = { included_in_base: 'Included in base', per_submission: 'Per submission', per_piece: 'Per piece', per_eyelet: 'Per eyelet', per_linear_foot: 'Per linear foot' }
  return labels[basis]
}

function TarpaulinAddonStatus({ option, rate }: { option: TarpaulinAddonOption; rate?: TarpaulinAddonRate }) {
  if (!rate || option.is_provisional === rate.is_provisional) return <PhotoStatusBadge provisional={rate?.is_provisional ?? option.is_provisional} />
  return <div className="flex flex-wrap gap-1.5"><StatusBadge tone={option.is_provisional ? 'amber' : 'emerald'}>Option: {option.is_provisional ? 'Provisional' : 'Approved'}</StatusBadge><StatusBadge tone={rate.is_provisional ? 'amber' : 'emerald'}>Rate: {rate.is_provisional ? 'Provisional' : 'Approved'}</StatusBadge></div>
}

function TarpaulinAddonRateEditor({ option, rate, onSuccess }: { option: TarpaulinAddonOption; rate: TarpaulinAddonRate; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const [confirmation, setConfirmation] = useState({ amount: '', minimum: '', maximum: '', provisional: rate.is_provisional })
  const replaceRate = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(result.message)
    return result
  }
  const [state, action, pending] = useActionState(replaceRate, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    const formData = new FormData(event.currentTarget)
    setConfirmation({ amount: String(formData.get('amount') ?? ''), minimum: String(formData.get('minimum_extra_seconds') ?? ''), maximum: String(formData.get('maximum_extra_seconds') ?? ''), provisional: formData.get('is_provisional') === 'true' })
    dialogRef.current?.showModal()
  }
  const confirmReplacement = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }
  return <form ref={formRef} action={action} onSubmit={requestConfirmation} aria-busy={pending}>
    <input type="hidden" name="operation" value="addon_rate" /><input type="hidden" name="id" value={rate.id} />
    <div className="grid gap-1 text-sm text-slate-500 sm:grid-cols-2"><p>Current rate <span className="ml-2 font-semibold text-slate-900">{phpCurrency(rate.amount)}</span></p><p>Current extra time <span className="ml-2 font-semibold text-slate-900">{rate.minimum_extra_seconds}–{rate.maximum_extra_seconds} seconds</span></p></div>
    <div className="mt-4 grid gap-4 sm:grid-cols-2"><Field name="amount" title="New amount (PHP)" value={rate.amount} placeholder="Enter new rate" step="0.01" /><label className="block text-sm font-medium text-slate-700">Provisional state<div className="relative mt-1"><select name="is_provisional" defaultValue={String(rate.is_provisional)} className={`${fieldClass} appearance-none pr-10`}><option value="false">Approved</option><option value="true">Provisional</option></select><SelectChevron /></div></label><Field name="minimum_extra_seconds" title="New minimum extra seconds" value={rate.minimum_extra_seconds} placeholder="Enter minimum seconds" step="1" /><Field name="maximum_extra_seconds" title="New maximum extra seconds" value={rate.maximum_extra_seconds} placeholder="Enter maximum seconds" step="1" /></div>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <button type="submit" disabled={pending} className={`mt-4 ${buttonClass}`}>{pending ? 'Saving…' : 'Replace rate'}</button>
    <dialog ref={dialogRef} aria-labelledby={`replace-addon-rate-${rate.id}`} aria-describedby={`replace-addon-rate-description-${rate.id}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(34rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h3 id={`replace-addon-rate-${rate.id}`} className="text-lg font-extrabold text-[#17365d]">Replace add-on rate?</h3><p id={`replace-addon-rate-description-${rate.id}`} className="mt-3 text-sm leading-6 text-slate-600">You are about to replace the current rate for <span className="font-semibold text-slate-800">{option.display_name}</span>.</p><dl className="mt-4 space-y-2 rounded-lg bg-slate-50 p-4">{[['Current rate', phpCurrency(rate.amount)], ['New rate', phpCurrency(Number(confirmation.amount))], ['Minimum extra time', `${confirmation.minimum} seconds`], ['Maximum extra time', `${confirmation.maximum} seconds`], ['State', confirmation.provisional ? 'Provisional' : 'Approved']].map(([name, value]) => <div key={name} className="grid gap-1 text-sm sm:grid-cols-[9rem_minmax(0,1fr)]"><dt className="text-slate-500">{name}</dt><dd className="font-semibold text-slate-800">{value}</dd></div>)}</dl><p className="mt-4 text-sm leading-6 text-slate-500">This creates a new active rate version. The previous rate is preserved for historical records.</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmReplacement} disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Replace rate'}</button></div></dialog>
  </form>
}

function TarpaulinAddonAvailabilityEditor({ option, onSuccess }: { option: TarpaulinAddonOption; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const target = !option.is_active
  const changeAvailability = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(result.message)
    return result
  }
  const [state, action, pending] = useActionState(changeAvailability, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    dialogRef.current?.showModal()
  }
  const confirmAvailability = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }
  return <form ref={formRef} action={action} onSubmit={requestConfirmation} aria-busy={pending}>
    <input type="hidden" name="operation" value="addon_active" /><input type="hidden" name="code" value={option.code} /><input type="hidden" name="expected" value={String(option.is_active)} /><input type="hidden" name="target" value={String(target)} />
    <p className="text-sm text-slate-500">Current availability <span className="ml-2 font-semibold text-slate-900">{option.is_active ? 'Active' : 'Inactive'}</span></p><button type="submit" disabled={pending} className={`mt-4 ${target ? buttonClass : destructiveOutlineButtonClass}`}>{pending ? 'Saving…' : target ? 'Activate' : 'Deactivate'}</button>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <dialog ref={dialogRef} aria-labelledby={`addon-availability-${option.code}`} aria-describedby={`addon-availability-description-${option.code}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(30rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60"><div className="p-5 sm:p-6"><h3 id={`addon-availability-${option.code}`} className="text-lg font-extrabold text-[#17365d]">{target ? 'Activate' : 'Deactivate'} add-on?</h3><p id={`addon-availability-description-${option.code}`} className="mt-3 text-sm leading-6 text-slate-600">{target ? `This will make “${option.display_name}” available again for supported Tarpaulin selections.` : `This will make “${option.display_name}” unavailable for new or current unlocked selections. Existing historical records are preserved.`}</p></div><div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmAvailability} disabled={pending} className={target ? buttonClass : destructiveOutlineButtonClass}>{pending ? 'Saving…' : target ? 'Activate' : 'Deactivate'}</button></div></dialog>
  </form>
}

const tarpaulinAddonsGridClass = 'lg:grid-cols-[minmax(12rem,1.2fr)_minmax(10rem,.9fr)_minmax(8rem,.65fr)_minmax(12rem,1fr)_8rem]'

function TarpaulinAddonsSection({ options, rates }: { options: TarpaulinAddonOption[]; rates: TarpaulinAddonRate[] }) {
  const [expandedCode, setExpandedCode] = useState<TarpaulinAddonOption['code'] | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  const complete = (message: string) => { setExpandedCode(null); setFeedback(message) }
  return <Section id="tarpaulin-addons" title="Tarpaulin Add-ons" description="Review included features and manage optional Tarpaulin add-on availability and rates.">
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <div className="overflow-hidden rounded-xl border border-slate-200"><div className={`hidden items-center gap-4 bg-slate-50 px-5 py-3 text-left text-xs font-semibold text-slate-500 lg:grid ${tarpaulinAddonsGridClass}`}><span>Add-on</span><span>Charging Basis</span><span>Current Rate</span><span>Status</span><span className="text-right">Action</span></div>{options.map((option) => {
      const rate = rates.find((item) => item.addon_code === option.code)
      const fixed = option.code === 'four_corner_eyelets'
      const expanded = expandedCode === option.code
      return <Fragment key={option.code}><div className={`grid gap-3 border-t border-slate-200 px-4 py-3 first:border-t-0 lg:items-center lg:gap-4 lg:px-5 ${tarpaulinAddonsGridClass}`}><p className="text-sm font-semibold text-[#17365d]">{option.display_name}</p><p className="text-sm text-slate-700"><span className="mr-2 text-slate-500 lg:hidden">Charging basis:</span>{tarpaulinAddonBasisLabel(option.charging_basis)}</p><p className="text-sm font-semibold text-slate-900"><span className="mr-2 font-normal text-slate-500 lg:hidden">Current rate:</span>{rate ? phpCurrency(rate.amount) : 'Unavailable'}</p><div><span className="mr-2 text-sm text-slate-500 lg:hidden">Status:</span><TarpaulinAddonStatus option={option} rate={rate} /></div><button type="button" onClick={() => { setExpandedCode(expanded ? null : option.code); setFeedback(null) }} aria-expanded={expanded} aria-controls={`tarpaulin-addon-details-${option.code}`} className="min-h-9 justify-self-start whitespace-nowrap rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 lg:justify-self-end">{expanded ? 'Hide details' : fixed ? 'View details' : 'Edit'}</button></div>{expanded ? <div id={`tarpaulin-addon-details-${option.code}`} className="border-t border-slate-200 bg-slate-50 px-4 py-4 sm:px-5">{fixed ? <div><div className="flex items-start justify-between gap-3"><div><h3 className="font-bold text-[#17365d]">Four-corner eyelets</h3><p className="mt-1 text-sm leading-6 text-slate-500">Its included rate and timing are fixed by the Tarpaulin configuration contract.</p></div><PanelCloseButton close={() => setExpandedCode(null)} label="Close add-on details" /></div><dl className="mt-4 grid gap-3 text-sm sm:grid-cols-2 lg:grid-cols-4"><div><dt className="text-slate-500">Charging basis</dt><dd className="mt-1 font-semibold text-slate-800">Included in base</dd></div><div><dt className="text-slate-500">Availability</dt><dd className="mt-1 font-semibold text-slate-800">Always active / default</dd></div><div><dt className="text-slate-500">Current rate</dt><dd className="mt-1 font-semibold text-slate-800">{rate ? phpCurrency(rate.amount) : 'Unavailable'}</dd></div><div><dt className="text-slate-500">Extra time</dt><dd className="mt-1 font-semibold text-slate-800">{rate ? `${rate.minimum_extra_seconds}–${rate.maximum_extra_seconds} seconds` : 'Unavailable'}</dd></div></dl></div> : <div><div className="flex items-start justify-between gap-3"><div><h3 className="font-bold text-[#17365d]">Edit {option.display_name}</h3><p className="mt-1 text-sm leading-6 text-slate-500">Rate replacement and availability are independent operations.</p></div><PanelCloseButton close={() => setExpandedCode(null)} label="Close add-on editor" /></div><div className="mt-4 grid gap-5 lg:grid-cols-2"><section className="rounded-lg bg-white/80 p-4"><h4 className="text-sm font-bold text-[#17365d]">Rate</h4>{rate ? <div className="mt-3"><TarpaulinAddonRateEditor option={option} rate={rate} onSuccess={complete} /></div> : <p className="mt-3 text-sm text-slate-500">No active rate is available.</p>}</section><section className="rounded-lg bg-white/80 p-4"><h4 className="text-sm font-bold text-[#17365d]">Availability</h4><div className="mt-3"><TarpaulinAddonAvailabilityEditor option={option} onSuccess={complete} /></div></section></div></div>}</div> : null}</Fragment>
    })}</div>
  </Section>
}

type ProvisionalReviewCategory = 'all' | 'pricing' | 'configuration' | 'tarpaulin' | 'etc'
type ProvisionalReviewItem = {
  key: string
  kind: string
  identifier: string
  category: Exclude<ProvisionalReviewCategory, 'all'>
  title: string
  family: string
  currentValue: string
  availability: boolean | null
  details: Array<[string, string]>
}

const provisionalReviewGridClass = 'lg:grid-cols-[minmax(0,1.6fr)_minmax(0,1.25fr)_minmax(7rem,.65fr)_minmax(7rem,.65fr)_minmax(6.5rem,auto)]'

function ProvisionalAvailability({ active }: { active: boolean | null }) {
  if (active === null) return <span className="text-sm text-slate-400">Not applicable</span>
  return <StatusBadge tone={active ? 'emerald' : 'slate'}>{active ? 'Active' : 'Inactive'}</StatusBadge>
}

function ProvisionalApprovalForm({ item, onSuccess }: { item: ProvisionalReviewItem; onSuccess: (message: string) => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null)
  const formRef = useRef<HTMLFormElement>(null)
  const confirmedSubmission = useRef(false)
  const approveValue = async (previousState: ConfigurationActionState, formData: FormData) => {
    const result = await updateConfigurationAction(previousState, formData)
    if (result.status === 'success') onSuccess(`${item.title} approved successfully.`)
    return result
  }
  const [state, action, pending] = useActionState(approveValue, initial)
  const requestConfirmation = (event: React.FormEvent<HTMLFormElement>) => {
    if (confirmedSubmission.current) {
      confirmedSubmission.current = false
      return
    }
    event.preventDefault()
    dialogRef.current?.showModal()
  }
  const confirmApproval = () => {
    dialogRef.current?.close()
    confirmedSubmission.current = true
    formRef.current?.requestSubmit()
  }
  return <form ref={formRef} action={action} onSubmit={requestConfirmation} className="mt-5" aria-busy={pending}>
    <input type="hidden" name="operation" value="promote" />
    <input type="hidden" name="kind" value={item.kind} />
    <input type="hidden" name="identifier" value={item.identifier} />
    <button type="submit" disabled={pending} className={buttonClass}>{pending ? 'Saving…' : 'Approve value'}</button>
    {state.status === 'error' ? <StatusNotice tone="error" className="mt-3">{state.message}</StatusNotice> : null}
    <dialog ref={dialogRef} aria-labelledby={`approve-value-title-${item.key}`} aria-describedby={`approve-value-description-${item.key}`} onCancel={(event) => { if (pending) event.preventDefault() }} className="m-auto w-[min(28rem,calc(100%-2rem))] rounded-xl border-0 bg-white p-0 shadow-2xl backdrop:bg-slate-950/60">
      <div className="p-5 sm:p-6"><h3 id={`approve-value-title-${item.key}`} className="text-lg font-extrabold text-[#17365d]">Approve this value?</h3><p className="mt-3 font-semibold text-slate-800">{item.title}</p><p className="mt-1 text-sm leading-6 text-slate-600">{item.currentValue}</p><p id={`approve-value-description-${item.key}`} className="mt-4 text-sm leading-6 text-slate-500">This will change the configuration status from Provisional to Approved. It will not edit the value or change its availability.</p></div>
      <div className="flex justify-end gap-3 border-t border-slate-200 p-4"><button type="button" onClick={() => dialogRef.current?.close()} disabled={pending} className="min-h-10 rounded-lg border border-slate-300 bg-white px-4 text-sm font-semibold text-slate-700 outline-none hover:bg-slate-50 focus-visible:ring-2 focus-visible:ring-blue-700 disabled:opacity-60">Cancel</button><button type="button" onClick={confirmApproval} disabled={pending} className={buttonClass}>Approve</button></div>
    </dialog>
  </form>
}

function ProvisionalReviewPanel({ item, close, onSuccess }: { item: ProvisionalReviewItem; close: () => void; onSuccess: (message: string) => void }) {
  const panelRef = useRef<HTMLElement>(null)
  useEffect(() => { panelRef.current?.focus() }, [item.key])
  return <aside id="provisional-review-panel" ref={panelRef} tabIndex={-1} aria-labelledby="provisional-review-panel-title" className="rounded-xl border border-slate-200 bg-slate-50 p-4 outline-none shadow-sm sm:p-5 xl:sticky xl:top-24 xl:self-start">
    <div className="flex items-start justify-between gap-3"><div><div className="flex flex-wrap items-center gap-2"><h3 id="provisional-review-panel-title" className="text-lg font-bold text-[#17365d]">{item.title}</h3><EtcBaselineStatusBadge provisional /></div><p className="mt-2 text-sm leading-6 text-slate-600">Review this {item.family.toLowerCase()} value before approval.</p></div><PanelCloseButton close={close} label="Close provisional review" /></div>
    <dl className="mt-5 grid gap-4 text-sm sm:grid-cols-2 xl:grid-cols-1"><div><dt className="text-xs font-semibold uppercase tracking-wide text-slate-400">Current value</dt><dd className="mt-1 font-semibold leading-6 text-slate-800">{item.currentValue}</dd></div><div><dt className="text-xs font-semibold uppercase tracking-wide text-slate-400">Availability</dt><dd className="mt-2"><ProvisionalAvailability active={item.availability} /></dd></div><div><dt className="text-xs font-semibold uppercase tracking-wide text-slate-400">Status</dt><dd className="mt-2"><EtcBaselineStatusBadge provisional /></dd></div>{item.details.map(([term, value]) => <div key={term}><dt className="text-xs font-semibold uppercase tracking-wide text-slate-400">{term}</dt><dd className="mt-1 font-medium leading-6 text-slate-700">{value}</dd></div>)}</dl>
    <div className="mt-5 rounded-lg border border-blue-100 bg-blue-50 px-4 py-3 text-sm leading-6 text-blue-900">Approving changes this configuration status from Provisional to Approved. It does not edit the value, change availability, or recalculate historical data.</div>
    <ProvisionalApprovalForm key={item.key} item={item} onSuccess={onSuccess} />
  </aside>
}

function ProvisionalReviewSection({ items, total }: { items: ProvisionalReviewItem[]; total: number }) {
  const [category, setCategory] = useState<ProvisionalReviewCategory>('all')
  const [page, setPage] = useState(1)
  const [reviewKey, setReviewKey] = useState<string | null>(null)
  const [feedback, setFeedback] = useState<string | null>(null)
  useEffect(() => {
    if (!feedback) return
    const timeout = window.setTimeout(() => setFeedback(null), 4000)
    return () => window.clearTimeout(timeout)
  }, [feedback])
  const categories: Array<{ id: ProvisionalReviewCategory; label: string }> = [
    { id: 'all', label: 'All' },
    { id: 'pricing', label: 'Pricing' },
    { id: 'configuration', label: 'Services / Configuration' },
    { id: 'tarpaulin', label: 'Tarpaulin' },
    { id: 'etc', label: 'ETC Baselines' },
  ]
  const countFor = (id: ProvisionalReviewCategory) => id === 'all' ? items.length : items.filter((item) => item.category === id).length
  const filteredItems = category === 'all' ? items : items.filter((item) => item.category === category)
  const pageSize = 10
  const pageCount = Math.max(1, Math.ceil(filteredItems.length / pageSize))
  const currentPage = Math.min(page, pageCount)
  const pageItems = filteredItems.slice((currentPage - 1) * pageSize, currentPage * pageSize)
  const firstResult = filteredItems.length === 0 ? 0 : (currentPage - 1) * pageSize + 1
  const lastResult = Math.min(currentPage * pageSize, filteredItems.length)
  const reviewItem = items.find((item) => item.key === reviewKey) ?? null
  const selectCategory = (next: ProvisionalReviewCategory) => { setCategory(next); setPage(1); setReviewKey(null) }
  const selectPage = (next: number) => { setPage(next); setReviewKey(null) }
  return <Section id="provisional" title="Provisional Review" description="Review provisional configuration values before approving their current status. Approval does not edit values, change availability, or recalculate historical data.">
    {feedback ? <StatusNotice tone="success" className="mb-4 font-medium">{feedback}</StatusNotice> : null}
    <div className="mb-5"><span className="inline-flex rounded-full bg-amber-50 px-3 py-1.5 text-sm font-semibold text-amber-800 ring-1 ring-inset ring-amber-200">{total} pending {total === 1 ? 'item' : 'items'}</span></div>
    {items.length === 0 ? <div className="rounded-xl border border-dashed border-slate-300 bg-slate-50 px-5 py-10 text-center"><p className="font-semibold text-[#17365d]">No provisional configuration values require review.</p></div> : <>
      <div role="tablist" aria-label="Provisional review categories" className="mb-5 flex max-w-full gap-1 overflow-x-auto rounded-xl bg-slate-100 p-1">{categories.map((entry) => <button key={entry.id} type="button" role="tab" aria-selected={category === entry.id} onClick={() => selectCategory(entry.id)} className={`min-h-10 shrink-0 rounded-lg px-4 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 ${category === entry.id ? 'bg-white text-[#17365d] shadow-sm' : 'text-slate-600 hover:bg-white/60 hover:text-[#17365d]'}`}>{entry.label} <span className="ml-1 text-xs text-slate-500">({countFor(entry.id)})</span></button>)}</div>
      <div className={`grid gap-5 ${reviewItem ? 'xl:grid-cols-[minmax(0,1fr)_minmax(20rem,.42fr)]' : ''}`}><div className="min-w-0 overflow-hidden rounded-xl border border-slate-200 bg-white"><div className={`hidden items-center gap-4 border-b border-slate-200 bg-slate-50 px-5 py-3 text-left text-xs font-semibold uppercase tracking-wide text-slate-500 lg:grid ${provisionalReviewGridClass}`}><span>Configuration</span><span>Current value</span><span>Availability</span><span>Status</span><span>Action</span></div>{pageItems.length > 0 ? pageItems.map((item) => <div key={item.key} className={`grid gap-3 border-b border-slate-100 px-5 py-3.5 last:border-b-0 lg:items-center lg:gap-4 ${provisionalReviewGridClass}`}><div><p className="text-sm font-semibold text-[#17365d]">{item.title}</p><p className="mt-0.5 text-xs text-slate-500">{item.family}</p></div><p className="text-sm font-medium leading-6 text-slate-700"><span className="mr-2 text-slate-500 lg:hidden">Current value:</span>{item.currentValue}</p><div><span className="mr-2 text-sm text-slate-500 lg:hidden">Availability:</span><ProvisionalAvailability active={item.availability} /></div><div><span className="mr-2 text-sm text-slate-500 lg:hidden">Status:</span><EtcBaselineStatusBadge provisional /></div><button type="button" onClick={() => setReviewKey(item.key)} aria-expanded={reviewKey === item.key} aria-controls="provisional-review-panel" className="min-h-9 justify-self-start rounded-lg px-3 text-sm font-semibold text-teal-700 outline-none transition-colors hover:bg-teal-50 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2">Review</button></div>) : <p className="px-5 py-10 text-center text-sm text-slate-500">No provisional items in this category.</p>}
        <div className="flex flex-col gap-3 border-t border-slate-200 bg-white px-5 py-3 text-sm sm:flex-row sm:items-center sm:justify-between"><p className="text-slate-500">{firstResult}–{lastResult} of {filteredItems.length} pending {filteredItems.length === 1 ? 'item' : 'items'}</p>{pageCount > 1 ? <nav aria-label="Provisional review pages" className="flex flex-wrap items-center gap-1"><button type="button" onClick={() => selectPage(Math.max(1, currentPage - 1))} disabled={currentPage === 1} className="min-h-9 rounded-lg px-3 font-semibold text-slate-600 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-teal-700 disabled:cursor-not-allowed disabled:text-slate-300">Previous</button>{Array.from({ length: pageCount }, (_, index) => index + 1).map((pageNumber) => <button key={pageNumber} type="button" onClick={() => selectPage(pageNumber)} aria-current={pageNumber === currentPage ? 'page' : undefined} className={`size-9 rounded-lg text-sm font-semibold outline-none focus-visible:ring-2 focus-visible:ring-teal-700 ${pageNumber === currentPage ? 'bg-teal-700 text-white' : 'text-slate-600 hover:bg-slate-100'}`}>{pageNumber}</button>)}<button type="button" onClick={() => selectPage(Math.min(pageCount, currentPage + 1))} disabled={currentPage === pageCount} className="min-h-9 rounded-lg px-3 font-semibold text-slate-600 outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-teal-700 disabled:cursor-not-allowed disabled:text-slate-300">Next</button></nav> : null}</div>
      </div>{reviewItem ? <ProvisionalReviewPanel item={reviewItem} close={() => setReviewKey(null)} onSuccess={(message) => { setReviewKey(null); setFeedback(message) }} /> : null}</div>
    </>}
  </Section>
}

export function GlobalConfigurationManagement({ configuration: c, physicalInventory, requestIds }: { configuration: GlobalConfiguration; physicalInventory: PhysicalInventoryConfiguration | null; requestIds: { standard: string; tarpaulin: string } }) {
  const activeMaterials = c.tarpaulin_materials.filter((row) => asBoolean(row.is_active))
  const activeSizes = c.tarpaulin_sizes.filter((row) => asBoolean(row.is_active))
  const tierById = new Map(c.coverage_tiers.map((row) => [String(row.id), row]))
  const optionById = new Map(c.photo_print_options.map((row) => [String(row.id), row]))
  const provisionalGroups: Array<[string, string, ConfigurationRow[], Exclude<ProvisionalReviewCategory, 'all'>]> = [
    ['service', 'Services', c.services, 'configuration'], ['coverage_tier', 'Coverage tiers', c.coverage_tiers, 'configuration'],
    ['document_rate', 'Document rates', c.document_print_rates, 'pricing'], ['book_binding_rate', 'Book Binding rules', c.book_binding_rates, 'pricing'],
    ['photo_option', 'Photo options', c.photo_print_options, 'configuration'], ['photo_print_rate', 'Photo rates', c.photo_print_rates, 'pricing'],
    ['finishing_rate', 'Finishing rates', c.finishing_rates, 'pricing'], ['tarpaulin_size', 'Tarpaulin sizes', c.tarpaulin_sizes, 'tarpaulin'],
    ['tarpaulin_material', 'Tarpaulin materials', c.tarpaulin_materials, 'tarpaulin'], ['tarpaulin_rate', 'Tarpaulin rates', c.tarpaulin_rates, 'tarpaulin'],
    ['tarpaulin_addon_option', 'Tarpaulin add-ons', c.tarpaulin_addon_options, 'tarpaulin'], ['tarpaulin_addon_rate', 'Tarpaulin add-on rates', c.tarpaulin_addon_rates, 'tarpaulin'],
    ['etc_baseline', 'Global ETC baselines', c.etc_baselines, 'etc'],
  ]
  const totalProvisional = Object.values(c.provisional_counts).reduce((sum, count) => sum + count, 0)
  const currentIdentityKinds = new Set(['service', 'coverage_tier', 'photo_option', 'tarpaulin_size', 'tarpaulin_material', 'tarpaulin_addon_option'])
  const provisionalItem = (kind: string, family: string, category: Exclude<ProvisionalReviewCategory, 'all'>, row: ConfigurationRow): ProvisionalReviewItem => {
    const amount = phpCurrency(Number(row.amount))
    const identifier = String(row.id ?? row.code)
    const availability = currentIdentityKinds.has(kind) && typeof row.is_active === 'boolean' ? row.is_active : null
    const base = { key: `${kind}:${identifier}`, kind, identifier, category, family, availability, details: [] as Array<[string, string]> }
    switch (kind) {
      case 'document_rate': {
        const service = row.service_code === 'bw_print' ? 'B&W Print' : row.service_code === 'colored_print' ? 'Colored Print' : 'Document rate'
        const tier = tierById.get(String(row.coverage_tier_id))
        return { ...base, title: `${service} — ${tier?.display_name ?? tier?.tier_code ?? 'Rate'}`, currentValue: [row.paper_size ? etcDisplayValue(String(row.paper_size)) : null, amount].filter(Boolean).join(' · '), details: [['Coverage tier', String(tier?.display_name ?? tier?.tier_code ?? 'Unavailable')]] }
      }
      case 'book_binding_rate':
        return { ...base, title: `${row.paper_size ? etcDisplayValue(String(row.paper_size)) : 'Book Binding'} rule`, currentValue: `Base ${phpCurrency(Number(row.base_amount))} · ${row.base_page_limit} pages`, details: [['Additional block', `${row.additional_block_pages} pages · ${phpCurrency(Number(row.additional_block_amount))}`], ['Partial block policy', etcDisplayValue(String(row.partial_block_policy))]] }
      case 'photo_print_rate': {
        const option = optionById.get(String(row.photo_option_id))
        return { ...base, title: option?.display_name ?? 'Photo Print rate', currentValue: [row.material ? etcDisplayValue(String(row.material)) : null, amount].filter(Boolean).join(' · '), details: [['Photo option', option?.display_name ?? 'Unavailable']] }
      }
      case 'finishing_rate': {
        const option = c.finishing_options.find((entry) => entry.code === row.finishing_code)
        return { ...base, title: option?.display_name ?? 'Finishing rate', currentValue: amount, details: option ? [['Charging basis', etcDisplayValue(option.charging_basis)]] : [] }
      }
      case 'tarpaulin_rate': {
        const size = c.tarpaulin_sizes.find((item) => item.id === row.tarpaulin_size_id)
        const material = c.tarpaulin_materials.find((item) => item.id === row.tarpaulin_material_id)
        return { ...base, title: `${size?.display_label ?? 'Tarpaulin'} rate`, currentValue: [material?.display_name, amount].filter(Boolean).join(' · '), details: [['Size', size?.display_label ?? 'Unavailable'], ['Material', material?.display_name ?? 'Unavailable']] }
      }
      case 'tarpaulin_addon_rate': {
        const option = c.tarpaulin_addon_options.find((entry) => entry.code === row.addon_code)
        return { ...base, title: `${option?.display_name ?? 'Tarpaulin add-on'} rate`, currentValue: amount, details: [['Extra time', `${row.minimum_extra_seconds}–${row.maximum_extra_seconds} seconds`]] }
      }
      case 'service':
        return { ...base, title: String(row.display_name), currentValue: `${etcDisplayValue(String(row.queue_lane))} queue · ${etcDisplayValue(String(row.estimate_mode))}`, details: [['Customer access', [row.allows_registered_orders ? 'Registered' : null, row.allows_walk_in_orders ? 'Walk-in' : null].filter(Boolean).join(' and ') || 'Unavailable'], ['Maximum files', String(row.maximum_files)]] }
      case 'coverage_tier':
        return { ...base, title: String(row.display_name), currentValue: etcDisplayValue(String(row.trigger_type)), details: [['Service', row.service_code === 'bw_print' ? 'B&W Print' : 'Colored Print']] }
      case 'photo_option':
        return { ...base, title: String(row.display_name), currentValue: row.description ? String(row.description) : etcDisplayValue(String(row.category)), details: [['Category', etcDisplayValue(String(row.category))]] }
      case 'tarpaulin_size':
        return { ...base, title: String(row.display_label), currentValue: `${row.area_sq_ft} sq ft`, details: [['Dimensions', `${row.short_side_ft} × ${row.long_side_ft} ft`]] }
      case 'tarpaulin_material':
        return { ...base, title: String(row.display_name), currentValue: `${row.weight_oz} oz${row.is_default ? ' · Default material' : ''}`, details: row.description ? [['Description', String(row.description)]] : [] }
      case 'tarpaulin_addon_option':
        return { ...base, title: String(row.display_name), currentValue: etcDisplayValue(String(row.charging_basis)), details: row.description ? [['Description', String(row.description)]] : [] }
      case 'etc_baseline': {
        const baseline = row as GlobalEtcBaseline
        return { ...base, title: etcBaselineTitle(baseline.baseline_code), currentValue: etcDurationSummary(baseline), details: [['Calculation basis', etcDisplayValue(baseline.calculation_basis)], ['Queue lane', etcDisplayValue(baseline.queue_lane)], ['Calculation mode', etcDisplayValue(baseline.calculation_mode)]] }
      }
      default:
        return { ...base, title: label(row.display_name ?? row.display_label ?? row.baseline_code ?? row.tier_code ?? row.code ?? kind.replaceAll('_', ' ')), currentValue: 'Current configuration', details: [] }
    }
  }
  const provisionalItems = provisionalGroups.flatMap(([kind, family, rows, category]) => rows
    .filter((row) => row.is_provisional === true && (currentIdentityKinds.has(kind) || row.is_active === true))
    .map((row) => provisionalItem(kind, family, category, row)))
  if (c.tarpaulin_settings.is_provisional) provisionalItems.push({ key: 'tarpaulin_settings:1', kind: 'tarpaulin_settings', identifier: '1', category: 'tarpaulin', title: 'Tarpaulin settings', family: 'Tarpaulin configuration', currentValue: `${c.tarpaulin_settings.minimum_short_side_ft}–${c.tarpaulin_settings.maximum_short_side_ft} × ${c.tarpaulin_settings.minimum_long_side_ft}–${c.tarpaulin_settings.maximum_long_side_ft} ft`, availability: null, details: [['Minimum billable area', `${c.tarpaulin_settings.minimum_billable_area_sq_ft} sq ft`], ['Maximum quantity', String(c.tarpaulin_settings.maximum_quantity)], ['Recommended resolution', `${c.tarpaulin_settings.recommended_resolution_dpi} DPI`]] })

  return <main className="mx-auto max-w-7xl space-y-6 px-4 py-8 sm:px-8">
    <header><h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl lg:text-[2.5rem]">Global Configuration</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600 sm:text-base">Manage current global settings and rates for future or unlocked submissions.</p></header>

    <ShopSettingsSection settings={c.shop_settings} />

    <ServiceAvailabilitySection services={c.services} />

    <section aria-labelledby="printing-heading" className="space-y-6"><h2 id="printing-heading" className="text-2xl font-bold text-[#17365d]">Printing</h2>
    <StandardPricingSection tiers={c.coverage_tiers} rates={c.document_print_rates} />

    <BookBindingRulesSection rules={c.book_binding_rates} />

    <PhotoPrintSection options={c.photo_print_options} rates={c.photo_print_rates} v5={physicalInventory?.physical_model_version === 5} />

    <FinishingConfigurationSection options={c.finishing_options} rates={c.finishing_rates} />

    <PhysicalInventoryPrinting configuration={physicalInventory} requestIds={requestIds} />
    </section>

    <TarpaulinSettingsSection settings={c.tarpaulin_settings} />

    <TarpaulinSizesSection sizes={c.tarpaulin_sizes} activeMaterials={activeMaterials} />

    <TarpaulinMaterialsSection materials={c.tarpaulin_materials} activeSizes={activeSizes} />

    <TarpaulinRatesSection rates={c.tarpaulin_rates} sizes={c.tarpaulin_sizes} materials={c.tarpaulin_materials} />

    <TarpaulinAddonsSection options={c.tarpaulin_addon_options} rates={c.tarpaulin_addon_rates} />

    <EtcBaselinesSection baselines={c.etc_baselines} />

    <ProvisionalReviewSection items={provisionalItems} total={totalProvisional} />
  </main>
}
