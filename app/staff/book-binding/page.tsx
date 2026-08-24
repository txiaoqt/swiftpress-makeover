import { ServiceStandardQueue, type StandardQueueOrder } from '../../../components/staff/service-standard-queue'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { isRecord } from '../../../lib/order/registered-customer-orders'
import { markBookBindingReadyAction, releaseBookBindingOrderAction, startBookBindingOrderAction } from './actions'

function parseQueue(value: unknown): StandardQueueOrder[] {
  return Array.isArray(value)
    ? value.filter(isRecord).filter((row) => typeof row.id === 'string' && typeof row.order_reference === 'string') as StandardQueueOrder[]
    : []
}

export default async function BookBindingOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_book_binding_queue')
  return <ServiceStandardQueue
    serviceName="Book Binding"
    description="Only assigned-branch actions required to complete the Registered-Customer order are available here."
    orders={error ? [] : parseQueue(data)}
    switchHref="/staff/bw-print"
    switchLabel="B&W Print queue"
    startAction={startBookBindingOrderAction}
    readyAction={markBookBindingReadyAction}
    releaseAction={releaseBookBindingOrderAction}
  />
}
