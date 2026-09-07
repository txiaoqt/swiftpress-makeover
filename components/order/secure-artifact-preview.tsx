import { CanonicalPdfPreview } from './canonical-pdf-preview'

export function SecureArtifactPreview({ fileId, fileName, orderId, mimeType, revisionUrl }: {
  fileId: string; fileName: string; orderId?: string; mimeType: string; revisionUrl?: string
}) {
  const source = revisionUrl ?? `/api/files/${fileId}/canonical`
  if (mimeType === 'application/pdf' && !revisionUrl) {
    return <CanonicalPdfPreview fileId={fileId} fileName={fileName} orderId={orderId} />
  }
  return <div className="mt-4 rounded-xl border border-slate-200 bg-slate-50 p-3">
    {mimeType === 'application/pdf'
      ? <iframe title={`Secure preview: ${fileName}`} src={source} className="h-[32rem] w-full rounded-lg bg-white" />
      // The protected same-origin stream requires session cookies and must bypass image optimization.
      // eslint-disable-next-line @next/next/no-img-element
      : <img src={source} alt={`Artwork preview: ${fileName}`} className="mx-auto max-h-[32rem] max-w-full object-contain" />}
    <a href={source} target="_blank" rel="noopener noreferrer" className="mt-3 inline-flex min-h-11 items-center font-semibold text-blue-700">Open exact artwork</a>
  </div>
}
