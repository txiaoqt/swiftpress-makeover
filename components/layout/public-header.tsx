import Link from "next/link";
import { SwiftPressWordmark } from "@/components/brand/swiftpress-wordmark";
import { ActionLink } from "@/components/ui/action-link";

export function PublicHeader() {
  return (
    <header className="border-b border-slate-200 bg-white">
      <div className="mx-auto flex w-full max-w-7xl flex-col gap-4 px-5 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-8 lg:px-10">
        <SwiftPressWordmark />

        <nav
          aria-label="Primary navigation"
          className="flex w-full flex-wrap items-center gap-2 sm:w-auto sm:justify-end"
        >
          <Link
            href="/#services"
            className="rounded-lg px-3 py-2 text-sm font-medium text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-950"
          >
            Services
          </Link>

          <Link
            href="/#how-it-works"
            className="rounded-lg px-3 py-2 text-sm font-medium text-slate-600 transition-colors hover:bg-slate-100 hover:text-slate-950"
          >
            How It Works
          </Link>

          <ActionLink href="/login" variant="secondary" size="sm">
            Sign In
          </ActionLink>

          <ActionLink href="/register" size="sm">
            Start Printing
          </ActionLink>
        </nav>
      </div>
    </header>
  );
}