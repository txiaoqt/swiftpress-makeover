import { DOCX_CANONICAL_WARNING } from '../../lib/order/canonical-artifact'
import { getSecurePdfViewerContext } from '../../lib/order/secure-pdf-viewer-context'
import { SecurePdfViewer } from './secure-pdf-viewer'

const defaultCustomerHelperText =
  'Review the exact PDF SwiftPress will analyze, lock, display to staff, and print.'

export async function CanonicalPdfPreview({ fileId, fileName, orderId, variant = 'customer', showDisplayFileName = true, customerHelperText = defaultCustomerHelperText }: {
  fileId: string
  fileName?: string
  isDocx?: boolean
  orderId?: string
  variant?: 'customer' | 'staff'
  showDisplayFileName?: boolean
  customerHelperText?: string
}) {
  const viewer = await getSecurePdfViewerContext(fileId, fileName)
  if (!viewer) {
    return <p role="alert" className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">The protected production PDF is not available.</p>
  }

  return <section className="mt-4 rounded-xl border border-slate-200 bg-white p-4">
    <div>
      <h3 className="font-bold text-[#19285f]">{variant === 'staff' ? 'File Preview' : 'Print-ready PDF'}</h3>
      {showDisplayFileName ? <p className="mt-1 break-all text-sm font-medium text-slate-700">{viewer.displayFileName}</p> : null}
      {variant === 'customer' ? <p className="mt-1 text-sm text-slate-600">{customerHelperText}</p> : null}
    </div>
    {variant === 'customer' && viewer.isDocx ? <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">{DOCX_CANONICAL_WARNING}</p> : null}
    <div className="mt-4"><SecurePdfViewer capabilities={viewer.capabilities} displayFileName={viewer.displayFileName} fileId={viewer.fileId} finalizedOrderId={orderId} /></div>
  </section>
}
