export function OrderSetupLoading() {
  return <div className="setup-opening mx-auto w-full max-w-3xl py-4 text-[#19285f]" aria-busy="true">
    <h1 className="text-2xl font-bold tracking-tight sm:text-center sm:text-4xl">Order Setup</h1>
    <p className="mt-2 text-sm text-slate-600 sm:text-center">Add your files and choose your printing options.</p>
    <div className="mt-6 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      <p role="status" className="flex items-center gap-3 text-sm font-semibold">
        <span aria-hidden="true" className="size-4 rounded-full border-2 border-blue-600 border-t-transparent motion-safe:animate-spin" />
        Preparing your order…
      </p>
    </div>
  </div>
}
