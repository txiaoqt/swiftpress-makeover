import { isFileAvailable } from '../files/availability'
import 'server-only'

import { cache } from 'react'

import { createAdminClient } from '../supabase/admin'
import { createClient } from '../supabase/server'
import {
  productionPdfDisplayName,
  resolveCanonicalArtifact,
  type CanonicalArtifactRow,
} from './canonical-artifact'
import { capabilitiesForViewerRole } from './pdf-viewer-capabilities'
import {
  buildSecurePdfViewerContext,
  trustedOriginalFileNameFromProjection,
  type SecurePdfViewerContext,
} from './secure-pdf-viewer-context-core'

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export type { SecurePdfViewerContext } from './secure-pdf-viewer-context-core'

export const getSecurePdfViewerContext = cache(async (
  fileId: string,
  sourceFileName?: string,
  finalizedOrderId?: string,
): Promise<SecurePdfViewerContext | null> => {
  if (!uuidPattern.test(fileId)) return null

  const supabase = await createClient()
  const { data: claimsData, error: claimsError } = await supabase.auth.getClaims()
  if (claimsError || typeof claimsData?.claims?.sub !== 'string') return null

  const [{ data: role, error: roleError }, { data: authorized, error: authorizationError }] = await Promise.all([
    supabase.rpc('current_user_role'),
    supabase.rpc('can_view_canonical_artifact', { p_file_id: fileId }),
  ])
  if (roleError || authorizationError || authorized !== true) return null

  if (!await isFileAvailable(fileId)) return null

  const admin = createAdminClient()
  const { data: artifactData, error: artifactError } = await admin.rpc(
    'get_canonical_artifact_for_secure_viewer',
    { p_file_id: fileId },
  )
  if (artifactError || !artifactData) return null

  let resolvedSourceFileName = sourceFileName
  if (!resolvedSourceFileName && finalizedOrderId) {
    if (!uuidPattern.test(finalizedOrderId)) return null
    const finalizedFileResult = role === 'customer'
      ? await supabase.rpc('get_registered_customer_order_detail', { p_order_id: finalizedOrderId })
      : role === 'branch_admin'
        ? await supabase.rpc('get_branch_order_canonical_files', { p_order_id: finalizedOrderId })
        : null
    if (!finalizedFileResult || finalizedFileResult.error) return null
    resolvedSourceFileName = trustedOriginalFileNameFromProjection(
      finalizedFileResult.data,
      fileId,
    ) ?? undefined
    if (!resolvedSourceFileName) return null
  }
  if (!resolvedSourceFileName) {
    const { data: draftFileData, error: draftFileError } = await admin.rpc(
      'get_registered_customer_file_validation_context',
      { p_file_id: fileId },
    )
    if (
      draftFileError ||
      !draftFileData ||
      typeof draftFileData !== 'object' ||
      !('original_file_name' in draftFileData) ||
      typeof draftFileData.original_file_name !== 'string' ||
      draftFileData.original_file_name.trim().length === 0
    ) return null
    resolvedSourceFileName = draftFileData.original_file_name
  }
  const artifact = resolveCanonicalArtifact(artifactData as CanonicalArtifactRow)
  const capabilities = capabilitiesForViewerRole(role)
  if (
    !artifact || artifact.source === 'original_image' ||
    !capabilities ||
    typeof resolvedSourceFileName !== 'string' ||
    resolvedSourceFileName.trim().length === 0
  ) return null

  return buildSecurePdfViewerContext({
    artifactSource: artifact.source,
    authorized,
    capabilities,
    displayFileName: productionPdfDisplayName(resolvedSourceFileName),
    fileId,
    role,
  })
})
