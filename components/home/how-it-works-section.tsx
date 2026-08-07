import { ActionLink } from "@/components/ui/action-link";

const registeredSteps = [
  "Create or sign in to a verified SwiftPress account.",
  "Choose an active branch before the first file upload.",
  "Choose an eligible service, upload files, and configure the order.",
  "Review the SwiftPress-calculated cost and complete the approved online GCash payment path.",
  "Track the order and present the approved claim credentials when it is ready.",
] as const;

const walkInSteps = [
  "Scan the QR code displayed at the physical SwiftPress branch.",
  "Use the branch assigned by that QR code for the temporary session.",
  "Choose an eligible walk-in service, upload files, and configure the order.",
  "Review the calculated cost and pay through Cash or counter GCash.",
  "Track and claim the order through the temporary branch-linked experience.",
] as const;

interface WorkflowCardProps {
  title: string;
  description: string;
  steps: readonly string[];
}

function WorkflowCard({
  title,
  description,
  steps,
}: WorkflowCardProps) {
  return (
    <article className="rounded-3xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8">
      <h3 className="text-2xl font-bold tracking-tight text-slate-950">
        {title}
      </h3>

      <p className="mt-3 text-sm leading-6 text-slate-600">
        {description}
      </p>

      <ol className="mt-7 space-y-5">
        {steps.map((step, index) => (
          <li key={step} className="flex gap-4">
            <span
              aria-hidden="true"
              className="grid size-8 shrink-0 place-items-center rounded-full bg-blue-600 text-sm font-bold text-white"
            >
              {index + 1}
            </span>

            <p className="pt-1 text-sm leading-6 text-slate-700">
              {step}
            </p>
          </li>
        ))}
      </ol>
    </article>
  );
}

export function HowItWorksSection() {
  return (
    <section
      id="how-it-works"
      aria-labelledby="how-it-works-heading"
      className="bg-white py-16 sm:py-20"
    >
      <div className="mx-auto w-full max-w-7xl px-5 sm:px-8 lg:px-10">
        <div className="mx-auto max-w-3xl text-center">
          <p className="text-sm font-bold uppercase tracking-[0.14em] text-blue-700">
            How It Works
          </p>

          <h2
            id="how-it-works-heading"
            className="mt-3 text-3xl font-bold tracking-tight text-slate-950 sm:text-4xl"
          >
            Start through the access path that matches your visit.
          </h2>

          <p className="mt-4 text-base leading-7 text-slate-600">
            Registered and walk-in customers share the SwiftPress printing
            workflow while keeping the approved differences in branch access,
            payment, and service eligibility.
          </p>
        </div>

        <div className="mt-10 grid gap-6 lg:grid-cols-2">
          <WorkflowCard
            title="Registered Customer"
            description="For customers using a permanent verified SwiftPress account."
            steps={registeredSteps}
          />

          <WorkflowCard
            title="Walk-in Customer"
            description="For customers starting from a QR code displayed at a physical branch."
            steps={walkInSteps}
          />
        </div>

        <div className="mt-8 rounded-3xl border border-blue-200 bg-blue-50 p-6 sm:flex sm:items-center sm:justify-between sm:gap-8 sm:p-8">
          <div>
            <h3 className="text-xl font-bold text-slate-950">
              Tarpaulin Printing uses Registered Customer ordering.
            </h3>

            <p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600">
              Walk-in customers cannot proceed with Tarpaulin Printing through
              the temporary QR workflow.
            </p>
          </div>

          <div className="mt-5 flex shrink-0 flex-col gap-3 sm:mt-0 sm:flex-row">
            <ActionLink href="/login" variant="secondary">
              Sign In
            </ActionLink>

            <ActionLink href="/register">
              Start Printing
            </ActionLink>
          </div>
        </div>
      </div>
    </section>
  );
}