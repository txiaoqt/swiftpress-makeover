'use client'

type PageItem = number | 'ellipsis'

function pageItems(currentPage: number, totalPages: number): PageItem[] {
  if (totalPages <= 7) return Array.from({ length: totalPages }, (_, index) => index + 1)
  const pages = new Set([1, totalPages, currentPage - 1, currentPage, currentPage + 1])
  const visible = [...pages].filter((page) => page >= 1 && page <= totalPages).sort((left, right) => left - right)
  const items: PageItem[] = []
  visible.forEach((page, index) => {
    if (index > 0 && page - visible[index - 1] > 1) items.push('ellipsis')
    items.push(page)
  })
  return items
}

export function PaginationControls({ page, pageSize, total, label, onChange }: {
  page: number
  pageSize: number
  total: number
  label: string
  onChange: (page: number) => void
}) {
  if (total === 0) return null
  const totalPages = Math.max(1, Math.ceil(total / pageSize))
  const first = (page - 1) * pageSize + 1
  const last = Math.min(page * pageSize, total)
  const buttonClass = 'grid min-h-10 min-w-10 place-items-center rounded-lg border px-3 text-sm font-semibold outline-none transition-colors focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-45'

  return <nav aria-label={`${label} pages`} className="flex flex-col gap-3 border-t border-slate-200 px-4 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-5">
    <p className="text-sm tabular-nums text-slate-600">{first}–{last} of {total} records <span className="text-slate-400">·</span> Page {page} of {totalPages}</p>
    <div className="flex flex-wrap items-center gap-1.5">
      <button type="button" disabled={page === 1} onClick={() => onChange(page - 1)} className={`${buttonClass} border-slate-300 bg-white text-slate-700 hover:bg-slate-50`}>Previous</button>
      {pageItems(page, totalPages).map((item, index) => item === 'ellipsis'
        ? <span key={`ellipsis-${index}`} aria-hidden="true" className="grid min-h-10 min-w-8 place-items-center text-sm text-slate-400">…</span>
        : <button key={item} type="button" onClick={() => onChange(item)} aria-current={item === page ? 'page' : undefined} aria-label={`Page ${item}`} className={`${buttonClass} ${item === page ? 'border-teal-700 bg-teal-700 text-white' : 'border-slate-300 bg-white text-slate-700 hover:bg-slate-50'}`}>{item}</button>)}
      <button type="button" disabled={page === totalPages} onClick={() => onChange(page + 1)} className={`${buttonClass} border-slate-300 bg-white text-slate-700 hover:bg-slate-50`}>Next</button>
    </div>
  </nav>
}
