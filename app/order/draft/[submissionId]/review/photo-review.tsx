import Link from '@/web/link'

import { CustomerHeader } from '../../../../../components/layout/customer-branding-header'
import { formatPhp } from '../../../../../lib/order/registered-customer-book-binding-cost'
import { photoAddOnLabel, type PhotoCostPreview } from '../../../../../lib/order/registered-customer-photo-print'
import { registeredCustomerDraftPath, registeredCustomerPaymentPath } from '../../../../../lib/order/registered-customer-submission'
import { ProceedButton } from './proceed-button'

export function PhotoReview({ preview }: { preview: PhotoCostPreview }) {
  const photo = preview.photo_configuration
  const locked = preview.status === 'payment_pending' && preview.is_locked
  return <>
    <CustomerHeader variant="order" showBranchLink={false} activeSubmissionId={locked ? undefined : preview.submission_id} />
    <main className="min-h-screen bg-white px-5 py-8 sm:px-8 sm:py-12">
      <div className="mx-auto max-w-5xl">
        <Link href={locked ? registeredCustomerPaymentPath(preview.submission_id) : registeredCustomerDraftPath(preview.submission_id)} className="inline-flex min-h-11 items-center text-sm font-semibold text-[#315fdc] hover:underline">← {locked ? 'Return to Payment' : 'Return to Photo Setup'}</Link>
        <header className="mt-5 text-center"><p className="text-sm font-bold uppercase tracking-[0.18em] text-teal-700">{locked ? 'Accepted order summary' : 'Review before payment'}</p><h1 className="mt-3 text-4xl font-bold text-[#19285f]">Cost Breakdown</h1><p className="mt-3 text-lg text-slate-700">{locked ? 'This authoritative Photo configuration is locked while payment is pending.' : 'Confirm the protected database calculation before proceeding.'}</p></header>
        {locked ? <p role="status" className="mt-6 rounded-xl border border-blue-200 bg-blue-50 p-4 text-center font-semibold text-blue-950">The uploaded image, Photo configuration, accepted rates, ETC inputs, cost items, and total are locked.</p> : null}
        <section className="mt-8 overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-md">
          <div className="grid gap-px bg-slate-200 sm:grid-cols-2 lg:grid-cols-4">
            {[
              ['Branch', preview.branch.name], ['Service', 'Photo Print'],
              [photo.mode === 'package' ? 'Package' : 'Size', photo.option_name],
              [photo.quantity_label, String(photo.sets_or_pieces)],
            ].map(([label, value]) => <div key={label} className="bg-[#edf0ff] p-5"><p className="text-xs font-semibold uppercase tracking-wide text-slate-500">{label}</p><p className="mt-2 font-bold text-[#19285f]">{value}</p></div>)}
          </div>
          <div className="p-5 sm:p-7">
            <h2 className="text-xl font-bold text-[#19285f]">Production configuration</h2>
            <dl className="mt-4 grid gap-3 rounded-xl bg-slate-50 p-5 sm:grid-cols-2">
              <div><dt className="text-sm text-slate-500">Dimensions</dt><dd className="font-semibold">{photo.dimensions}</dd></div>
              <div><dt className="text-sm text-slate-500">Material</dt><dd className="font-semibold">{photo.material_display_name}</dd></div>
              <div><dt className="text-sm text-slate-500">Total physical output</dt><dd className="font-semibold">{photo.total_physical_pieces} pieces</dd></div>
              {photo.mode === 'package' ? <div><dt className="text-sm text-slate-500">White Background</dt><dd className="font-semibold">Required and included</dd></div> : null}
            </dl>
            {photo.components.length ? <div className="mt-4 rounded-xl border border-slate-200 p-4"><p className="font-semibold">Package inclusion</p><ul className="mt-2 space-y-1 text-sm text-slate-700">{photo.components.map((component) => <li key={component.size_code}>{component.quantity} {component.quantity === 1 ? 'piece' : 'pieces'} of {component.display_name} per set · {component.total_quantity} total</li>)}</ul></div> : null}
            {photo.mode === 'package' ? <div className="mt-4"><p className="font-semibold">Editing add-ons</p><p className="mt-1 text-sm text-slate-700">{photo.selected_add_ons.length ? photo.selected_add_ons.map(photoAddOnLabel).join(', ') : 'None'}</p>{photo.name_to_display !== null ? <p className="mt-2 text-sm"><span className="text-slate-500">Name to Display:</span> <strong>{photo.name_to_display}</strong></p> : null}</div> : null}
            <div className="mt-5 rounded-xl border border-slate-200 bg-slate-50 p-4"><p className="font-semibold">Uploaded original photo</p><p className="mt-1 text-sm text-slate-600">{preview.files[0]?.original_file_name}</p></div>
            <h2 className="mt-8 text-xl font-bold text-[#19285f]">Itemized Cost</h2>
            <div className="mt-4 overflow-x-auto rounded-xl border border-slate-200"><table className="w-full min-w-[560px] text-left"><thead className="bg-[#c7d4ff] text-xs uppercase text-[#19285f]"><tr><th className="px-4 py-3">Description</th><th className="px-4 py-3 text-right">Quantity</th><th className="px-4 py-3 text-right">Unit</th><th className="px-4 py-3 text-right">Amount</th></tr></thead><tbody className="divide-y">{preview.cost_items.map((item) => <tr key={item.id}><td className="px-4 py-4">{item.description}</td><td className="px-4 py-4 text-right">{item.quantity}</td><td className="px-4 py-4 text-right">{formatPhp(item.unit_amount)}</td><td className="px-4 py-4 text-right font-bold">{formatPhp(item.line_amount)}</td></tr>)}</tbody></table></div>
            <div className="mt-6 flex items-center justify-between border-t border-slate-200 pt-5 text-xl font-bold text-[#19285f]"><span>Total Amount</span><span>{formatPhp(preview.total_amount)}</span></div>
          </div>
        </section>
        <div className="mx-auto mt-7 max-w-xl">{locked ? <Link href={registeredCustomerPaymentPath(preview.submission_id)} className="flex min-h-12 items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white">Return to Payment</Link> : <ProceedButton submissionId={preview.submission_id} serviceCode="photo_print" />}</div>
      </div>
    </main>
  </>
}
