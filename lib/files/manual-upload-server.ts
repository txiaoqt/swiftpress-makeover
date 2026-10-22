import 'server-only'
import { attachManagedUploadEndpoint } from './managed-upload-server'
import { manualFileContracts, type ManualRpc } from './manual-compatibility-rpc'

/** No UI, public route or credential creation. The MR09 server supplies the
 * authenticated staff RPC transport, or its service-only QR-token facade.
 * Branch identity comes from requireBranchAdmin(), never from a QR parameter.
 * SQL must independently enforce every authorization decision. */
export function createManualFileContracts(rpc: ManualRpc, submissionId: string, branchId: string) {
  const transport: ManualRpc = async (name, args) => {
    const response = await rpc(name, args)
    if (response.error || !['issue_manual_draft_upload', 'issue_manual_link_draft_upload'].includes(name)) return response
    return { ...response, data: attachManagedUploadEndpoint(response.data, branchId) }
  }
  return manualFileContracts(transport, submissionId, branchId)
}
