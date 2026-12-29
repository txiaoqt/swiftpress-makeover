"use client";

import Link from "@/web/link";
import { SwiftPressWordmark } from "@/components/brand/swiftpress-wordmark";

interface ErrorStateProps {
  eyebrow: string;
  title: string;
  description: string;
  onRetry?: () => void;
  retryLabel?: string;
  homeLabel?: string;
  tone?: "error" | "neutral";
}

export function ErrorState({
  eyebrow,
  title,
  description,
  onRetry,
  retryLabel = "Try Again",
  homeLabel = "Return Home",
  tone = "error",
}: ErrorStateProps) {
  return (
    <main className="grid min-h-screen place-items-center bg-slate-50 px-5 py-12">
      <section
        role={tone === "error" ? "alert" : undefined}
        className={`w-full max-w-2xl rounded-3xl border p-7 text-center shadow-xl shadow-slate-900/5 sm:p-10 ${tone === "error" ? "border-red-300 bg-red-50" : "border-slate-200 bg-white"}`}
      >
        <div className="flex justify-center">
          <SwiftPressWordmark />
        </div>

        <p className={`mt-8 text-sm font-bold uppercase tracking-[0.16em] ${tone === "error" ? "text-red-900" : "text-slate-700"}`}>
          {eyebrow}
        </p>

        <h1 className={`mt-3 text-3xl font-bold tracking-tight sm:text-4xl ${tone === "error" ? "text-red-950" : "text-slate-950"}`}>
          {title}
        </h1>

        <p className="mx-auto mt-4 max-w-xl text-base leading-7 text-slate-600">
          {description}
        </p>

        <div className="mt-8 flex flex-col justify-center gap-3 sm:flex-row">
          {onRetry ? (
            <button
              type="button"
              onClick={onRetry}
              className="inline-flex min-h-11 items-center justify-center rounded-xl bg-blue-600 px-5 py-2.5 text-sm font-semibold text-white transition-colors hover:bg-blue-700"
            >
              {retryLabel}
            </button>
          ) : null}

          <Link
            href="/"
            className="inline-flex min-h-11 items-center justify-center rounded-xl border border-slate-300 bg-white px-5 py-2.5 text-sm font-semibold text-slate-800 transition-colors hover:border-blue-300 hover:bg-blue-50"
          >
            {homeLabel}
          </Link>
        </div>
      </section>
    </main>
  );
}