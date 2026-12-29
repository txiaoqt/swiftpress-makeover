import ts from 'typescript'

// Shared files also contain privileged operations. Include only these declarations,
// and reject a new dependency rather than pulling the other exports into the SPA.
const branches = 'app/super-admin/branches/actions.ts'
const payments = 'app/order/draft/[submissionId]/payment/actions.ts'
export const parts = new Map([
  ['app/staff/orders/create-manual/operational-actions.ts', {
    names: [
      'readManualFilesAction',
      'readManualConfigurationAction',
      'saveManualConfigurationAction',
      'readManualCostAction',
      'lockManualQuoteAction',
      'readManualPaymentAction',
      'readManualLockedConfigurationAction',
      'confirmManualPaymentAction',
      'closeManualDraftAction',
      'calculateManualCostAction',
    ],
    helpers: ['staff'],
    imports: [
      'order/registered-customer-photo-print',
      'staff/manual-workflow',
      '@/web/nav',
      'auth/branch-admin',
      'staff/manual-drafts',
      'staff/manual-contract',
      'staff/manual-operations',
    ],
  }],
  [branches, {
    names: ['activateBranchAction', 'deactivateBranchAction'],
    helpers: ['uuidPattern', 'read', 'changeBranchStatus', 'BranchActionState'],
    imports: ['@/web/invalidation', '../../../lib/auth/super-admin'],
  }],
  [payments, {
    names: ['readRegisteredCustomerPaymentState', 'selectPaymentArrangement'],
    helpers: ['uuidPattern', 'isRecord', 'parseMoney', 'parsePaymentState', 'RecordValue', 'PaymentState'],
    imports: [
      'auth/registered-customer',
      'order/registered-customer-submission',
      'payments/mr08-financial-reader',
      'payments/mr08-financial-state',
    ],
  }],
])
const manual = {
  names: [
    'ManualContractUnavailable',
    'manualRpc',
    'readManualFiles',
    'readManualConfiguration',
    'manualCost',
    'manualPaymentReview',
    'manualLockedConfigurationReview',
    'requireManualOutcome',
  ],
  helpers: [],
  imports: [
    'order/photo-preferences',
    'auth/branch-admin',
    'order/registered-customer-bw-print',
    'order/registered-customer-colored-print',
    'order/registered-customer-book-binding-configuration',
    'order/registered-customer-book-binding-cost',
    'order/registered-customer-photo-print',
    './manual-drafts',
    './manual-contract',
    './manual-workflow',
    'backend/read-recovery',
  ],
}
export function selectCode(file, code) {
  const part = file === 'lib/staff/manual-operations.ts' ? manual : parts.get(file)
  if (!part) return code.replace(/^\s*['"]use server['"];?/, '')
  const ast = ts.createSourceFile(file, code, ts.ScriptTarget.Latest)
  const allowed = new Set([...part.names, ...part.helpers])
  return ast.statements.filter((node) => {
    if (ts.isImportDeclaration(node)) return part.imports.some((p) => node.moduleSpecifier.text.endsWith(p))
    if (ts.isVariableStatement(node)) {
      return node.declarationList.declarations.every((d) => allowed.has(d.name.text))
    }
    return allowed.has(node.name?.text)
  }).map((node) => node.getText(ast)).join('\n')
}
