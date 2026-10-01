'use client'

import { useActionState, useState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'
import { updateConfigurationAction, type ConfigurationActionState } from '../../app/super-admin/configuration/actions'
import type { ConfigurationRow, GlobalConfiguration } from '../../lib/super-admin/global-configuration'

const initial: ConfigurationActionState = { status: 'idle', message: '' }
const label = (value: unknown) => String(value ?? '—').replaceAll('_', ' ')
const inputValue = (value: unknown) => value === null || value === undefined ? '' : String(value)
const asBoolean = (value: unknown) => value === true
const sectionClass = 'rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6'
const fieldClass = 'min-h-11 w-full rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700'
const buttonClass = 'min-h-11 rounded-lg bg-teal-700 px-4 py-2 text-sm font-semibold text-white hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:opacity-60'

function Section({ id, title, children }: { id: string; title: string; children: React.ReactNode }) {
  return <section id={id} aria-labelledby={`${id}-title`} className={`${sectionClass} scroll-mt-24`}>
    <h2 id={`${id}-title`} className="mb-4 text-xl font-bold text-[#17365d]">{title}</h2>{children}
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

function Field({ name, title, value, step = 'any', min = '0', type = 'number', required = true }: {
  name: string; title: string; value: unknown; step?: string; min?: string; type?: 'number' | 'text'; required?: boolean
}) {
  return <label className="block text-sm font-medium text-slate-700">{title}
    <input name={name} type={type} step={type === 'number' ? step : undefined} min={type === 'number' ? min : undefined} defaultValue={inputValue(value)} required={required} className={`mt-1 ${fieldClass}`} />
  </label>
}

function Flag({ name = 'is_provisional', value }: { name?: string; value: unknown }) {
  return <label className="block text-sm font-medium text-slate-700">Provisional state
    <select name={name} defaultValue={String(value)} className={`mt-1 ${fieldClass}`}>
      <option value="true">Provisional</option><option value="false">Approved</option>
    </select>
  </label>
}

function Badge({ provisional }: { provisional: unknown }) {
  return provisional === true ? <span className="rounded-full bg-amber-100 px-2 py-1 text-xs font-semibold text-amber-900">Provisional</span> : null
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
        <select value={String(rates[String(row.id)]?.is_provisional ?? true)} onChange={(event) => setRates((current) => ({ ...current, [String(row.id)]: { amount: current[String(row.id)]?.amount ?? '', is_provisional: event.target.value === 'true' } }))} className={`mt-1 ${fieldClass}`}><option value="true">Provisional</option><option value="false">Approved</option></select>
      </label>
    </div>)}
    <input type="hidden" name="rates" value={JSON.stringify(rows.map((row) => ({ [axis]: String(row.id), amount: Number(rates[String(row.id)]?.amount ?? ''), is_provisional: rates[String(row.id)]?.is_provisional ?? true })))} />
  </fieldset>
}

function RateCard({ row, operation, title, extra }: { row: ConfigurationRow; operation: string; title: string; extra?: React.ReactNode }) {
  return <div className="rounded-xl border border-slate-200 p-4">
    <div className="mb-3 flex flex-wrap items-center gap-2"><h3 className="font-semibold text-[#17365d]">{title}</h3><Badge provisional={row.is_provisional} /></div>
    <p className="mb-3 text-sm text-slate-600">Current: PHP {inputValue(row.amount)}</p>
    <ActionForm operation={operation} hidden={{ id: String(row.id) }} button="Replace rate">
      <div className="grid gap-3 sm:grid-cols-2"><Field name="amount" title="New amount (PHP)" value={row.amount} step="0.01" /><Flag value={row.is_provisional} /></div>
      {extra}
    </ActionForm>
  </div>
}

