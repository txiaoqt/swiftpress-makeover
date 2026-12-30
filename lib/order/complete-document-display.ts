import { createClient } from '../supabase/client'
import { documentCostDisplay } from './document-cost-display'
import { parseBwPrintConfiguration, parseBwCostPreview } from './registered-customer-bw-print'
import { parseColoredPrintConfiguration, parseColoredCostPreview } from './registered-customer-colored-print'
import { parseRegisteredCustomerBookBindingConfiguration } from './registered-customer-book-binding-configuration'
import { parseBookBindingCostPreview } from './registered-customer-book-binding-cost'

// Display only. The normal draft refresh still authorizes checkout and previews.
export async function completeDocumentDisplay(owner: string, id: string, service: string, branch: string, files: string) {
  if (!['bw_print', 'colored_print', 'book_binding'].includes(service)) return
  const client = createClient()
  const claims = await client.auth.getClaims()
  if (claims.error || claims.data?.claims.sub !== owner) return
  const [config, result] = await Promise.all([
    client.rpc('get_registered_customer_' + service + '_preferences', { p_submission_id: id }),
    client.rpc('complete_customer_document_quote', { p_submission_id: id, p_service: service }),
  ])
  if (config.error || result.error) return
  const configuration = service === 'bw_print' ? parseBwPrintConfiguration(config.data)
    : service === 'colored_print' ? parseColoredPrintConfiguration(config.data)
      : parseRegisteredCustomerBookBindingConfiguration(config.data)
  const quote = service === 'bw_print' ? parseBwCostPreview(result.data)
    : service === 'colored_print' ? parseColoredCostPreview(result.data)
      : parseBookBindingCostPreview(result.data)
  if (!configuration || configuration.submission_id !== id || !quote) return
  const display = documentCostDisplay(configuration, quote, true)
  if (display?.verified && display.submissionId === id && display.branch === branch &&
      display.service === service && display.files === files) return display
}
