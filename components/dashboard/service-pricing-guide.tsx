import type { ReactNode } from 'react'
import { getPublicShopBranding } from '../../lib/public/shop-branding'

const documentBlackWhite = [
  ['Minimum Text Only (No Logo)', '₱1.50'],
  ['With Logo and Scan Copies', '₱1.50'],
  ['Whole page', '₱1.50'],
  ['Half Page', '₱1.50'],
  ['1/4 Page', '₱1.50'],
]

const coloredPrint = [
  ['Blank', 'True blank page', '₱0.00'],
  ['Minimum Color', '>0–17.29%', '₱5.00'],
  ['Quarter Color', '17.30–26.73%', '₱8.00'],
  ['Medium Color', '26.74–40.97%', '₱10.00'],
  ['Whole Color', '40.98–100%', '₱15.00'],
]

const bookbindPackages = [
  ['Long', '200', '₱350.00'],
  ['Short', '200', '₱400.00'],
  ['A4', '200', '₱400.00'],
]

const photoPackages = [
  ['2×2', '4 pcs', '₱50.00'],
  ['1×1', '7 pcs', '₱30.00'],
  ['Passport Size', '5 pcs', '₱50.00'],
  ['Combination 2×2 and 1×1', '2 pcs (2×2) / 6 pcs (1×1)', '₱60.00'],
]

const loosePhotoPrints = [
  ['Cute Size', '₱4.00', '₱5.00'],
  ['Wallet Size', '₱5.00', '₱7.00'],
  ['3R', '₱8.00', '₱10.00'],
  ['4R', '₱10.00', '₱12.00'],
  ['5R', '₱15.00', '₱18.00'],
  ['8R', '₱50.00', '₱70.00'],
]

function TableHeading({ children }: { children: ReactNode }) {
  return <th className="break-words px-2 py-2.5 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">{children}</th>
}

