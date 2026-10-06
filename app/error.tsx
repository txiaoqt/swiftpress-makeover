"use client";

import { ErrorState } from "@/components/feedback/error-state";

export default function Error({
  unstable_retry,
}: {
  error: Error & { digest?: string };
  unstable_retry: () => void;
}) {
  return (
    <ErrorState
      eyebrow="Something went wrong"
      title="We could not load this page"
      description="The application encountered an unexpected problem while preparing this page. You can retry the request or return to the homepage."
      onRetry={unstable_retry}
      retryLabel="Try Again"
      homeLabel="Return Home"
    />
  );
}