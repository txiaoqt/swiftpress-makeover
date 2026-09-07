export const DOCX_CANONICAL_WARNING =
  'DOCX layout may change during conversion. Review the PDF preview before proceeding. For exact layout, upload a PDF.'

const sha256Pattern = /^[0-9a-f]{64}$/

export type CanonicalArtifactRow = {
  id: string
  extension: string
  mime_type: string
  sha256_hex: string | null
  canonical_sha256_hex: string | null
  original_bucket: string | null
  original_object_path: string | null
  preview_bucket: string | null
  preview_object_path: string | null
  page_count: number | null
}

export type CanonicalArtifactIdentity = {
  fileId: string
  bucket: string
  objectPath: string
  mimeType: 'application/pdf' | 'image/png' | 'image/jpeg'
  sha256Hex: string
  pageCount: number
  source: 'original_pdf' | 'generated_pdf' | 'original_image'
}

export function isDocxFileName(fileName: string) {
  return fileName.toLowerCase().endsWith('.docx')
}

export function productionPdfDisplayName(fileName: string) {
  const leafName = fileName.normalize('NFKC').split(/[\\/]/).at(-1) ?? ''
  const withoutControls = leafName.replace(/[\u0000-\u001f\u007f]/g, '').trim()
  const withoutExtension = withoutControls.replace(/\.(?:docx|pdf)$/i, '')
  const safeStem = withoutExtension
    .replace(/[<>:"|?*]/g, '-')
    .replace(/[. ]+$/g, '')
    .trim()
    .slice(0, 180)

  return `${safeStem || 'production-file'}.pdf`
}

export function resolveCanonicalArtifact(
  row: CanonicalArtifactRow,
): CanonicalArtifactIdentity | null {
  const canonicalHash = row.canonical_sha256_hex
  if (
    canonicalHash === null ||
    !sha256Pattern.test(canonicalHash) ||
    !Number.isSafeInteger(row.page_count) ||
    Number(row.page_count) <= 0
  ) return null

  if (row.extension === 'pdf') {
    if (
      row.mime_type !== 'application/pdf' ||
      row.sha256_hex !== canonicalHash ||
      !row.original_bucket ||
      !row.original_object_path
    ) return null
    return {
      fileId: row.id,
      bucket: row.original_bucket,
      objectPath: row.original_object_path,
      mimeType: 'application/pdf',
      sha256Hex: canonicalHash,
      pageCount: Number(row.page_count),
      source: 'original_pdf',
    }
  }

  if (row.extension === 'docx' && row.preview_bucket && row.preview_object_path) {
    return {
      fileId: row.id,
      bucket: row.preview_bucket,
      objectPath: row.preview_object_path,
      mimeType: 'application/pdf',
      sha256Hex: canonicalHash,
      pageCount: Number(row.page_count),
      source: 'generated_pdf',
    }
  }
  if (row.page_count === 1 && row.sha256_hex === canonicalHash && row.original_bucket && row.original_object_path &&
    ((row.extension === 'png' && row.mime_type === 'image/png') ||
      (['jpg', 'jpeg'].includes(row.extension) && row.mime_type === 'image/jpeg'))) {
    return {
      fileId: row.id, bucket: row.original_bucket, objectPath: row.original_object_path,
      mimeType: row.mime_type as 'image/png' | 'image/jpeg', sha256Hex: canonicalHash,
      pageCount: 1, source: 'original_image',
    }
  }
  return null
}
