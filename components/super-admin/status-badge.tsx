import type { ReactNode } from 'react'

type StatusBadgeTone = 'amber' | 'blue' | 'emerald' | 'red' | 'slate' | 'teal'

const tones: Record<StatusBadgeTone, string> = {
  amber: 'bg-amber-50 text-amber-800 ring-amber-200',
  blue: 'bg-blue-50 text-blue-700 ring-blue-200',
  emerald: 'bg-emerald-50 text-emerald-700 ring-emerald-200',
  red: 'bg-red-50 text-red-700 ring-red-200',
  slate: 'bg-slate-100 text-slate-700 ring-slate-200',
  teal: 'bg-teal-50 text-teal-800 ring-teal-200',
}

export function StatusBadge({ children, tone, dot = false }: { children: ReactNode; tone: StatusBadgeTone; dot?: boolean }) {
  return <span className={`inline-flex w-fit items-center gap-2 whitespace-nowrap rounded-full px-2.5 py-1 text-xs font-semibold ring-1 ring-inset ${tones[tone]}`}>{dot ? <span aria-hidden="true" className={`size-2 rounded-full ${tone === 'teal' || tone === 'emerald' ? 'bg-teal-500' : tone === 'amber' ? 'bg-amber-500' : tone === 'red' ? 'bg-red-500' : tone === 'blue' ? 'bg-blue-500' : 'bg-slate-400'}`} /> : null}{children}</span>
}
