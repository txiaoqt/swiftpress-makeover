'use client'

import Link from '@/web/link'
import { useEffect, useRef, useState } from 'react'
import type { PDFDocumentProxy } from 'pdfjs-dist'

import type { PdfViewerCapabilities } from '../../lib/order/pdf-viewer-capabilities'

type ViewerIcon = 'download' | 'expand' | 'menu' | 'minus' | 'next' | 'plus' | 'previous' | 'print'

function Icon({ name }: { name: ViewerIcon }) {
  const paths: Record<ViewerIcon, React.ReactNode> = {
    download: <><path d="M12 3v12m0 0 4-4m-4 4-4-4"/><path d="M5 20h14"/></>,
    expand: <><path d="M8 3H3v5M16 3h5v5M8 21H3v-5M16 21h5v-5"/></>,
    menu: <><path d="M4 7h16M4 12h16M4 17h16"/></>,
    minus: <path d="M5 12h14"/>,
    next: <path d="m9 18 6-6-6-6"/>,
    plus: <path d="M12 5v14M5 12h14"/>,
    previous: <path d="m15 18-6-6 6-6"/>,
    print: <><path d="M6 9V3h12v6M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"/><path d="M6 14h12v7H6z"/></>,
  }
  return <svg aria-hidden="true" viewBox="0 0 24 24" className="size-5 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round">{paths[name]}</svg>
}

function PageCanvas({ pdf, pageNumber, scale, thumbnail = false }: {
  pdf: PDFDocumentProxy
  pageNumber: number
  scale: number
  thumbnail?: boolean
}) {
  const canvasRef = useRef<HTMLCanvasElement>(null)

  useEffect(() => {
    let cancelled = false
    let renderTask: { cancel: () => void; promise: Promise<void> } | null = null

    void pdf.getPage(pageNumber).then((page) => {
      if (cancelled || !canvasRef.current) return
      const viewport = page.getViewport({ scale })
      const outputScale = Math.min(window.devicePixelRatio || 1, 2)
      const canvas = canvasRef.current
      canvas.width = Math.floor(viewport.width * outputScale)
      canvas.height = Math.floor(viewport.height * outputScale)
      canvas.style.width = `${Math.floor(viewport.width)}px`
      canvas.style.height = `${Math.floor(viewport.height)}px`
      renderTask = page.render({
        canvas,
        transform: outputScale === 1 ? undefined : [outputScale, 0, 0, outputScale, 0, 0],
        viewport,
      })
      return renderTask.promise
    }).catch((error: unknown) => {
      if (!cancelled && !(error instanceof Error && error.name === 'RenderingCancelledException')) {
        console.error('SwiftPress PDF page rendering failed', error)
      }
    })

    return () => {
      cancelled = true
      renderTask?.cancel()
    }
  }, [pageNumber, pdf, scale])

  return <canvas ref={canvasRef} aria-label={`${thumbnail ? 'Thumbnail for p' : 'P'}age ${pageNumber}`} className="block bg-white shadow-sm" />
}

