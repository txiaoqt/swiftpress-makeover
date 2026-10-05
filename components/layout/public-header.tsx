import Image from "next/image";
import Link from "next/link";
import { ActionLink } from "@/components/ui/action-link";

export function PublicHeader({ shopName = "SwiftPress" }: { shopName?: string }) {
  return (
    <header className="sticky top-0 z-50 border-b border-white/45 bg-white/40 shadow-[0_1px_0_rgba(255,255,255,0.30)] backdrop-blur-md">
      <div className="mx-auto flex w-full max-w-7xl flex-col gap-3 px-5 py-3.5 sm:flex-row sm:items-center sm:justify-between sm:px-8 lg:px-10">
        <Link
          href="/"
          aria-label={`${shopName} home`}
          className="flex w-fit items-center gap-2 rounded-md outline-none focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"
        >
          <Image
            src="/branding/swiftpress-logo.png"
            alt=""
            width={40}
            height={40}
            priority
          />
          <span className="text-xl font-bold tracking-tight text-[#123f5a]">
            {shopName}
          </span>
        </Link>

        <nav
          aria-label="Primary navigation"
          className="grid w-full grid-cols-2 gap-2 sm:flex sm:w-auto sm:flex-wrap sm:items-center sm:justify-end sm:gap-1"
        >
          <Link
            href="/#services"
            className="inline-flex min-h-10 items-center justify-center rounded-sm px-3 py-2 text-sm font-medium text-slate-600 outline-none transition-colors hover:text-blue-700 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2 sm:min-h-0"
          >
            Services
          </Link>

          <Link
            href="/#how-it-works"
            className="inline-flex min-h-10 items-center justify-center rounded-sm px-3 py-2 text-sm font-medium text-slate-600 outline-none transition-colors hover:text-blue-700 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2 sm:min-h-0"
          >
            How It Works
          </Link>

          <ActionLink href="/login" variant="secondary" size="sm" className="w-full !rounded-lg sm:w-auto">
            Sign In
          </ActionLink>

          <ActionLink href="/register" size="sm" className="w-full !rounded-lg !text-white sm:w-auto">
            Start Printing
          </ActionLink>
        </nav>
      </div>
    </header>
  );
}
