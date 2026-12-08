import type { ManualConfiguration, ManualDocumentPage } from './manual-contract'
import { bookSelection, printSelection, configurationSelectionKey } from '../order/configuration-save'
import { unifiedPhotoSelectionKey } from '../order/unified-order-state'

export function manualSavedSelection(c: ManualConfiguration) {
  if (c.service_code === 'book_binding') return bookSelection(c.paper_size, c.quantity, c.book_title_line_count, c.book_name_count)
  if (c.service_code === 'photo_print') {
    const option = c.options.find(item => item.code === c.selected_option_code)
    return option ? unifiedPhotoSelectionKey({ submissionId: c.submission_id, fileId: c.file?.id ?? null,
      mode: option.category, optionCode: option.code, material: c.selected_material ?? (option.category === 'loose_print' ? 'matte' : null),
      quantity: c.quantity, addOns: c.selected_add_ons, nameToDisplay: c.name_to_display ?? '' }) : null
  }
  return printSelection(c.paper_size, c.service_code === 'colored_print' ? c.paper_stock : null, c.quantity,
    c.finishing_items[0]?.finishing_code ?? 'none', c.finishing_items[0]?.quantity ?? 1,
    Object.fromEntries(c.finishing_items.filter(item => item.finishing_code === 'lamination').map(item => [`${item.target_file_id}:${item.target_page_number}`, item.quantity])))
}

export function manualSelectionScope(c: ManualConfiguration, pages: ManualDocumentPage[]) {
  return configurationSelectionKey([c.submission_id, 'files' in c ? c.files : null, 'file' in c ? c.file?.id : null, pages])
}
