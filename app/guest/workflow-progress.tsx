import Link from '@/web/link'
import type { ReactNode } from 'react'

type GuestWorkflowStep = 'Upload' | 'Analysis' | 'Configuration' | 'Review' | 'Payment'

export function GuestWorkflowProgress({ submissionId, step, photo = false, backNavigation, locked = false }: { submissionId: string; step: GuestWorkflowStep; photo?: boolean; backNavigation?: ReactNode; locked?: boolean }) {
  const steps: GuestWorkflowStep[] = photo
    ? ['Upload', 'Configuration', 'Review', 'Payment']
    : ['Upload', 'Analysis', 'Configuration', 'Review', 'Payment']
  const current = steps.indexOf(step)
  const canChangeSetup = !locked && step !== 'Payment'
  return <><nav aria-label="Order setup breadcrumb" className={`flex flex-wrap items-center gap-2 text-sm text-slate-600 ${backNavigation ? '' : 'mb-8'}`}>
    {canChangeSetup ? <Link href="/guest/order/new" className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Choose Service</Link> : <span>Choose Service</span>}<span aria-hidden="true">/</span>
    {step !== 'Upload' ? <>{canChangeSetup ? <Link href={`/guest/order/draft/${submissionId}`} className="rounded text-[#315fdc] outline-none hover:underline focus-visible:ring-2 focus-visible:ring-[#315fdc]">Upload</Link> : <span>Upload</span>}<span aria-hidden="true">/</span></> : null}
    <span aria-current="page" className="font-semibold text-slate-900">{step}</span>
  </nav>{backNavigation}<ol aria-label="Order setup progress" className={`mx-auto flex max-w-md items-center ${backNavigation ? 'mt-5' : 'mb-8'}`}>{steps.map((label, index) => <li key={label} className={index < steps.length - 1 ? 'flex flex-1 items-center' : 'flex items-center'} aria-current={label === step ? 'step' : undefined}>
    <span aria-label={label} className={`flex size-8 shrink-0 items-center justify-center rounded-full text-sm font-bold text-white ${index === current ? 'bg-teal-700' : index < current ? 'bg-[#243b81]' : 'bg-[#c4c9dc]'}`}>{index + 1}</span>
    {index < steps.length - 1 ? <span aria-hidden="true" className={`h-1 flex-1 ${index < current ? 'bg-[#243b81]' : 'bg-[#c4c9dc]'}`} /> : null}
  </li>)}</ol></>
}
