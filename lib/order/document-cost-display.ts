import { amountCentavos, consolidateCustomerPageCosts } from './customer-page-costs'
import { unifiedFileSetKey, unifiedQuoteMatchesConfiguration } from './unified-order-state'
import type { BwCostPreview } from './registered-customer-bw-print'
import type { ColoredCostPreview } from './registered-customer-colored-print'
import type { BookBindingCostPreview } from './registered-customer-book-binding-cost'

/** The server compares the persisted preview while holding the draft lock. */
export function documentCostDisplay(configuration: unknown, quote: BwCostPreview | ColoredCostPreview | BookBindingCostPreview, verified = false) {
  if (!unifiedQuoteMatchesConfiguration(configuration, quote)) return
  const pageCosts = quote.service.code === 'book_binding'
    ? { state: 'legacy' as const } : consolidateCustomerPageCosts(quote)
  const total = amountCentavos(quote.total_amount)
  const lines = quote.cost_items.map(item => amountCentavos(item.line_amount))
  if (pageCosts.state === 'invalid' || total === null || lines.includes(null) ||
      lines.reduce<number>((sum, line) => sum + (line ?? 0), 0) !== total) return
  return {
    verified: verified && quote.status === 'draft' && quote.is_locked === false,
    submissionId: quote.submission_id, service: quote.service.code, branch: quote.branch.id,
    files: unifiedFileSetKey(quote.files),
    pageCosts, total_amount: quote.total_amount,
    cost_items: quote.cost_items.map(({ id, description, quantity, unit_amount, line_amount }) =>
      ({ id, description, quantity, unit_amount, line_amount })),
  }
}
export type DocumentCostDisplay = NonNullable<ReturnType<typeof documentCostDisplay>>