export async function ServicePricingGuide() {
  const branding = await getPublicShopBranding()
  if (!branding.show_pricing) return null
  return (
    <section aria-labelledby="service-pricing-heading" className="mx-auto w-full rounded-lg border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <div className="grid gap-3 lg:grid-cols-[1fr_auto] lg:items-start">
        <div>
          <h2 id="service-pricing-heading" className="text-2xl font-bold tracking-tight text-[#1f306f]">Service Pricing Guide</h2>
          <p className="mt-2 text-sm text-slate-600">View base rates for available printing services and packages.</p>
        </div>
        <p className="max-w-md rounded-lg border border-blue-200 bg-blue-50 px-3 py-2 text-xs leading-5 text-blue-950">Prices shown are base rates for reference. Your final total will be calculated based on your uploaded files, selected options, and the active branch&apos;s rates.</p>
      </div>

      <div className="mt-6 grid w-full grid-cols-1 items-start justify-items-stretch gap-4 lg:grid-cols-2 xl:grid-cols-3">
        <article className="min-w-0 rounded-lg border border-blue-100 bg-blue-50/60 p-4">
          <h3 className="text-xl font-bold text-slate-900">Document</h3>
          <div className="mt-3 overflow-hidden rounded-md border border-slate-200 bg-white">
            <h4 className="bg-[#bdcdfa] px-4 py-3 text-center text-lg font-bold text-[#233d82]">Black &amp; White</h4>
            <table className="w-full table-fixed text-sm"><thead className="bg-slate-50"><tr className="border-b border-slate-200"><TableHeading>Type</TableHeading><TableHeading>Price</TableHeading></tr></thead><tbody>{documentBlackWhite.map(([type, price]) => <tr key={type} className="border-b border-slate-200 last:border-0"><td className="break-words px-2 py-3 text-slate-700">{type}</td><td className="break-words px-2 py-3 font-bold text-[#233d82]">{price}</td></tr>)}</tbody></table>
          </div>
          <div className="mt-4 overflow-hidden rounded-md border border-slate-200 bg-white">
            <h4 className="bg-[#bdcdfa] px-4 py-3 text-center text-lg font-bold text-[#233d82]">Colored Print</h4>
            <p className="px-4 pt-3 text-xs leading-5 text-slate-600">Color Coverage counts rendered non-white pixels except visible black or near-black native PDF text. Every nonblank raster or flattened page uses the same coverage tiers.</p><table className="w-full table-fixed text-sm"><thead className="bg-slate-50"><tr className="border-b border-slate-200"><TableHeading>Analysis</TableHeading><TableHeading>Color Coverage</TableHeading><TableHeading>Price / page</TableHeading></tr></thead><tbody>{coloredPrint.map(([tier, coverage, price]) => <tr key={tier} className="border-b border-slate-200 last:border-0"><td className="break-words px-2 py-3 text-slate-700">{tier}</td><td className="break-words px-2 py-3 text-xs text-slate-600">{coverage}</td><td className="break-words px-2 py-3 font-bold leading-6 text-[#233d82]">{price}</td></tr>)}</tbody></table>
          </div>
        </article>

        <article className="min-w-0 rounded-lg border border-amber-100 bg-amber-50/60 p-4">
            <h3 className="text-xl font-bold text-slate-900">Book Binding</h3>
            <div className="mt-3 overflow-hidden rounded-md border border-slate-200 bg-white">
              <table className="w-full table-fixed text-sm"><thead className="bg-[#fff0bd]"><tr><TableHeading>Size</TableHeading><TableHeading>Page count</TableHeading><TableHeading>Price</TableHeading></tr></thead><tbody>{bookbindPackages.map(([size, pages, price]) => <tr key={size} className="border-b border-slate-200 last:border-0"><td className="break-words px-2 py-3 text-slate-700">{size}</td><td className="break-words px-2 py-3 text-slate-700">{pages}</td><td className="break-words px-2 py-3 font-bold text-[#75601c]">{price}</td></tr>)}</tbody></table>
            </div>
            <div className="mt-4 overflow-hidden rounded-md border border-slate-200 bg-white">
              <h4 className="bg-[#fff0bd] px-4 py-3 text-center text-lg font-bold text-[#75601c]">Additional Fees</h4>
              <table className="w-full table-fixed text-sm"><thead className="bg-slate-50"><tr className="border-b border-slate-200"><TableHeading>Additional</TableHeading><TableHeading>Price</TableHeading></tr></thead><tbody><tr className="border-b border-slate-200"><td className="break-words px-2 py-3 text-slate-700">+50 pages</td><td className="break-words px-2 py-3 font-bold text-[#75601c]">+₱50.00</td></tr><tr><td className="break-words px-2 py-3 text-slate-700">2 lines of title and consists of 5+ names</td><td className="break-words px-2 py-3 font-bold text-[#75601c]">+₱20.00</td></tr></tbody></table>
            </div>
        </article>

        <article className="min-w-0 rounded-lg border border-rose-100 bg-rose-50/60 p-4">
            <h3 className="text-xl font-bold text-slate-900">Photo Print</h3>
            <div className="mt-3 overflow-hidden rounded-md border border-slate-200 bg-white">
              <h4 className="bg-[#f8bfc0] px-4 py-3 text-center text-lg font-bold text-[#742525]">Package</h4>
              <table className="w-full table-fixed text-sm"><thead className="bg-slate-50"><tr className="border-b border-slate-200"><TableHeading>Size</TableHeading><TableHeading>Inclusion</TableHeading><TableHeading>Price</TableHeading></tr></thead><tbody>{photoPackages.map(([size, inclusion, price]) => <tr key={size} className="border-b border-slate-200 last:border-0"><td className="break-words px-2 py-3 text-slate-700">{size}</td><td className="break-words px-2 py-3 text-slate-700">{inclusion}</td><td className="break-words px-2 py-3 font-bold text-[#742525]">{price}</td></tr>)}</tbody></table>
            </div>
            <div className="mt-4 overflow-hidden rounded-md border border-slate-200 bg-white">
              <h4 className="bg-[#f8bfc0] px-4 py-3 text-center text-lg font-bold text-[#742525]">Incremental Charges</h4>
              <table className="w-full table-fixed text-sm"><thead className="bg-slate-50"><tr className="border-b border-slate-200"><TableHeading>Additional</TableHeading><TableHeading>Price</TableHeading></tr></thead><tbody><tr className="border-b border-slate-200"><td className="break-words px-2 py-3 text-slate-700">With Name + White Background</td><td className="break-words px-2 py-3 font-bold text-[#742525]">+₱10.00</td></tr><tr className="border-b border-slate-200"><td className="break-words px-2 py-3 text-slate-700">Formal Attire</td><td className="break-words px-2 py-3 font-bold text-[#742525]">+₱20.00</td></tr><tr><td className="break-words px-2 py-3 text-slate-700">Toga</td><td className="break-words px-2 py-3 font-bold text-[#742525]">+₱70.00</td></tr></tbody></table>
            </div>
            <div className="mt-4 overflow-hidden rounded-md border border-slate-200 bg-white">
              <table className="w-full table-fixed text-sm"><thead className="bg-[#f8bfc0]"><tr><TableHeading>Size</TableHeading><TableHeading>Glassy photo paper</TableHeading><TableHeading>Matte photo paper</TableHeading></tr></thead><tbody>{loosePhotoPrints.map(([size, glassy, matte]) => <tr key={size} className="border-b border-slate-200 last:border-0"><td className="break-words px-2 py-3 text-slate-700">{size}</td><td className="break-words px-2 py-3 font-bold text-[#742525]">{glassy}</td><td className="break-words px-2 py-3 font-bold text-[#742525]">{matte}</td></tr>)}</tbody></table>
            </div>
        </article>
      </div>
    </section>
  )
}
