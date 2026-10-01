import { ErrorState } from "@/components/feedback/error-state";

export default function NotFound() {
  return (
    <ErrorState
      tone="neutral"
      eyebrow="404"
      title="Page not found"
      description="The page you tried to open does not exist or is not available from this SwiftPress route."
      homeLabel="Return Home"
    />
  );
}