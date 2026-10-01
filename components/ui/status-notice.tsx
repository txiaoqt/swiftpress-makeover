import type { ReactNode } from 'react'

export type StatusNoticeTone = 'error' | 'warning' | 'success' | 'info' | 'neutral'

const toneClasses: Record<StatusNoticeTone, string> = {
  error: 'border-red-300 bg-red-50 text-red-950',
  warning: 'border-amber-300 bg-amber-50 text-amber-950',
  success: 'border-emerald-300 bg-emerald-50 text-emerald-950',
  info: 'border-blue-200 bg-blue-50 text-blue-950',
  neutral: 'border-slate-200 bg-slate-50 text-slate-700',
}

export function StatusNotice({ tone, children, className = '', role }: {
  tone: StatusNoticeTone
  children: ReactNode
  className?: string
  role?: 'alert' | 'status'
}) {
  const semanticRole = role ?? (tone === 'error' || tone === 'warning'
    ? 'alert'
    : tone === 'success' ? 'status' : undefined)

  return <div role={semanticRole} className={`rounded-lg border p-3 text-sm leading-6 ${toneClasses[tone]} ${className}`}>{children}</div>
}
