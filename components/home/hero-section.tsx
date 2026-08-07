import { ActionLink } from "@/components/ui/action-link";

export function HeroSection() {
  return (
    <section className="overflow-hidden bg-white">
      <div className="mx-auto grid w-full max-w-7xl items-center gap-12 px-5 py-16 sm:px-8 sm:py-20 lg:grid-cols-[1.05fr_0.95fr] lg:px-10 lg:py-24">
        <div>
          <h1 className="max-w-3xl text-4xl font-bold leading-[1.08] tracking-[-0.035em] text-slate-950 sm:text-5xl lg:text-6xl">
            Printing made easier, from file preparation to claiming.
          </h1>

          <p className="mt-6 max-w-2xl text-base leading-7 text-slate-600 sm:text-lg sm:leading-8">
            Registered customers choose an active branch before ordering.
            Walk-in customers begin by scanning the QR code displayed at their
            SwiftPress branch.
          </p>

          <div className="mt-8 flex flex-col gap-3 sm:flex-row">
            <ActionLink href="/register" size="lg">
              Start Printing
            </ActionLink>

            <ActionLink
              href="/login"
              variant="secondary"
              size="lg"
            >
              Sign In
            </ActionLink>
          </div>
        </div>

        <aside
          aria-label="SwiftPress access options"
          className="relative mx-auto w-full max-w-xl"
        >
          <div
            aria-hidden="true"
            className="absolute -left-10 -top-8 size-40 rounded-full bg-blue-100 blur-3xl"
          />
          <div
            aria-hidden="true"
            className="absolute -bottom-10 -right-6 size-44 rounded-full bg-violet-100 blur-3xl"
          />

          <div className="relative rounded-3xl border border-slate-200 bg-slate-50 p-5 shadow-xl shadow-slate-900/5 sm:p-7">
            <div className="rounded-2xl border border-blue-200 bg-white p-5">
              <div className="mb-3 flex items-center justify-between gap-3">
                <span className="text-sm font-bold text-slate-950">
                  Registered Customer
                </span>

                <span className="rounded-full bg-blue-50 px-3 py-1 text-xs font-semibold text-blue-700">
                  Online access
                </span>
              </div>

              <p className="text-sm leading-6 text-slate-600">
                Choose an active branch before the first file upload, prepare
                the order, complete the approved online payment path, then
                track the order through claiming.
              </p>
            </div>

            <div className="mt-4 rounded-2xl border border-slate-200 bg-white p-5">
              <div className="mb-3 flex items-center justify-between gap-3">
                <span className="text-sm font-bold text-slate-950">
                  Walk-in Customer
                </span>

                <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700">
                  Branch QR
                </span>
              </div>

              <p className="text-sm leading-6 text-slate-600">
                Scan the QR code displayed at the physical branch. The scanned
                branch remains fixed for the temporary walk-in session.
              </p>
            </div>

            <div className="mt-4 rounded-2xl bg-slate-950 p-5 text-white">
              <p className="text-sm font-semibold">
                Tarpaulin Printing
              </p>

              <p className="mt-1 text-sm leading-6 text-slate-300">
                Available for Registered Customer ordering only.
              </p>
            </div>
          </div>
        </aside>
      </div>
    </section>
  );
}