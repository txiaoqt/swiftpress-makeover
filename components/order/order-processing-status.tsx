'use client'

/** Compact status for an in-flight operation. Errors and warnings use their own notices. */
export function OrderProcessingStatus({ label, indicator = 'dots', className = '' }: {
  label: string
  indicator?: 'dots' | 'spinner' | 'none'
  className?: string
}) {
  const text = label.replace(/(?:\s*(?:\u2026|\.\.\.))+\s*$/, '').trim()
  return <p role="status" aria-live="polite" aria-busy={indicator !== 'none'} className={`flex min-h-6 items-center gap-2 text-sm font-medium text-slate-600 ${className}`}>
    {indicator === 'spinner' ? <span aria-hidden="true" className="size-4 shrink-0 animate-spin rounded-full border-2 border-blue-200 border-t-blue-600 motion-reduce:animate-none" /> : null}
    <span>{text}</span>
    {indicator === 'dots' ? <span aria-hidden="true" className="inline-flex items-end gap-0.5">
      {[0, 1, 2].map(index => <span key={index} className="size-1 animate-pulse rounded-full bg-slate-500 motion-reduce:animate-none" style={{ animationDelay: `${index * 240}ms` }} />)}
    </span> : null}
  </p>
}
