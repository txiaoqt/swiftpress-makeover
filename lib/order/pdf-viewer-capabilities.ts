export type PdfViewerCapabilities = {
  canDownload: boolean
  canExpand: boolean
  canPrint: boolean
}

export function capabilitiesForViewerRole(role: unknown): PdfViewerCapabilities | null {
  if (role === 'customer') {
    return { canDownload: true, canExpand: true, canPrint: false }
  }

  if (role === 'branch_admin') {
    return { canDownload: false, canExpand: true, canPrint: true }
  }

  return null
}
