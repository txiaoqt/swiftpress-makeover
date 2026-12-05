'use client'
export default function GuestError({ unstable_retry }: { unstable_retry: () => void }) {
  return <main className="bg-white px-5 py-16 sm:px-8"><section role="alert" className="mx-auto max-w-xl rounded-2xl border border-red-300 bg-red-50 p-8 text-center text-red-950 shadow-sm"><h1 className="text-2xl font-bold">This Guest request could not be completed</h1><p className="mt-4">Please retry. If your session has ended, scan the branch QR code again.</p><button type="button" onClick={unstable_retry} className="mt-6 min-h-12 rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white outline-none hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-blue-600">Try again</button></section></main>
}
