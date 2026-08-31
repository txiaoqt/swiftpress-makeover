import assert from 'node:assert/strict'
import test from 'node:test'

import {
  parseCustomerOrderDetail,
  parseCustomerOrders,
} from './registered-customer-orders.ts'

function orderSummary(overrides = {}) {
  return {
    id: '00000000-0000-0000-0000-000000000001',
    order_reference: 'SP-000001',
    service_display_name: 'B&W Print',
    branch_name: 'PUP Sta. Mesa Branch',
    status: 'confirmed',
    total_amount: 120,
    total_pages: 10,
    created_at: '2026-08-25T00:00:00.000Z',
    earliest_ready_at: null,
    ...overrides,
  }
}

test('parses canonical branch metadata for an order summary', () => {
  const parsed = parseCustomerOrders([orderSummary()])

  assert.ok(parsed)
  assert.equal(parsed[0].branch_name, 'PUP Sta. Mesa Branch')
})

test('retains distinct persisted branches across services', () => {
  const parsed = parseCustomerOrders([
    orderSummary({
      id: '00000000-0000-0000-0000-000000000001',
      order_reference: 'SP-000001',
      service_display_name: 'Book Binding',
      branch_name: 'North Shop',
    }),
    orderSummary({
      id: '00000000-0000-0000-0000-000000000002',
      order_reference: 'SP-000002',
      service_display_name: 'B&W Print',
      branch_name: 'South Shop',
    }),
  ])

  assert.ok(parsed)
  assert.deepEqual(
    parsed.map(({ service_display_name, branch_name }) => ({
      service_display_name,
      branch_name,
    })),
    [
      { service_display_name: 'Book Binding', branch_name: 'North Shop' },
      { service_display_name: 'B&W Print', branch_name: 'South Shop' },
    ]
  )
})

test('does not derive historical order branches from current selection state', () => {
  let currentSelectedBranch = 'South Shop'
  const payload = [orderSummary({ branch_name: 'North Shop' })]

  const beforeSelectionChange = parseCustomerOrders(payload)
  currentSelectedBranch = 'Central Shop'
  const afterSelectionChange = parseCustomerOrders(payload)

  assert.equal(currentSelectedBranch, 'Central Shop')
  assert.equal(beforeSelectionChange?.[0].branch_name, 'North Shop')
  assert.equal(afterSelectionChange?.[0].branch_name, 'North Shop')
})

test('fails closed when required branch display data is missing or blank', () => {
  const withoutBranch = orderSummary()
  delete withoutBranch.branch_name

  assert.equal(parseCustomerOrders([withoutBranch]), null)
  assert.equal(parseCustomerOrders([orderSummary({ branch_name: '   ' })]), null)
})

test('parses the persisted branch on service-independent order detail', () => {
  const detail = parseCustomerOrderDetail({
    ...orderSummary({ service_display_name: 'Book Binding' }),
    service_code: 'book_binding',
    branch_name: 'North Shop',
    quantity: 1,
    paper_size: 'a4',
    paper_stock_display_name: null,
    printable_pages: null,
    blank_pages: null,
    confirmed_at: '2026-08-25T00:00:00.000Z',
    processing_started_at: null,
    ready_at: null,
    completed_at: null,
    estimate: null,
    files: [],
    history: [],
    cost_items: [],
    page_analyses: [],
    finishing_items: [],
  })

  assert.ok(detail)
  assert.equal(detail.branch_name, 'North Shop')
})

test('parses protected printable and blank page counts without fabricating historical values', () => {
  const detail = parseCustomerOrderDetail({
    ...orderSummary({ service_display_name: 'Colored Print' }),
    service_code: 'colored_print',
    branch_name: 'North Shop',
    quantity: 2,
    paper_size: 'a4',
    paper_stock_display_name: null,
    printable_pages: 3,
    blank_pages: 1,
    confirmed_at: '2026-08-25T00:00:00.000Z',
    processing_started_at: null,
    ready_at: null,
    completed_at: null,
    estimate: null,
    files: [],
    history: [],
    cost_items: [],
    page_analyses: [],
    finishing_items: [],
  })

  assert.ok(detail)
  assert.equal(detail.printable_pages, 3)
  assert.equal(detail.blank_pages, 1)
  assert.equal(parseCustomerOrderDetail({ ...detail, printable_pages: '3' }), null)
})

test('keeps historical B&W page snapshots compatible without Colored coverage', () => {
  const detail = parseCustomerOrderDetail({
    ...orderSummary(),
    service_code: 'bw_print',
    quantity: 1,
    paper_size: 'a4',
    paper_stock_display_name: null,
    printable_pages: 1,
    blank_pages: 0,
    confirmed_at: '2026-08-25T00:00:00.000Z',
    processing_started_at: null,
    ready_at: null,
    completed_at: null,
    estimate: null,
    files: [],
    history: [],
    cost_items: [],
    page_analyses: [{
      file_id: '00000000-0000-0000-0000-000000000010',
      file_sequence: 1,
      page_number: 1,
      tier_code: 'bw_minimum',
      tier_name: 'Minimum',
      black_coverage_pct: 5,
      analysis_payload: {},
    }],
    finishing_items: [],
  })

  assert.ok(detail)
  assert.equal(detail.page_analyses[0].colored_coverage_pct, undefined)
})

test('keeps physical and pricing coverage distinct in v3 Colored snapshots', () => {
  const detail = parseCustomerOrderDetail({
    ...orderSummary({ service_display_name: 'Colored Print' }),
    service_code: 'colored_print',
    quantity: 1,
    paper_size: 'a4',
    paper_stock_display_name: 'Standard Bond',
    printable_pages: 1,
    blank_pages: 0,
    confirmed_at: '2026-08-27T00:00:00.000Z',
    processing_started_at: null,
    ready_at: null,
    completed_at: null,
    estimate: null,
    files: [],
    history: [],
    cost_items: [],
    page_analyses: [{
      file_id: '00000000-0000-0000-0000-000000000010',
      file_sequence: 1,
      page_number: 1,
      tier_code: 'colored_whole',
      tier_name: 'Whole Color',
      black_coverage_pct: 0,
      colored_coverage_pct: 1,
      colored_pricing_coverage_pct: 30,
      analysis_payload: {
        page_classification: 'ACTUAL_COLOR',
        pricing_family: 'colored',
        colored_coverage_pct: 1,
        colored_pricing_coverage_pct: 30,
      },
    }],
    finishing_items: [],
  })

  assert.ok(detail)
  assert.equal(detail.page_analyses[0].colored_coverage_pct, 1)
  assert.equal(detail.page_analyses[0].colored_pricing_coverage_pct, 30)
  assert.equal(detail.page_analyses[0].analysis_payload.colored_pricing_coverage_pct, 30)
})
