import { ServiceStandardQueue, type StandardQueueOrder } from '../../../components/staff/service-standard-queue'
import { requireBranchAdmin } from '../../../lib/auth/branch-admin'
import { isRecord } from '../../../lib/order/registered-customer-orders'
import { markColoredPrintReadyAction, releaseColoredPrintOrderAction, startColoredPrintOrderAction } from './actions'

function parseQueue(value: unknown): StandardQueueOrder[] {
  return Array.isArray(value)
    ? value.filter(isRecord).filter((row) => typeof row.id === 'string' && typeof row.order_reference === 'string') as StandardQueueOrder[]
    : []
}

export default async function ColoredPrintOperationsPage() {
  const { supabase } = await requireBranchAdmin()
  const { data, error } = await supabase.rpc('get_branch_colored_print_queue')
  if (error) throw new Error('SwiftPress could not load the Colored Print queue')
  const orders = parseQueue(data)
  const hydrated = await Promise.all(orders.map(async (order) => {
    const { data: files, error: filesError } = await supabase.rpc('get_branch_order_canonical_files', { p_order_id: order.id })
    return { ...order, canonical_files: filesError || !Array.isArray(files) ? [] : files.filter(isRecord).filter((file) => typeof file.id === 'string' && typeof file.original_file_name === 'string') as Array<{ id: string; original_file_name: string }> }
  }))
  return <ServiceStandardQueue
    serviceName="Colored Print"
    serviceCode="colored_print"
    description="Process paid Colored Print orders in the shared Standard queue, then verify the secure claim credential at release."
    orders={hydrated}
    startAction={startColoredPrintOrderAction}
    readyAction={markColoredPrintReadyAction}
    releaseAction={releaseColoredPrintOrderAction}
  />
}
