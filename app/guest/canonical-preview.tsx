import { SecurePdfViewer } from '../../components/order/secure-pdf-viewer'
import { DOCX_CANONICAL_WARNING } from '../../lib/order/canonical-artifact'
import { getFileAvailability } from '../../lib/files/availability'
import { FileAvailabilityControls } from '../../components/order/file-availability'

export async function GuestCanonicalPreview({ files }: { files: Array<{ id: string; original_file_name: string; validation_status: string }> }) {
  const availability = await getFileAvailability(files.map((file) => file.id))
  return <div className="mt-7 space-y-5">{files.filter((file) => file.validation_status === 'valid' && /\.(pdf|docx)$/i.test(file.original_file_name)).map((file) => <FileAvailabilityControls key={file.id} state={availability.get(file.id)}><section className="rounded-xl border border-slate-200 bg-white p-4"><h3 className="font-bold text-[#19285f]">Print-ready PDF</h3><p className="mt-1 break-all text-sm font-medium text-slate-700">{file.original_file_name.replace(/\.docx$/i, '.pdf')}</p><p className="mt-1 text-sm text-slate-600">Review the exact PDF SwiftPress will analyze, lock and print.</p>{/\.docx$/i.test(file.original_file_name) ? <p className="mt-3 rounded-lg border border-amber-200 bg-amber-50 p-3 text-sm text-amber-950">{DOCX_CANONICAL_WARNING}</p> : null}<div className="mt-4"><SecurePdfViewer fileId={file.id} displayFileName={file.original_file_name.replace(/\.docx$/i, '.pdf')} sourceUrl={`/guest/api/files/${file.id}/canonical`} capabilities={{ canDownload: false, canExpand: false, canPrint: false }} /></div></section></FileAvailabilityControls>)}</div>
}
