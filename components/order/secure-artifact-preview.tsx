import { CanonicalPdfPreview } from './canonical-pdf-preview'

export function SecureArtifactPreview({ fileId, fileName, orderId, mimeType, revisionUrl, centeredOpenAction = false }: {
  fileId: string; fileName: string; orderId?: string; mimeType: string; revisionUrl?: string; centeredOpenAction?: boolean
}) {
  const source = revisionUrl ?? `/api/files/${fileId}/canonical`
  if (mimeType === 'application/pdf' && !revisionUrl) {
    return <CanonicalPdfPreview fileId={fileId} fileName={fileName} orderId={orderId} />
  }
  const preview = mimeType === 'application/pdf'
    ? <iframe title={`Secure preview: ${fileName}`} src={source} className="h-[32rem] w-full rounded-lg bg-white" />
    // The protected same-origin stream requires session cookies and must bypass image optimization.
    // eslint-disable-next-line @next/next/no-img-element
    : <img src={source} alt={`Artwork preview: ${fileName}`} className="mx-auto max-h-[32rem] max-w-full object-contain" />

  if (centeredOpenAction) {
    return <>
      <div className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-3">{preview}</div>
      <div className="mt-4 flex justify-center">
        <a href={source} target="_blank" rel="noopener noreferrer" className="inline-flex min-h-10 items-center justify-center rounded-lg border border-slate-300 bg-white px-4 py-2 text-sm font-semibold text-[#243b81] outline-none transition-colors hover:border-blue-300 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2"><span aria-hidden="true" className="mr-2">↗</span>Open exact artwork</a>
      </div>
    </>
  }

  return <div className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-3">
    {preview}
    <a href={source} target="_blank" rel="noopener noreferrer" className="mt-3 inline-flex min-h-11 items-center font-semibold text-blue-700">Open exact artwork</a>
  </div>
}
