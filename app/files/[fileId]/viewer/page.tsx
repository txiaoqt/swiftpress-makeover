import type { Metadata } from '@/web/metadata'
import { notFound } from '@/web/nav'

import { SecurePdfViewer } from '../../../../components/order/secure-pdf-viewer'
import { getSecurePdfViewerContext } from '../../../../lib/order/secure-pdf-viewer-context'
import { ViewerBackButton } from './viewer-back-button'

type ViewerPageProps = {
  params: Promise<{ fileId: string }>
  searchParams: Promise<{ orderId?: string }>
}

export async function generateMetadata({ params, searchParams }: ViewerPageProps): Promise<Metadata> {
  const { fileId } = await params
  const { orderId } = await searchParams
  const viewer = await getSecurePdfViewerContext(fileId, undefined, orderId)
  return { title: viewer?.displayFileName ?? 'Secure PDF Viewer' }
}

export default async function FileViewerPage({ params, searchParams }: ViewerPageProps) {
  const { fileId } = await params
  const { orderId } = await searchParams
  const viewer = await getSecurePdfViewerContext(fileId, undefined, orderId)
  if (!viewer) notFound()

  return <main className="min-h-screen bg-white p-2 sm:p-4">
    <div className="mx-auto max-w-[100rem]">
      <header className="grid min-h-12 grid-cols-[3rem_1fr_3rem] items-center gap-2">
        <ViewerBackButton />
        <h1 className="truncate text-center text-base font-medium text-slate-950 sm:text-lg" title={viewer.displayFileName}>{viewer.displayFileName}</h1>
        <span aria-hidden="true" />
      </header>
      <SecurePdfViewer capabilities={viewer.capabilities} displayFileName={viewer.displayFileName} expanded fileId={viewer.fileId} />
    </div>
  </main>
}
