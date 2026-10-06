"use client";

import "./globals.css";
import { ErrorState } from "@/components/feedback/error-state";

export default function GlobalError({
  unstable_retry,
}: {
  error: Error & { digest?: string };
  unstable_retry: () => void;
}) {
  return (
    <html lang="en" data-scroll-behavior="smooth">
      <title>Application Error</title>

      <body className="min-h-full bg-slate-50 text-slate-950 antialiased">
        <ErrorState
          eyebrow="Application error"
          title="This page needs to reload"
          description="An unexpected application error interrupted the page. Retry the request or return to the homepage."
          onRetry={unstable_retry}
          retryLabel="Try Again"
          homeLabel="Return Home"
        />
      </body>
    </html>
  );
}