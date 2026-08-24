import { ServiceStandardQueue, type StandardQueueOrder } from '../../../components/staff/service-standard-queue'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { isRecord } from '../../../lib/order/registered-customer-orders'
import { markBwPrintReadyAction, releaseBwPrintOrderAction, startBwPrintOrderAction } from './actions'

function parseQueue(value: unknown): StandardQueueOrder[] {
  return Array.isArray(value)
    ? value.filter(isRecord).filter((row) => typeof row.id === 'string' && typeof row.order_reference === 'string') as StandardQueueOrder[]
    : []
}

export default async function BwPrintOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_bw_print_queue')
  return <ServiceStandardQueue
    serviceName="B&W Print"
    description="Process paid B&W orders, mark them Ready for Claiming, and release them using the secure claim credential."
    orders={error ? [] : parseQueue(data)}
    switchHref="/staff/book-binding"
    switchLabel="Book Binding queue"
    startAction={startBwPrintOrderAction}
    readyAction={markBwPrintReadyAction}
    releaseAction={releaseBwPrintOrderAction}
  />
}
