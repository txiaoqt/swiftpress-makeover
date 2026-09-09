import { OrderVerificationWorkspace } from '../../../components/staff/order-verification-workspace'
import { getBranchAdminContext } from '../../../lib/staff/branch-admin-workspace'

export default async function OrderVerificationPage() {
  const context = await getBranchAdminContext()
  return <OrderVerificationWorkspace branchName={context.branch.name} />
}
