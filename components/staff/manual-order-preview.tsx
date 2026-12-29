'use client'

import Link from '@/web/link'
import { useState } from 'react'

const services = [
  { code: 'bw_print', label: 'B&W Print', description: 'Black-and-white document printing.', fields: ['Paper Size', 'Copies', 'Finishing'], processing: 'Document validation, canonical PDF processing and trusted file analysis are not connected.' },
  { code: 'colored_print', label: 'Colored Print', description: 'Color document printing.', fields: ['Paper Size', 'Optional Paper', 'Copies', 'Finishing'], processing: 'Document validation, canonical PDF processing and trusted Colored analysis are not connected.' },
  { code: 'book_binding', label: 'Book Binding', description: 'Printed and bound documents.', fields: ['Paper Size', 'Copies', 'Title Lines on Cover', 'Names on Cover'], processing: 'Document validation, canonical PDF processing and the existing Book Binding workflow are not connected.' },
  { code: 'photo_print', label: 'Photo Print', description: 'Photo packages and loose prints.', fields: ['Photo Print mode', 'Select a package', 'Number of sets', 'Photo option', 'Photo paper', 'Pieces', 'Optional editing add-ons'], processing: 'Photo validation and processing are not connected. Photo Print remains outside automated document analysis.' },
] as const

const stages = ['Service Selection', 'File Intake', 'Configuration', 'Cost Summary', 'Payment & Confirmation', 'Standard Queue'] as const
const uploadMethods = [
  { title: 'QR Upload', description: 'The customer scans a code to open this order’s temporary upload portal.', action: 'Generate upload QR' },
  { title: 'Browser Link Upload', description: 'The customer opens a browser link to the same temporary upload portal.', action: 'Create upload link' },
  { title: 'Staff Direct Upload', description: 'Staff selects files on an authorized staff-operated device, independently of customer portal access.', action: 'Choose staff files' },
] as const

const focusClass = 'outline-none focus-visible:ring-2 focus-visible:ring-blue-700 focus-visible:ring-offset-2'
const disabledButtonClass = 'mt-4 min-h-11 w-full cursor-not-allowed rounded-lg border border-slate-300 bg-slate-100 px-4 py-2 text-sm font-semibold text-slate-500'

