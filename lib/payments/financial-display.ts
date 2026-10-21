import type { FinancialState } from './mr08-financial-state'

const philippineTime = new Intl.DateTimeFormat('en-PH', {
  timeZone: 'Asia/Manila', dateStyle: 'medium', timeStyle: 'short',
})
export function formatFinancialTime(instant: string) {
  return philippineTime.format(new Date(instant))
}
export function settlementRefreshMessage(previous: FinancialState, current: FinancialState) {
  if (current.closed_at) return 'This order is Cancelled — Not Fulfilled. Collection and claiming are unavailable.'
  if (current.settled) return previous.settled
    ? 'Settlement checked. This order remains fully settled.'
    : 'Full settlement is now verified.'
  if (current.paid_centavos !== previous.paid_centavos || current.excess_centavos !== previous.excess_centavos
    || current.receipts.length !== previous.receipts.length) return 'Verified receipt information has been updated. A remaining balance is still unpaid.'
  return 'Settlement checked. No new verified receipt is available yet. Online payment confirmation may still be arriving.'
}
