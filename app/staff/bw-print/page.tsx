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
  const orders = error ? [] : parseQueue(data)
  const hydrated = await Promise.all(orders.map(async (order) => {
    const { data: files, error: filesError } = await supabase.rpc('get_branch_order_canonical_files', { p_order_id: order.id })
    return { ...order, canonical_files: filesError || !Array.isArray(files) ? [] : files.filter(isRecord).filter((file) => typeof file.id === 'string' && typeof file.original_file_name === 'string') as Array<{ id: string; original_file_name: string }> }
  }))
  return <ServiceStandardQueue
    serviceName="B&W Print"
    description="Process paid B&W orders, mark them Ready for Claiming, and release them using the secure claim credential."
    orders={hydrated}
    switchHref="/staff/book-binding"
    switchLabel="Book Binding queue"
    startAction={startBwPrintOrderAction}
    readyAction={markBwPrintReadyAction}
    releaseAction={releaseBwPrintOrderAction}
  />
}