export function ManualOrderPreview() {
  const [serviceCode, setServiceCode] = useState<(typeof services)[number]['code']>('bw_print')
  const [stage, setStage] = useState(0)
  const service = services.find(item => item.code === serviceCode) ?? services[0]

  return (
    <main className="min-w-0 px-4 py-7 sm:px-6 lg:px-8 lg:py-10">
      <div className="mx-auto min-w-0 max-w-[90rem]">
        <Link href="/staff/orders" className={`inline-flex min-h-11 items-center rounded-lg text-sm font-semibold text-blue-700 hover:underline ${focusClass}`}>
          <span aria-hidden="true" className="mr-2">←</span> Back to Orders
        </Link>
        <header className="mt-3 flex flex-wrap items-start justify-between gap-4">
          <div>
            <h1 className="text-3xl font-extrabold tracking-tight text-[#19285f] sm:text-4xl">Manual Order</h1>
            <p className="mt-2 max-w-2xl text-slate-600">Preview staff-assisted Walk-in ordering, from service selection to production handoff.</p>
          </div>
          <span className="rounded-full border border-amber-200 bg-amber-50 px-4 py-2 text-sm font-bold text-amber-950">Nonoperational preview</span>
        </header>

        <aside aria-label="Preview availability" className="mt-6 rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm leading-6 text-amber-950">
          <p className="font-bold">Local development preview · These workflow controls do not create an order.</p>
          <p>The separate protected draft entry may create an active submission when its database contracts are installed. Files, configuration, prices and payments remain unavailable here. Refreshing resets preview navigation, while active drafts are listed separately above.</p>
        </aside>

        <nav aria-label="Conceptual Manual Order workflow" className="mt-6">
          <ol className="grid gap-2 sm:grid-cols-2 xl:grid-cols-6">
            {stages.map((label, index) => (
              <li key={label} className="min-w-0">
                <button type="button" onClick={() => setStage(index)} aria-current={stage === index ? 'step' : undefined} aria-controls="manual-preview-section"
                  className={`flex min-h-14 w-full items-center gap-3 rounded-xl border p-3 text-left text-sm font-semibold ${focusClass} ${stage === index ? 'border-blue-600 bg-blue-50 text-[#19285f]' : 'border-slate-200 bg-white text-slate-600 hover:border-blue-300'}`}>
                  <span aria-hidden="true" className={`grid size-7 shrink-0 place-items-center rounded-full ${stage === index ? 'bg-[#315fdc] text-white' : 'bg-slate-100 text-slate-600'}`}>{index + 1}</span>
                  {label}
                </button>
              </li>
            ))}
          </ol>
        </nav>
        <p className="mt-3 text-sm text-slate-500">Preview sections only. Moving between sections does not advance an order or complete a business action.</p>

        <div className="mt-5 grid min-w-0 items-start gap-6 xl:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
          <section id="manual-preview-section" aria-labelledby="manual-stage-heading" className="min-w-0 rounded-xl border border-slate-200 bg-white p-5 sm:p-6">
            <p className="text-xs font-bold uppercase tracking-wide text-teal-700" aria-live="polite">Current preview section · {stage + 1} of {stages.length}</p>
            <h2 id="manual-stage-heading" className="mt-2 text-2xl font-extrabold text-[#19285f]">{stages[stage]}</h2>

            {stage === 0 && (
              <fieldset className="mt-5">
                <legend className="text-sm text-slate-600">Choose a service to explore its presentation. This selection stays in memory.</legend>
                <div className="mt-4 grid gap-3 sm:grid-cols-2">
                  {services.map(item => (
                    <label key={item.code} className="relative min-w-0 cursor-pointer">
                      <input type="radio" name="preview-service" value={item.code} checked={serviceCode === item.code} onChange={() => setServiceCode(item.code)} className="peer sr-only" />
                      <span className="flex h-full min-h-28 flex-col rounded-xl border border-slate-200 p-4 transition peer-checked:border-blue-600 peer-checked:bg-blue-50 peer-focus-visible:ring-2 peer-focus-visible:ring-blue-700 peer-focus-visible:ring-offset-2 hover:border-blue-300">
                        <span className="font-bold text-[#19285f]">{item.label}</span>
                        <span className="mt-2 text-sm leading-6 text-slate-600">{item.description}</span>
                      </span>
                    </label>
                  ))}
                </div>
                <p className="mt-5 text-sm leading-6 text-slate-600">Staff will configure the service on the customer’s behalf. A customer account or Guest Session will not be required.</p>
              </fieldset>
            )}

            {stage === 1 && (
              <div className="mt-5 space-y-5">
                <p id="upload-unavailable" className="text-sm leading-6 text-slate-600">All three methods are unavailable in this preview. No file is selected, uploaded, registered, validated or analyzed.</p>
                <div className="grid gap-3 lg:grid-cols-3">
                  {uploadMethods.map((method, index) => (
                    <section key={method.title} aria-labelledby={`upload-method-${index}`} className="flex min-w-0 flex-col rounded-xl border border-slate-200 p-4">
                      <h3 id={`upload-method-${index}`} className="font-bold text-[#19285f]">{method.title}</h3>
                      <p id={`upload-description-${index}`} className="mt-2 flex-1 text-sm leading-6 text-slate-600">{method.description}</p>
                      <button type="button" disabled aria-describedby={`upload-description-${index} upload-unavailable`} className={disabledButtonClass}>{method.action}</button>
                    </section>
                  ))}
                </div>
                <p className="rounded-lg bg-teal-50 p-4 text-sm leading-6 text-teal-950">QR and browser-link access will share one temporary order-specific portal. Staff Direct Upload will work independently. No code, URL or access credential has been issued here.</p>
                <div className="rounded-lg border border-dashed border-slate-300 p-4">
                  <h3 className="font-semibold text-slate-800">File status: No files registered</h3>
                  <p className="mt-2 text-sm leading-6 text-slate-600">Upload registration, validation and analysis completion are separate future states. {service.processing}</p>
                </div>
              </div>
            )}

            {stage === 2 && (
              <div className="mt-5">
                <p id="configuration-unavailable" className="text-sm leading-6 text-slate-600">{service.label} configuration layout. Live options and validated-file details are unavailable; no configuration has been selected or saved.</p>
                {serviceCode === 'photo_print' && <p className="mt-3 text-sm text-slate-600">The existing modes are Package and Loose Photo Print. Applicable package, material and editing options will come from the service configuration.</p>}
                <fieldset disabled aria-describedby="configuration-unavailable" className="mt-5 grid gap-4 sm:grid-cols-2">
                  <legend className="sr-only">{service.label} configuration preview</legend>
                  {service.fields.map(label => (
                    <label key={label} className="min-w-0 text-sm font-semibold text-slate-700">
                      {label}
                      {(['Copies', 'Title Lines on Cover', 'Names on Cover', 'Number of sets', 'Pieces'] as readonly string[]).includes(label) ? (
                        <input type="text" disabled placeholder="Unavailable in preview" className="mt-2 block min-h-11 w-full min-w-0 cursor-not-allowed rounded-lg border border-slate-300 bg-slate-50 px-3 text-sm font-normal text-slate-500 placeholder:text-slate-500" />
                      ) : (
                        <select disabled defaultValue="" className="order-select mt-2 block min-h-11 w-full min-w-0 cursor-not-allowed rounded-lg border border-slate-300 bg-slate-50 px-3 text-sm font-normal text-slate-500">
                          <option value="">Unavailable in preview</option>
                        </select>
                      )}
                    </label>
                  ))}
                </fieldset>
                {(serviceCode === 'bw_print' || serviceCode === 'colored_print') && <p className="mt-4 text-sm leading-6 text-slate-600">Finishing availability and any applicable “Pages to laminate” selection require live configuration and validated file details.</p>}
                <button type="button" disabled aria-describedby="configuration-unavailable" className={disabledButtonClass}>Save configuration unavailable</button>
              </div>
            )}

            {stage === 3 && (
              <div className="mt-5">
                <p className="text-sm leading-6 text-slate-600">Review will use the existing protected service pricing and a locked quote. No manual calculator or price override is provided.</p>
                <dl className="mt-5 divide-y divide-slate-200 rounded-xl border border-slate-200 px-4">
                  {[
                    ['Chosen service', service.label],
                    ['File status', 'No files registered'],
                    ['Selected configuration', 'Not configured'],
                    ['Authoritative pricing', 'Unavailable — pricing is not connected'],
                    ['Total amount', 'Unavailable'],
                  ].map(([label, value]) => <div key={label} className="grid gap-1 py-4 sm:grid-cols-2"><dt className="text-sm text-slate-600">{label}</dt><dd className="break-words text-sm font-semibold text-[#19285f]">{value}</dd></div>)}
                </dl>
                <p id="quote-unavailable" className="mt-4 text-sm text-slate-600">No quote has been calculated or locked.</p>
                <button type="button" disabled aria-describedby="quote-unavailable" className={disabledButtonClass}>Lock quote unavailable</button>
              </div>
            )}

            {stage === 4 && (
              <div className="mt-5 space-y-5">
                <div className="rounded-xl border border-teal-200 bg-teal-50 p-5">
                  <h3 className="font-bold text-[#123f5b]">Payment & Confirmation</h3>
                  <p className="mt-2 text-sm leading-6 text-teal-950">The approved counter methods are Cash and the printing shop’s own GCash QR. Both require staff verification of the full locked amount. No deposit, partial payment, installment or PayMongo checkout is available.</p>
                </div>
                <dl className="grid gap-3 text-sm"><div className="flex flex-wrap justify-between gap-2"><dt className="text-slate-600">Full amount due</dt><dd className="font-bold text-[#19285f]">Unavailable</dd></div><div className="flex flex-wrap justify-between gap-2"><dt className="text-slate-600">Receipt</dt><dd className="font-semibold text-slate-700">Not created</dd></div></dl>
                <label className="flex items-start gap-3 rounded-lg border border-blue-100 bg-blue-50/40 p-4 text-sm font-light text-slate-700"><input type="checkbox" disabled className="mt-1" />I confirm the full payment has been received and verified.</label>
                <p id="payment-unavailable" className="text-sm leading-6 text-slate-600">Payment selection and confirmation are unavailable. The future protected transaction must create the final order, full verified receipt, confirmation and queue entry together.</p>
                <button type="button" disabled aria-describedby="payment-unavailable" className={disabledButtonClass}>Confirm Payment &amp; Submit Order unavailable</button>
              </div>
            )}

            {stage === 5 && (
              <div className="mt-5 space-y-4 text-sm leading-6 text-slate-600">
                <p className="rounded-lg border border-slate-200 bg-slate-50 p-4 font-semibold text-slate-800">No order has entered the Standard Queue.</p>
                <p>After protected full Cash or shop-owned GCash confirmation, Manual Orders will use existing Standard Queue capacity, fairness, completion estimates and production operations.</p>
                <p>Claiming and release will use protected staff authority without a Guest Session. Existing inventory consumption and revenue recording remain authoritative.</p>
                <p>Queue position, estimated completion, claim details and release actions are unavailable in this preview.</p>
                <button type="button" disabled className={disabledButtonClass}>Production handoff unavailable</button>
              </div>
            )}

            <div className="mt-7 flex flex-wrap items-center justify-between gap-3 border-t border-slate-200 pt-5">
              <button type="button" onClick={() => setStage(stage - 1)} disabled={stage === 0} className={`min-h-11 rounded-lg border border-slate-300 px-4 text-sm font-semibold text-slate-700 hover:bg-slate-50 disabled:cursor-not-allowed disabled:opacity-40 ${focusClass}`}>Previous section</button>
              <button type="button" onClick={() => setStage(stage + 1)} disabled={stage === stages.length - 1} className={`min-h-11 rounded-lg bg-[#315fdc] px-4 text-sm font-bold text-white hover:bg-[#2449b5] disabled:cursor-not-allowed disabled:opacity-40 ${focusClass}`}>Next preview section</button>
            </div>
          </section>

          <aside aria-label="Manual Order preview summary" className="min-w-0 space-y-5">
            <section className="rounded-xl border border-slate-200 bg-white p-5">
              <h2 className="text-lg font-extrabold text-[#19285f]">Preview summary</h2>
              <dl className="mt-4 space-y-4 text-sm">
                <div><dt className="text-slate-500">Service</dt><dd className="mt-1 font-semibold text-slate-800">{service.label}</dd></div>
                <div><dt className="text-slate-500">Entry pathway</dt><dd className="mt-1 font-semibold text-slate-800">Staff-initiated Walk-in</dd></div>
                <div><dt className="text-slate-500">Files / configuration</dt><dd className="mt-1 text-slate-700">No files · Not configured</dd></div>
                <div className="border-t border-slate-200 pt-4"><dt className="text-slate-500">Total amount</dt><dd className="mt-1 text-xl font-bold text-[#19285f]">Unavailable</dd></div>
              </dl>
            </section>
            <section className="rounded-xl border border-slate-200 bg-white p-5 text-sm leading-6 text-slate-600">
              <h2 className="text-lg font-extrabold text-[#19285f]">Draft and terminal behavior</h2>
              <p className="mt-3"><strong className="text-slate-800">Active, unfinished drafts:</strong> future continuity will allow an authorized Branch Admin in the same branch to continue. Browser closure or refresh alone will not abandon a draft.</p>
              <p className="mt-3"><strong className="text-slate-800">Leave an unpaid order:</strong> confirming LEAVE permanently abandons an eligible unpaid draft or locked quote. Any payment attempt or final order prevents draft abandonment.</p>
              <p className="mt-3"><strong className="text-slate-800">Authorized cancellation after confirmation:</strong> terminal and permanently nonrecoverable. No reopening, editing, conversion or resumption; a new transaction needs a new Manual Order.</p>
              <p id="terminal-unavailable" className="mt-3">Future terminal transitions revoke temporary upload access and remove the order from active workspaces while retaining necessary history. No real draft exists here; abandonment and cancellation are unavailable.</p>
              <button type="button" disabled aria-describedby="terminal-unavailable" className={disabledButtonClass}>Abandon unpaid draft unavailable</button>
            </section>
            <section className="rounded-xl border border-teal-200 bg-teal-50 p-5 text-sm leading-6 text-teal-950">
              <h2 className="text-lg font-extrabold text-[#123f5b]">Future file lifecycle</h2>
              <p className="mt-3">Abandoned Manual files will use the approved shared secure cleanup lifecycle after implementation.</p>
              <p className="mt-3">For all four Manual services, completed-order files become eligible for deletion one hour after authoritative database completion, never before. Physical removal may occur later because of safety verification or retries.</p>
              <p className="mt-3 font-semibold">Cleanup is not active in this preview.</p>
              <p className="mt-3">Required audit and financial history stays. Original files on customer and staff devices are not deleted. This one-hour rule does not cover paid cancellations.</p>
            </section>
          </aside>
        </div>
      </div>
    </main>
  )
}