export function GlobalConfigurationManagement({ configuration: c }: { configuration: GlobalConfiguration }) {
  const activeMaterials = c.tarpaulin_materials.filter((row) => asBoolean(row.is_active))
  const activeSizes = c.tarpaulin_sizes.filter((row) => asBoolean(row.is_active))
  const defaultMaterial = activeMaterials.find((row) => asBoolean(row.is_default))
  const sectionLinks = [
    ['shop', 'Shop Settings'], ['services', 'Service Availability'], ['pricing', 'Standard Pricing'],
    ['book', 'Book Binding Rules'], ['photo', 'Photo Print'], ['finishing', 'Finishing'],
    ['tarpaulin-settings', 'Tarpaulin Settings'], ['tarpaulin-sizes', 'Tarpaulin Sizes'],
    ['tarpaulin-materials', 'Tarpaulin Materials'], ['tarpaulin-rates', 'Tarpaulin Rates'],
    ['tarpaulin-addons', 'Tarpaulin Add-ons'], ['etc', 'ETC Baselines'], ['provisional', 'Provisional Review'],
  ]
  const tierById = new Map(c.coverage_tiers.map((row) => [String(row.id), row]))
  const optionById = new Map(c.photo_print_options.map((row) => [String(row.id), row]))
  const provisionalGroups: Array<[string, string, ConfigurationRow[]]> = [
    ['service', 'Services', c.services], ['coverage_tier', 'Coverage tiers', c.coverage_tiers],
    ['document_rate', 'Document rates', c.document_print_rates], ['book_binding_rate', 'Book Binding rules', c.book_binding_rates],
    ['photo_option', 'Photo options', c.photo_print_options], ['photo_print_rate', 'Photo rates', c.photo_print_rates],
    ['finishing_rate', 'Finishing rates', c.finishing_rates], ['tarpaulin_size', 'Tarpaulin sizes', c.tarpaulin_sizes],
    ['tarpaulin_material', 'Tarpaulin materials', c.tarpaulin_materials], ['tarpaulin_rate', 'Tarpaulin rates', c.tarpaulin_rates],
    ['tarpaulin_addon_option', 'Tarpaulin add-ons', c.tarpaulin_addon_options], ['tarpaulin_addon_rate', 'Tarpaulin add-on rates', c.tarpaulin_addon_rates],
    ['etc_baseline', 'Global ETC baselines', c.etc_baselines],
  ]
  const totalProvisional = Object.values(c.provisional_counts).reduce((sum, count) => sum + count, 0)
  const currentIdentityKinds = new Set(['service', 'coverage_tier', 'photo_option', 'tarpaulin_size', 'tarpaulin_material', 'tarpaulin_addon_option'])
  const provisionalLabel = (kind: string, row: ConfigurationRow) => {
    const amount = `PHP ${inputValue(row.amount)}`
    switch (kind) {
      case 'document_rate': {
        const service = row.service_code === 'bw_print' ? 'B&W' : row.service_code === 'colored_print' ? 'Colored' : 'Document rate'
        const tier = tierById.get(String(row.coverage_tier_id))
        return [service, row.paper_size ? label(row.paper_size) : null, tier?.display_name ?? tier?.tier_code, amount].filter(Boolean).join(' · ')
      }
      case 'book_binding_rate':
        return `${row.paper_size ? label(row.paper_size) : 'Book binding rate'} · Base PHP ${inputValue(row.base_amount)}`
      case 'photo_print_rate': {
        const option = optionById.get(String(row.photo_option_id))
        return [option?.display_name ?? 'Photo rate', row.material ? label(row.material) : null, amount].filter(Boolean).join(' · ')
      }
      case 'finishing_rate':
        return `${c.finishing_options.find((option) => option.code === row.finishing_code)?.display_name ?? 'Finishing rate'} · ${amount}`
      case 'tarpaulin_rate': {
        const size = c.tarpaulin_sizes.find((item) => item.id === row.tarpaulin_size_id)
        const material = c.tarpaulin_materials.find((item) => item.id === row.tarpaulin_material_id)
        return [size?.display_label ?? 'Tarpaulin rate', material?.display_name, amount].filter(Boolean).join(' · ')
      }
      case 'tarpaulin_addon_rate':
        return `${c.tarpaulin_addon_options.find((option) => option.code === row.addon_code)?.display_name ?? 'Tarpaulin add-on rate'} · ${amount}`
      default:
        return label(row.display_name ?? row.display_label ?? row.baseline_code ?? row.tier_code ?? row.code ?? kind.replaceAll('_', ' '))
    }
  }

  return <main className="mx-auto max-w-7xl space-y-6 px-4 py-8 sm:px-8">
    <header><h1 className="text-3xl font-extrabold text-[#17365d]">Global Configuration</h1><p className="mt-2 text-slate-600">Manage current global settings and rates for future or unlocked submissions.</p></header>
    <nav aria-label="Configuration sections" className="flex flex-wrap gap-2">{sectionLinks.map(([id, title]) => <a key={id} href={`#${id}`} className="rounded-full border border-slate-300 bg-white px-3 py-2 text-sm text-[#17365d] hover:bg-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-700">{title}</a>)}</nav>

    <Section id="shop" title="Shop Settings">
      <ActionForm operation="shop" hidden={{ expected_updated_at: String(c.shop_settings.updated_at) }} button="Save shop settings">
      <div className="grid gap-3 sm:grid-cols-2"><Field name="shop_name" title="Shop name" value={c.shop_settings.shop_name} type="text" /><Field name="tagline" title="Tagline" value={c.shop_settings.tagline ?? ''} type="text" required={false} /></div>
        <label className="block text-sm font-medium text-slate-700">Show pricing<select name="show_pricing" defaultValue={String(c.shop_settings.show_pricing)} className={`mt-1 ${fieldClass}`}><option value="true">Yes</option><option value="false">No</option></select></label>
      </ActionForm>
      <p className="mt-4 text-sm text-slate-600">Currency: PHP. Logo bucket: {label(c.shop_settings.logo_bucket)}. Logo path: {label(c.shop_settings.logo_object_path)}.</p>
    </Section>

    <Section id="services" title="Service Availability">
      <p className="mb-4 text-sm text-slate-600">Deactivation blocks new submissions and unlocked drafts from Proceed. Existing locked/historical records are preserved.</p>
      <div className="grid gap-4 lg:grid-cols-2">{c.services.map((service) => <div key={String(service.code)} className="rounded-xl border border-slate-200 p-4">
        <h3 className="font-semibold text-[#17365d]">{label(service.display_name)} <Badge provisional={service.is_provisional} /></h3>
        <p className="my-2 text-sm text-slate-600">{label(service.code)} · {service.is_active ? 'Active' : 'Inactive'} · {label(service.queue_lane)} lane · {label(service.estimate_mode)} estimate</p>
        <dl className="mb-3 grid grid-cols-2 gap-2 text-xs text-slate-600"><div>Registered: {String(service.allows_registered_orders)}</div><div>Walk-in: {String(service.allows_walk_in_orders)}</div><div>AFA: {String(service.requires_afa)}</div><div>Maximum files: {label(service.maximum_files)}</div><div>Maximum file bytes: {label(service.maximum_file_size_bytes)}</div><div>Extensions: {Array.isArray(service.allowed_extensions) ? service.allowed_extensions.join(', ') : ''}</div><div>MIME types: {Array.isArray(service.allowed_mime_types) ? service.allowed_mime_types.join(', ') : ''}</div></dl>
        <ActionForm operation="service" hidden={{ code: String(service.code), expected: String(service.is_active), target: String(!service.is_active) }} button={service.is_active ? 'Deactivate service' : 'Activate service'}>
          {service.is_active && <label className="flex items-center gap-2 text-sm text-slate-700"><input type="checkbox" name="confirmation" value="deactivate" required /> Confirm deactivation</label>}
        </ActionForm>
      </div>)}</div>
    </Section>

    <Section id="pricing" title="Standard Pricing">
      <div className="mb-5 grid gap-3 sm:grid-cols-2">{['bw_print', 'colored_print'].map((code) => <div key={code}><h3 className="mb-2 font-semibold text-[#17365d]">{code === 'bw_print' ? 'B&W Print' : 'Colored Print'} coverage tiers</h3><ul className="space-y-2">{c.coverage_tiers.filter((tier) => tier.service_code === code).map((tier) => <li key={String(tier.id)} className="rounded-lg bg-slate-50 p-2 text-sm">{label(tier.display_name)} ({label(tier.tier_code)}): {label(tier.trigger_type)} {tier.minimum_coverage_pct !== null ? `${tier.minimum_coverage_pct}–${tier.maximum_coverage_pct}%` : ''} <Badge provisional={tier.is_provisional} /></li>)}</ul></div>)}</div>
      <div className="grid gap-4 lg:grid-cols-2">{c.document_print_rates.map((rate) => {
        const tier = tierById.get(String(rate.coverage_tier_id))
        const fixed = ['bw_blank', 'bw_logo', 'colored_blank'].includes(String(tier?.tier_code))
        const title = `${rate.service_code === 'bw_print' ? 'B&W' : 'Colored'} · ${label(rate.paper_size)} · ${label(tier?.tier_code)}`
        return fixed ? <div key={String(rate.id)} className="rounded-xl border border-slate-200 p-4"><h3 className="font-semibold text-[#17365d]">{title} — fixed</h3><p className="text-sm text-slate-600">PHP {inputValue(rate.amount)}</p></div> : <RateCard key={String(rate.id)} row={rate} operation="document_rate" title={title} />
      })}</div>
    </Section>

    <Section id="book" title="Book Binding Rules">
      <p className="mb-4 text-sm text-slate-600">Changes apply to future and unlocked calculations only.</p>
      <div className="grid gap-4 lg:grid-cols-2">{c.book_binding_rates.map((rate) => <div key={String(rate.id)} className="rounded-xl border border-slate-200 p-4"><h3 className="mb-3 font-semibold text-[#17365d]">{label(rate.paper_size)} paper <Badge provisional={rate.is_provisional} /></h3>
        <ActionForm operation="book_rate" hidden={{ id: String(rate.id) }} button="Replace Book Binding rule">
          <div className="grid gap-3 sm:grid-cols-2"><Field name="base_page_limit" title="Base page limit" value={rate.base_page_limit} step="1" /><Field name="base_amount" title="Base amount (PHP)" value={rate.base_amount} step="0.01" /><Field name="additional_block_pages" title="Additional block pages" value={rate.additional_block_pages} step="1" /><Field name="additional_block_amount" title="Additional block amount (PHP)" value={rate.additional_block_amount} step="0.01" /><Field name="title_line_threshold" title="Title line threshold" value={rate.title_line_threshold} step="1" /><Field name="name_count_threshold" title="Name count threshold" value={rate.name_count_threshold} step="1" /><Field name="cover_surcharge_amount" title="Cover surcharge (PHP)" value={rate.cover_surcharge_amount} step="0.01" /><Flag value={rate.is_provisional} /></div>
          <label className="block text-sm font-medium text-slate-700">Partial block policy<select name="partial_block_policy" defaultValue={String(rate.partial_block_policy)} className={`mt-1 ${fieldClass}`}><option value="started_block">Started block</option><option value="completed_block">Completed block</option></select></label>
        </ActionForm>
      </div>)}</div>
    </Section>

    <Section id="photo" title="Photo Print">
      <h3 className="mb-2 font-semibold text-[#17365d]">Photo options (review only)</h3>
      <div className="mb-5 grid gap-3 lg:grid-cols-3">{c.photo_print_options.map((option) => <div key={String(option.id)} className="rounded-xl border border-slate-200 p-4 text-sm"><strong>{label(option.display_name)}</strong> <Badge provisional={option.is_provisional} /><p className="mt-1 text-slate-600">{label(option.category)} · {option.is_orderable ? 'Orderable' : 'Display only'} · {option.is_active ? 'Active' : 'Inactive'}</p><p className="text-slate-600">Included: {label(option.included_quantity)} · Material: {label(option.default_material)}</p><details className="mt-2"><summary className="cursor-pointer text-teal-800">Review configuration</summary><pre className="mt-2 overflow-auto rounded bg-slate-50 p-2 text-xs">{JSON.stringify(option.configuration, null, 2)}</pre></details></div>)}</div>
      <h3 className="mb-2 font-semibold text-[#17365d]">Current Photo rates</h3><div className="grid gap-4 lg:grid-cols-2">{c.photo_print_rates.map((rate) => <RateCard key={String(rate.id)} row={rate} operation="photo_rate" title={`${label(optionById.get(String(rate.photo_option_id))?.display_name)} · ${label(rate.material)}`} />)}</div>
    </Section>

    <Section id="finishing" title="Finishing Configuration"><div className="grid gap-4 lg:grid-cols-3">{c.finishing_options.map((option) => {
      const rate = c.finishing_rates.find((item) => item.finishing_code === option.code)
      return <div key={String(option.code)} className="rounded-xl border border-slate-200 p-4"><h3 className="font-semibold text-[#17365d]">{label(option.display_name)}</h3><p className="mb-3 text-sm text-slate-600">Charging basis: {label(option.charging_basis)} · {option.is_active ? 'Active' : 'Inactive'}</p><ActionForm operation="finishing_active" hidden={{ code: String(option.code), expected: String(option.is_active), target: String(!option.is_active) }} button={option.is_active ? 'Deactivate' : 'Activate'} />{rate && <div className="mt-4"><RateCard row={rate} operation="finishing_rate" title="Current rate" /></div>}</div>
    })}</div></Section>

    <Section id="tarpaulin-settings" title="Tarpaulin Settings"><p className="mb-3 text-sm text-slate-600">Measurement: ft · Production days: calendar days. Existing active sizes must remain valid.</p><ActionForm operation="tarpaulin_settings" hidden={{ expected_updated_at: String(c.tarpaulin_settings.updated_at) }} button="Save Tarpaulin settings"><div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">{[
      ['minimum_short_side_ft', 'Minimum short side (ft)'], ['minimum_long_side_ft', 'Minimum long side (ft)'], ['maximum_short_side_ft', 'Maximum short side (ft)'], ['maximum_long_side_ft', 'Maximum long side (ft)'], ['minimum_billable_area_sq_ft', 'Minimum billable area (sq ft)'], ['dimension_increment_ft', 'Dimension increment (ft)'], ['maximum_quantity', 'Maximum quantity'], ['recommended_resolution_dpi', 'Recommended resolution (DPI)'],
    ].map(([name, title]) => <Field key={name} name={name} title={title} value={c.tarpaulin_settings[name]} step={['maximum_quantity', 'recommended_resolution_dpi'].includes(name) ? '1' : '0.01'} />)}</div></ActionForm></Section>

    <Section id="tarpaulin-sizes" title="Tarpaulin Sizes"><div className="grid gap-4 lg:grid-cols-2">{c.tarpaulin_sizes.map((size) => <div key={String(size.id)} className="rounded-xl border border-slate-200 p-4"><h3 className="font-semibold text-[#17365d]">{label(size.display_label)} <Badge provisional={size.is_provisional} /></h3><p className="mb-3 text-sm text-slate-600">{inputValue(size.short_side_ft)} × {inputValue(size.long_side_ft)} ft · {size.is_active ? 'Active' : 'Inactive'}</p><ActionForm operation="size_active" hidden={{ id: String(size.id), expected: String(size.is_active), target: String(!size.is_active) }} button={size.is_active ? 'Deactivate size' : 'Activate size'}>{size.is_active ? <label className="flex items-center gap-2 text-sm"><input type="checkbox" name="confirmation" value="deactivate" required /> Confirm deactivation</label> : <MatrixFields axis="material_id" rows={activeMaterials} />}</ActionForm></div>)}</div>
      <div className="mt-5 rounded-xl border border-slate-200 p-4"><h3 className="mb-3 font-semibold text-[#17365d]">Create fixed size</h3><ActionForm operation="create_size" button="Create size and complete rates"><div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4"><Field name="code" title="Code" value="" type="text" /><Field name="display_label" title="Display label" value="" type="text" /><Field name="short_side_ft" title="Short side (ft)" value="" step="0.01" /><Field name="long_side_ft" title="Long side (ft)" value="" step="0.01" /><Field name="sort_order" title="Sort order" value="0" step="1" /><Flag value={true} /></div><MatrixFields axis="material_id" rows={activeMaterials} /></ActionForm></div>
    </Section>

    <Section id="tarpaulin-materials" title="Tarpaulin Materials"><p className="mb-4 text-sm text-slate-600">Existing material identities and inventory mappings are fixed.</p><div className="grid gap-4 lg:grid-cols-3">{c.tarpaulin_materials.map((material) => <div key={String(material.id)} className="rounded-xl border border-slate-200 p-4"><h3 className="font-semibold text-[#17365d]">{label(material.display_name)} <Badge provisional={material.is_provisional} /></h3><p className="mb-3 text-sm text-slate-600">{label(material.code)} · {label(material.weight_oz)} oz · {material.is_active ? 'Active' : 'Inactive'}{material.is_default ? ' · Default' : ''}<br />Inventory item: {label(material.inventory_item_id)}</p>{!material.is_default && <ActionForm operation="material_active" hidden={{ id: String(material.id), expected: String(material.is_active), target: String(!material.is_active) }} button={material.is_active ? 'Deactivate material' : 'Activate material'}>{material.is_active ? <label className="flex items-center gap-2 text-sm"><input type="checkbox" name="confirmation" value="deactivate" required /> Confirm deactivation</label> : <MatrixFields axis="size_id" rows={activeSizes} />}</ActionForm>}{material.is_active && !material.is_default && defaultMaterial && <div className="mt-3"><ActionForm operation="default_material" hidden={{ expected: String(defaultMaterial.id), target: String(material.id) }} button="Make default" /></div>}</div>)}</div></Section>

    <Section id="tarpaulin-rates" title="Tarpaulin Rates"><div className="grid gap-4 lg:grid-cols-3">{c.tarpaulin_rates.map((rate) => <RateCard key={String(rate.id)} row={rate} operation="tarpaulin_rate" title={`${label(c.tarpaulin_sizes.find((size) => size.id === rate.tarpaulin_size_id)?.display_label)} · ${label(c.tarpaulin_materials.find((material) => material.id === rate.tarpaulin_material_id)?.display_name)}`} extra={<Field name="provisional_note" title="Provisional note" value={rate.provisional_note ?? ''} type="text" required={false} />} />)}</div></Section>

    <Section id="tarpaulin-addons" title="Tarpaulin Add-ons"><div className="grid gap-4 lg:grid-cols-2">{c.tarpaulin_addon_options.map((addon) => {
      const rate = c.tarpaulin_addon_rates.find((item) => item.addon_code === addon.code)
      const fixed = addon.code === 'four_corner_eyelets'
      return <div key={String(addon.code)} className="rounded-xl border border-slate-200 p-4"><h3 className="font-semibold text-[#17365d]">{label(addon.display_name)} <Badge provisional={addon.is_provisional} /></h3><p className="mb-3 text-sm text-slate-600">{label(addon.charging_basis)} · {addon.is_default ? 'Default' : 'Optional'} · {addon.is_active ? 'Active' : 'Inactive'}</p>{fixed ? <p className="text-sm text-slate-600">Included in base. Amount and timing are fixed: PHP {inputValue(rate?.amount)}.</p> : <><ActionForm operation="addon_active" hidden={{ code: String(addon.code), expected: String(addon.is_active), target: String(!addon.is_active) }} button={addon.is_active ? 'Deactivate add-on' : 'Activate add-on'} />{rate && <div className="mt-4"><h4 className="mb-2 text-sm font-semibold">Current rate: PHP {inputValue(rate.amount)}</h4><ActionForm operation="addon_rate" hidden={{ id: String(rate.id) }} button="Replace add-on rate"><div className="grid gap-3 sm:grid-cols-2"><Field name="amount" title="Amount (PHP)" value={rate.amount} step="0.01" /><Field name="minimum_extra_seconds" title="Minimum extra seconds" value={rate.minimum_extra_seconds} step="1" /><Field name="maximum_extra_seconds" title="Maximum extra seconds" value={rate.maximum_extra_seconds} step="1" /><Flag value={rate.is_provisional} /></div></ActionForm></div>}</>}</div>
    })}</div></Section>

    <Section id="etc" title="Global ETC Baselines"><p className="mb-4 text-sm text-slate-600">Only global baselines are listed. Changes do not recalculate historical estimates.</p><div className="grid gap-4 lg:grid-cols-2">{c.etc_baselines.map((baseline) => <div key={String(baseline.id)} className="rounded-xl border border-slate-200 p-4"><h3 className="font-semibold text-[#17365d]">{label(baseline.baseline_code)} <Badge provisional={baseline.is_provisional} /></h3><p className="mb-3 text-sm text-slate-600">{label(baseline.baseline_type)} · {label(baseline.service_code ?? baseline.finishing_code)} · {label(baseline.queue_lane)} · {label(baseline.calculation_mode)} · {label(baseline.calculation_basis)}</p><ActionForm operation="etc" hidden={{ id: String(baseline.id) }} button="Replace global baseline"><div className="grid gap-3 sm:grid-cols-3"><Field name="minimum_duration_seconds" title="Minimum seconds" value={baseline.minimum_duration_seconds} step="1" /><Field name="maximum_duration_seconds" title="Maximum seconds" value={baseline.maximum_duration_seconds} step="1" /><Flag value={baseline.is_provisional} /></div></ActionForm></div>)}</div></Section>

    <Section id="provisional" title={`Provisional Review (${totalProvisional})`}><p className="mb-4 text-sm text-slate-600">Promote one current value after review. Historical locked snapshots remain unchanged.</p>{c.tarpaulin_settings.is_provisional && <div className="mb-3 rounded-xl border border-amber-200 p-3"><span className="mr-3 text-sm">Tarpaulin settings</span><ActionForm operation="promote" hidden={{ kind: 'tarpaulin_settings', identifier: '1' }} button="Promote settings" /></div>}
      <div className="grid gap-4 lg:grid-cols-2">{provisionalGroups.map(([kind, title, rows]) => {
        const pending = rows.filter((row) => row.is_provisional === true && (currentIdentityKinds.has(kind) || row.is_active === true))
        if (pending.length === 0) return null
        return <div key={kind} className="rounded-xl border border-slate-200 p-4"><h3 className="mb-3 font-semibold text-[#17365d]">{title} ({pending.length})</h3><div className="space-y-3">{pending.map((row) => <div key={String(row.id ?? row.code)} className="border-t border-slate-100 pt-3"><p className="mb-2 text-sm">{provisionalLabel(kind, row)} {row.is_active === false && <span className="ml-2 rounded bg-slate-100 px-2 py-0.5 text-xs font-medium text-slate-700">Inactive</span>}</p><ActionForm operation="promote" hidden={{ kind, identifier: String(row.id ?? row.code) }} button="Promote value" /></div>)}</div></div>
      })}</div>
    </Section>
  </main>
}
