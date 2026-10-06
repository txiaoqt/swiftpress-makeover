import { ActionLink } from "@/components/ui/action-link";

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
    <article className="rounded-lg border border-white/80 bg-white/85 p-5 shadow-sm backdrop-blur-sm sm:p-6 lg:row-span-7 lg:grid lg:grid-rows-subgrid lg:gap-y-4">
      <h3 className="text-xl font-bold tracking-tight text-slate-950">
        {title}
      </h3>

      <p className="mt-3 text-sm leading-6 text-slate-600 lg:mt-0">
        {description}
      </p>

      <ol className="mt-5 grid gap-4 lg:contents">
        {steps.map((step, index) => (
          <li key={step} className="grid grid-cols-[2rem_minmax(0,1fr)] items-start gap-3">
            <span
              aria-hidden="true"
              className="grid size-8 place-items-center rounded-full bg-blue-600 text-sm font-bold text-white"
            >
              {index + 1}
            </span>

            <p className="min-w-0 pt-1 text-sm leading-6 text-slate-700">
              {step}
            </p>
          </li>
        ))}
      </ol>
    </article>
  );
}

export function HowItWorksSection({ shopName }: { shopName: string }) {
  const registeredSteps = [
    `Create or sign in to a verified ${shopName} account.`,
    "Choose an active branch before the first file upload.",
    "Choose an eligible service, upload files, and configure the order.",
    "Review your total and pay online with GCash.",
    "Track your order and present the required claim details when it is ready.",
  ] as const;

  const walkInSteps = [
    `Scan the QR code displayed at the physical ${shopName} branch.`,
    "Use the branch assigned by that QR code for the temporary session.",
    "Choose an eligible walk-in service, upload files, and configure the order.",
    "Review the calculated cost and pay through Cash or counter GCash.",
    "Track and claim your order through the same temporary branch session.",
  ] as const;

  return (
    <section
      id="how-it-works"
      aria-labelledby="how-it-works-heading"
      className="scroll-mt-44 bg-[radial-gradient(circle_at_50%_18%,rgba(255,255,255,0.70),transparent_42%),linear-gradient(to_bottom,#ffffff_0%,#eff6ff_14%,#eaf3ff_55%,#f8fbff_100%)] py-14 sm:scroll-mt-24 sm:py-16"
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
            Choose the path that matches how you are ordering.
          </h2>

          <p className="mt-4 text-base leading-7 text-slate-600">
            Registered and walk-in customers follow distinct paths for branch
            access, payment, available services, tracking, and claiming.
          </p>
        </div>

        <div className="mt-8 grid gap-5 lg:grid-cols-2 lg:grid-rows-[auto_auto_repeat(5,auto)]">
          <WorkflowCard
            title="Registered Customer"
            description={`For customers using a verified ${shopName} account and an active selected branch.`}
            steps={registeredSteps}
          />

          <WorkflowCard
            title="Walk-in Customer"
            description={`For customers scanning the QR code displayed at their physical ${shopName} branch.`}
            steps={walkInSteps}
          />
        </div>

        <div className="mt-6 rounded-lg border border-blue-200 bg-blue-100/80 p-5 shadow-sm sm:flex sm:items-center sm:justify-between sm:gap-6 sm:p-6">
          <div>
            <h3 className="text-xl font-bold text-slate-950">
              Tarpaulin Printing uses Registered Customer ordering.
            </h3>

            <p className="mt-2 max-w-2xl text-sm leading-6 text-slate-600">
              Walk-in customers cannot proceed with Tarpaulin Printing through
              the temporary QR workflow.
            </p>
          </div>

          <div className="mt-4 flex shrink-0 flex-col gap-3 sm:mt-0 sm:flex-row">
            <ActionLink href="/login" variant="secondary" className="!rounded-lg">
              Sign In
            </ActionLink>

            <ActionLink href="/register" className="!rounded-lg !text-white">
              Start Printing
            </ActionLink>
          </div>
        </div>
      </div>
    </section>
  );
}