export function SecurePdfViewer({ capabilities, displayFileName, expanded = false, fileId, finalizedOrderId, sourceUrl }: {
  capabilities: PdfViewerCapabilities
  displayFileName: string
  expanded?: boolean
  fileId: string
  finalizedOrderId?: string
  sourceUrl?: string
}) {
  const [pdf, setPdf] = useState<PDFDocumentProxy | null>(null)
  const [loadError, setLoadError] = useState(false)
  const [pageNumber, setPageNumber] = useState(1)
  const [pageInput, setPageInput] = useState('1')
  const [scale, setScale] = useState(1)
  const [sidebarOpen, setSidebarOpen] = useState(true)
  const [actionPending, setActionPending] = useState(false)

  useEffect(() => {
    let active = true
    let loadedDocument: PDFDocumentProxy | null = null
    let loadingTask: { destroy: () => Promise<void> } | null = null

    void import('pdfjs-dist').then((pdfjs) => {
      pdfjs.GlobalWorkerOptions.workerSrc = new URL(
        'pdfjs-dist/build/pdf.worker.min.mjs',
        import.meta.url,
      ).toString()
      const task = pdfjs.getDocument({
        url: sourceUrl ?? `/api/files/${fileId}/canonical`,
        withCredentials: true,
      })
      loadingTask = task
      return task.promise
    }).then((document) => {
      loadedDocument = document
      if (active) setPdf(document)
    }).catch((error: unknown) => {
      if (active) {
        console.error('SwiftPress controlled PDF viewer failed to load', error)
        setLoadError(true)
      }
    })

    return () => {
      active = false
      if (loadedDocument) void loadedDocument.destroy()
      else if (loadingTask) void loadingTask.destroy()
    }
  }, [fileId, sourceUrl])

  const totalPages = pdf?.numPages ?? 0
  const goToPage = (requestedPage: number) => {
    if (!totalPages) return
    const nextPage = Math.min(totalPages, Math.max(1, requestedPage))
    setPageNumber(nextPage)
    setPageInput(String(nextPage))
  }
  const commitPageInput = () => {
    if (!totalPages) return
    const requestedPage = Number(pageInput)
    if (!pageInput || !Number.isInteger(requestedPage)) {
      setPageInput(String(pageNumber))
      return
    }
    goToPage(requestedPage)
  }
  const changeScale = (increment: number) => {
    setScale((current) => Math.min(2, Math.max(0.5, Number((current + increment).toFixed(2)))))
  }

  const canonicalBytes = async () => {
    if (!pdf) throw new Error('PDF is not ready')
    const bytes = await pdf.getData()
    return new Blob([Uint8Array.from(bytes)], { type: 'application/pdf' })
  }

  const downloadCanonicalPdf = async () => {
    if (!capabilities.canDownload || !pdf) return
    setActionPending(true)
    try {
      const url = URL.createObjectURL(await canonicalBytes())
      const anchor = document.createElement('a')
      anchor.href = url
      anchor.download = displayFileName
      anchor.click()
      setTimeout(() => URL.revokeObjectURL(url), 1_000)
    } finally {
      setActionPending(false)
    }
  }

  const printCanonicalPdf = async () => {
    if (!capabilities.canPrint || !pdf) return
    setActionPending(true)
    try {
      const url = URL.createObjectURL(await canonicalBytes())
      const frame = document.createElement('iframe')
      frame.title = `Print ${displayFileName}`
      frame.style.position = 'fixed'
      frame.style.width = '1px'
      frame.style.height = '1px'
      frame.style.opacity = '0'
      frame.style.pointerEvents = 'none'
      frame.onload = () => {
        frame.contentWindow?.focus()
        frame.contentWindow?.print()
        setTimeout(() => {
          frame.remove()
          URL.revokeObjectURL(url)
        }, 60_000)
      }
      frame.src = url
      document.body.append(frame)
    } finally {
      setActionPending(false)
    }
  }

  const controlClass = 'inline-flex size-10 shrink-0 items-center justify-center rounded-md text-[#143d55] outline-none transition hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-[#315fdc] disabled:cursor-not-allowed disabled:opacity-40'

  return <section aria-label={`Secure PDF viewer for ${displayFileName}`} className={`flex min-w-0 max-w-full flex-col overflow-hidden rounded-xl border bg-white ${expanded ? 'h-[calc(100vh-7rem)] min-h-[38rem] border-[#4774f6]' : 'h-[42rem] border-slate-300'}`}>
    <div className="flex min-h-14 shrink-0 flex-wrap items-center gap-y-1 border-b border-slate-300 px-2 sm:px-3">
      <button type="button" className={controlClass} aria-label={sidebarOpen ? 'Hide page thumbnails' : 'Show page thumbnails'} aria-pressed={sidebarOpen} onClick={() => setSidebarOpen((open) => !open)}><Icon name="menu" /></button>
      <div className="ml-1 flex items-center gap-1 border-l border-slate-300 pl-2">
        <button type="button" className={controlClass} aria-label="Previous page" disabled={!pdf || pageNumber <= 1} onClick={() => goToPage(pageNumber - 1)}><Icon name="previous" /></button>
        <label className="sr-only" htmlFor={`pdf-page-${fileId}`}>Current page</label>
        <input id={`pdf-page-${fileId}`} type="text" value={pageInput} onChange={(event) => { if (/^\d*$/.test(event.target.value)) setPageInput(event.target.value) }} onFocus={(event) => event.target.select()} onKeyDown={(event) => { if (event.key === 'Enter') commitPageInput() }} onBlur={commitPageInput} inputMode="numeric" disabled={!pdf} className="h-9 w-14 rounded-md border border-slate-300 text-center text-sm outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc]" />
        <span className="min-w-10 text-sm text-slate-700">/ {totalPages || '–'}</span>
        <button type="button" className={controlClass} aria-label="Next page" disabled={!pdf || pageNumber >= totalPages} onClick={() => goToPage(pageNumber + 1)}><Icon name="next" /></button>
      </div>
      <div className="ml-auto flex max-w-full flex-wrap items-center gap-0.5">
        <button type="button" className={controlClass} aria-label="Zoom out" disabled={!pdf || scale <= 0.5} onClick={() => changeScale(-0.1)}><Icon name="minus" /></button>
        <span aria-live="polite" className="hidden min-w-14 text-center text-sm text-slate-700 sm:inline">{Math.round(scale * 100)}%</span>
        <button type="button" className={controlClass} aria-label="Zoom in" disabled={!pdf || scale >= 2} onClick={() => changeScale(0.1)}><Icon name="plus" /></button>
        {capabilities.canPrint ? <button type="button" className={controlClass} aria-label={`Print ${displayFileName}`} disabled={!pdf || actionPending} onClick={() => void printCanonicalPdf()}><Icon name="print" /></button> : null}
        {capabilities.canDownload ? <button type="button" className={controlClass} aria-label={`Download ${displayFileName}`} disabled={!pdf || actionPending} onClick={() => void downloadCanonicalPdf()}><Icon name="download" /></button> : null}
        {capabilities.canExpand && !expanded ? <Link href={`/files/${fileId}/viewer${finalizedOrderId ? `?orderId=${encodeURIComponent(finalizedOrderId)}` : ''}`} target="_blank" className={controlClass} aria-label={`Open expanded viewer for ${displayFileName}`}><Icon name="expand" /></Link> : null}
      </div>
    </div>
    <div className="flex min-h-0 min-w-0 flex-1">
      {sidebarOpen ? <aside aria-label="Page thumbnails" className="w-40 max-w-[32%] shrink-0 overflow-y-auto border-r border-slate-300 bg-white p-3 sm:w-48">
        {pdf ? <ol className="space-y-4">{Array.from({ length: totalPages }, (_, index) => index + 1).map((page) => <li key={page}>
          <button type="button" aria-label={`Go to page ${page}`} aria-current={page === pageNumber ? 'page' : undefined} onClick={() => goToPage(page)} className={`w-full rounded-md p-1 text-left outline-none focus-visible:ring-2 focus-visible:ring-[#315fdc] ${page === pageNumber ? 'bg-blue-50 ring-1 ring-[#4774f6]' : 'hover:bg-slate-100'}`}>
            <span className="mb-1 block text-xs text-slate-600">{page}</span>
            <span className="block overflow-hidden border border-slate-200 bg-white"><PageCanvas pdf={pdf} pageNumber={page} scale={0.2} thumbnail /></span>
          </button>
        </li>)}</ol> : null}
      </aside> : null}
      <div className="relative min-w-0 flex-1 overflow-auto bg-[#f7f7f7] p-4 sm:p-6">
        {!pdf && !loadError ? <p role="status" className="absolute inset-0 grid place-items-center text-sm font-medium text-slate-600">Loading secure PDF…</p> : null}
        {loadError ? <div role="alert" className="mx-auto mt-12 max-w-md rounded-lg border border-red-200 bg-red-50 p-4 text-center text-sm text-red-900">The protected PDF could not be displayed. Refresh the page or contact SwiftPress for assistance.</div> : null}
        {pdf ? <div className="mx-auto w-max max-w-none"><PageCanvas pdf={pdf} pageNumber={pageNumber} scale={scale} /></div> : null}
      </div>
    </div>
  </section>
}
