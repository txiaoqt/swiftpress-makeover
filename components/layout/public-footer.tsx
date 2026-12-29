import Image from "@/web/image";
import Link from "@/web/link";

export function PublicFooter({ shopName = "SwiftPress" }: { shopName?: string }) {
  return (
    <footer className="border-t border-blue-900 bg-[#0b1f3a] text-slate-300">
      <div className="mx-auto grid w-full max-w-7xl gap-8 px-5 py-10 sm:px-8 md:grid-cols-2 lg:grid-cols-[1.5fr_0.7fr_0.7fr] lg:gap-12 lg:px-10">
        <section aria-labelledby="footer-about-heading">
          <h2
            id="footer-about-heading"
            className="text-sm font-semibold uppercase tracking-[0.12em] text-white"
          >
            About Us
          </h2>

          <Link
            href="/"
            aria-label={`${shopName} home`}
            className="mt-4 inline-flex items-center gap-2 rounded-sm outline-none focus-visible:ring-2 focus-visible:ring-blue-400 focus-visible:ring-offset-2 focus-visible:ring-offset-[#0b1f3a]"
          >
            <span className="inline-flex size-11 shrink-0 items-center justify-center rounded-lg bg-white p-1">
              <Image
                src="/branding/swiftpress-logo.png"
                alt=""
                width={36}
                height={36}
              />
            </span>
            <span className="text-xl font-bold tracking-tight text-white">
              {shopName}
            </span>
          </Link>

          <p className="mt-4 max-w-md text-sm leading-6 text-slate-400">
            Convenient printing for Registered and walk-in customers across
            active {shopName} branches.
          </p>
        </section>

        <nav aria-labelledby="footer-explore-heading">
          <h2
            id="footer-explore-heading"
            className="text-sm font-semibold uppercase tracking-[0.12em] text-white"
          >
            Explore
          </h2>

          <div className="mt-4 flex flex-col items-start gap-3 text-sm">
            <Link
              href="/#services"
              className="rounded-sm outline-none transition-colors hover:text-white focus-visible:ring-2 focus-visible:ring-blue-400 focus-visible:ring-offset-2 focus-visible:ring-offset-[#0b1f3a]"
            >
              Services
            </Link>

            <Link
              href="/#how-it-works"
              className="rounded-sm outline-none transition-colors hover:text-white focus-visible:ring-2 focus-visible:ring-blue-400 focus-visible:ring-offset-2 focus-visible:ring-offset-[#0b1f3a]"
            >
              How It Works
            </Link>
          </div>
        </nav>

        <nav aria-labelledby="footer-account-heading">
          <h2
            id="footer-account-heading"
            className="text-sm font-semibold uppercase tracking-[0.12em] text-white"
          >
            Account
          </h2>

          <div className="mt-4 flex flex-col items-start gap-3 text-sm">
            <Link
              href="/login"
              className="rounded-sm outline-none transition-colors hover:text-white focus-visible:ring-2 focus-visible:ring-blue-400 focus-visible:ring-offset-2 focus-visible:ring-offset-[#0b1f3a]"
            >
              Sign In
            </Link>

            <Link
              href="/register"
              className="rounded-sm outline-none transition-colors hover:text-white focus-visible:ring-2 focus-visible:ring-blue-400 focus-visible:ring-offset-2 focus-visible:ring-offset-[#0b1f3a]"
            >
              Start Printing
            </Link>
          </div>
        </nav>
      </div>
    </footer>
  );
}
