import { ActionLink } from "@/components/ui/action-link";

export function HeroSection({ shopName = "SwiftPress", tagline }: { shopName?: string; tagline?: string | null }) {
  return (
    <section className="overflow-hidden bg-[linear-gradient(to_bottom,transparent_0%,rgba(255,255,255,0.10)_38%,rgba(255,255,255,0.48)_66%,rgba(255,255,255,0.86)_86%,#ffffff_100%)]">
      <div className="mx-auto grid w-full max-w-7xl items-center gap-10 px-5 py-12 sm:px-8 sm:py-16 lg:grid-cols-[1.05fr_0.95fr] lg:gap-14 lg:px-10 lg:py-20">
        <div>
          <h1 className="max-w-2xl text-4xl font-bold leading-[1.08] tracking-[-0.035em] text-slate-950 sm:text-5xl lg:text-[3.5rem]">
            <span className="block">
              <span className="text-blue-600">Print</span> Anything.
            </span>
            <span className="block sm:whitespace-nowrap">
              Pick It Up <span className="text-blue-600">Fast.</span>
            </span>
          </h1>

          <p className="mt-5 max-w-xl text-base leading-7 text-slate-600 sm:text-lg">
            {tagline?.trim() || "Prepare your order online, choose how you want it printed, and track it until it is ready to claim."}
          </p>

          <div className="mt-7 flex flex-col gap-3 sm:flex-row">
            <ActionLink href="/register" size="lg" className="!rounded-lg !text-white">
              Start Printing
            </ActionLink>

            <ActionLink
              href="/login"
              variant="secondary"
              size="lg"
              className="!rounded-lg"
            >
              Sign In
            </ActionLink>
          </div>
        </div>

        <aside
          aria-label={`${shopName} access options`}
          className="mx-auto w-full max-w-lg"
        >
          <div className="space-y-3 rounded-xl border border-white/70 bg-white/55 p-4 shadow-xl shadow-blue-950/10 backdrop-blur-md sm:p-5">
            <section
              aria-labelledby="registered-access-heading"
              className="rounded-lg border border-white/90 bg-white/75 p-5 shadow-sm shadow-blue-950/5 transition-[transform,border-color,box-shadow] duration-200 hover:border-blue-400 hover:shadow-lg hover:shadow-blue-500/15 motion-safe:hover:-translate-y-0.5"
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h2 id="registered-access-heading" className="text-sm font-bold text-slate-950">
                  Registered Customer
                </h2>

                <span className="rounded-full bg-blue-50 px-3 py-1 text-xs font-semibold text-blue-700">
                  Online access
                </span>
              </div>

              <p className="mt-2 text-sm leading-6 text-slate-600">
                Sign in to your {shopName} account, choose an active branch
                before ordering, then prepare, pay for, and track your order.
              </p>
            </section>

            <section
              aria-labelledby="walk-in-access-heading"
              className="rounded-lg border border-white/90 bg-white/75 p-5 shadow-sm shadow-blue-950/5 transition-[transform,border-color,box-shadow] duration-200 hover:border-blue-400 hover:shadow-lg hover:shadow-blue-500/15 motion-safe:hover:-translate-y-0.5"
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h2 id="walk-in-access-heading" className="text-sm font-bold text-slate-950">
                  Walk-in Customer
                </h2>

                <span className="rounded-full bg-slate-100 px-3 py-1 text-xs font-semibold text-slate-700">
                  Branch QR
                </span>
              </div>

              <p className="mt-2 text-sm leading-6 text-slate-600">
                Scan the QR code displayed at the physical {shopName} branch.
                That branch stays selected throughout the walk-in session.
              </p>
            </section>

            <section
              aria-labelledby="tarpaulin-access-heading"
              className="rounded-lg border border-blue-200/90 bg-blue-100/90 p-4 shadow-sm shadow-blue-900/5 transition-[transform,border-color,box-shadow] duration-200 hover:border-blue-400 hover:shadow-lg hover:shadow-blue-500/15 motion-safe:hover:-translate-y-0.5"
            >
              <h2 id="tarpaulin-access-heading" className="text-sm font-semibold text-blue-950">
                Tarpaulin Printing
              </h2>

              <p className="mt-1 text-sm leading-6 text-slate-700">
                Available for Registered Customer ordering only.
              </p>
            </section>
          </div>
        </aside>
      </div>
    </section>
  );
}
