import Link from '@/web/link'
export default function GuestNotFound() {
  return <main className="bg-white px-5 py-16 sm:px-8"><section className="mx-auto max-w-xl rounded-2xl border border-slate-200 p-8 text-center shadow-sm"><h1 className="text-2xl font-bold text-[#19285f]">This Guest page is unavailable</h1><p className="mt-4 text-slate-600">The page may no longer belong to your active Walk-in session. Scan the branch QR code again if your session has ended.</p><Link href="/" className="mt-6 inline-flex min-h-12 items-center rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white outline-none hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-blue-600">Return home</Link></section></main>
}
