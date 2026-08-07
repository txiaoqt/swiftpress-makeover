import Link from "next/link";
import { SwiftPressWordmark } from "@/components/brand/swiftpress-wordmark";

export function PublicFooter() {
  return (
    <footer className="border-t border-slate-200 bg-slate-950 text-slate-300">
      <div className="mx-auto grid w-full max-w-7xl gap-8 px-5 py-10 sm:px-8 md:grid-cols-[1fr_auto] md:items-end lg:px-10">
        <div>
          <div className="inline-flex rounded-xl bg-white px-3 py-2">
            <SwiftPressWordmark />
          </div>

          <p className="mt-4 max-w-xl text-sm leading-6 text-slate-400">
            A branch-based printing workflow for Registered Customers and
            temporary walk-in customers.
          </p>
        </div>

        <nav
          aria-label="Footer navigation"
          className="flex flex-wrap gap-x-5 gap-y-3 text-sm font-medium"
        >
          <Link
            href="/#services"
            className="rounded-md hover:text-white"
          >
            Services
          </Link>

          <Link
            href="/#how-it-works"
            className="rounded-md hover:text-white"
          >
            How It Works
          </Link>

          <Link
            href="/login"
            className="rounded-md hover:text-white"
          >
            Sign In
          </Link>

          <Link
            href="/register"
            className="rounded-md hover:text-white"
          >
            Start Printing
          </Link>
        </nav>
      </div>
    </footer>
  );
}