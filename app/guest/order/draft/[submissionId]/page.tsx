import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'

import { readGuestCredentials } from '../../../../../lib/auth/guest-session'
import { createAdminClient } from '../../../../../lib/supabase/admin'
import { createClient } from '../../../../../lib/supabase/server'
import { guestServiceLabel } from '../../../../../lib/guest/presentation'
import { GuestWorkflowProgress } from '../../../workflow-progress'
import { GuestFileUpload } from './guest-file-upload'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

export default async function GuestDraftPage({ params }: { params: Promise<{ submissionId: string }> }) {
  const { submissionId } = await params
  if (!uuidPattern.test(submissionId)) notFound()
  const credentials = await readGuestCredentials()
  if (!credentials) redirect('/guest/session-ended')
  const admin = createAdminClient()
  const { data, error } = await admin.rpc('get_guest_upload_context', {
    p_session_id: credentials.sessionId,
    p_access_token: credentials.token,
    p_submission_id: submissionId,
  })
  if (error?.code === '28000') redirect('/guest/session-ended')
  if (error || !data || typeof data !== 'object') notFound()
  const submission = data as Record<string, unknown>
  const uploadContext = {
    submission_id: typeof submission.submission_id === 'string' ? submission.submission_id : '',
    maximum_file_size_bytes: typeof submission.maximum_file_size_bytes === 'number' ? submission.maximum_file_size_bytes : 0,
    allowed_extensions: Array.isArray(submission.allowed_extensions) ? submission.allowed_extensions.filter((value): value is string => typeof value === 'string') : [],
    allowed_mime_types: Array.isArray(submission.allowed_mime_types) ? submission.allowed_mime_types.filter((value): value is string => typeof value === 'string') : [],
    can_upload_more: submission.can_upload_more === true,
    files: Array.isArray(submission.files) ? submission.files.filter((file): file is { id: string; original_file_name: string; validation_status: string } => typeof file === 'object' && file !== null && typeof (file as Record<string, unknown>).id === 'string' && typeof (file as Record<string, unknown>).original_file_name === 'string' && typeof (file as Record<string, unknown>).validation_status === 'string') : [],
    pending_removals: Array.isArray(submission.pending_removals) ? submission.pending_removals.filter((file): file is { id: string; file_sequence: number; original_file_name: string } => typeof file === 'object' && file !== null && typeof (file as Record<string, unknown>).id === 'string' && typeof (file as Record<string, unknown>).file_sequence === 'number' && typeof (file as Record<string, unknown>).original_file_name === 'string') : [],
  }
  if (!uploadContext.submission_id || uploadContext.maximum_file_size_bytes <= 0) notFound()
  const publicClient = await createClient()
  const { data: catalog } = await publicClient.from('public_service_catalog').select('display_name').eq('code', String(submission.service_code)).maybeSingle()
  const title = guestServiceLabel(submission.service_code, catalog?.display_name)
  const photoReady = uploadContext.pending_removals.length === 0 && submission.service_code === 'photo_print' && uploadContext.files.length === 1 && uploadContext.files[0].validation_status === 'valid'
  const documentService = ['bw_print', 'colored_print', 'book_binding'].includes(String(submission.service_code))
  const validatedDocuments = documentService && uploadContext.files.length > 0 && uploadContext.files.every((file) => file.validation_status === 'valid')
  const canonicalResults = validatedDocuments
    ? await Promise.all(uploadContext.files.map((file) => admin.rpc('get_guest_canonical_preview_artifact', {
      p_session_id: credentials.sessionId,
      p_access_token: credentials.token,
      p_file_id: file.id,
    })))
    : []
  const analysisReady = uploadContext.pending_removals.length === 0 && validatedDocuments && canonicalResults.every((result) => !result.error && result.data)

  return (
    <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10">
      <div className="mx-auto w-full max-w-5xl">
        <GuestWorkflowProgress submissionId={submissionId} step="Upload" photo={submission.service_code === 'photo_print'} />
        <header className="mt-10 text-center">
          <p className="text-sm font-bold uppercase tracking-[0.14em] text-teal-700">{title}</p>
          <h1 id="guest-draft-heading" className="mt-2 text-4xl font-bold tracking-tight text-[#19285f]">Upload</h1>
          <p className="mt-3 text-lg text-slate-700">Add files to your secure Guest order. Your branch is fixed to this session.</p>
        </header>
        <GuestFileUpload
          context={uploadContext}
          exclusiveUploads={process.env.SWIFTPRESS_EXCLUSIVE_DRAFT_WRITER_ENABLED === 'true'}
          serviceCode={String(submission.service_code)}
          canProceedToAnalysis={analysisReady}
          photoReady={photoReady}
          cancelAction={uploadContext.pending_removals.length > 0 ? <span aria-disabled="true" className="flex min-h-12 w-full cursor-not-allowed items-center justify-center rounded-xl border border-slate-300 bg-slate-100 px-5 py-3 text-sm font-semibold text-slate-500">Choose another service</span> : <Link href="/guest/order/new" className="flex min-h-12 w-full items-center justify-center rounded-xl border border-slate-300 bg-white px-5 py-3 text-sm font-semibold text-slate-700 outline-none transition-colors hover:border-blue-300 hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2">Choose another service</Link>}
        />
      </div>
    </main>
  )
}
