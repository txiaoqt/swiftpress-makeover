/**
 * Pure, non-authoritative proposed transfer accounting. Does not attest physical
 * dispatch/receipt and NEVER writes stock or package verification state.
 *
 * The protected database transaction must validate branch actors, signatures,
 * scope versions and locks again before accepting any proposal.
 */
export type PhysicalPackageBatch = {
  id: string
  capacity: string
  unopened: number
  openedBase: string
}

export type PackageTransferSelection = {
  batchId: string
  unopened: number
  openedBase: string
}

export type PackageScopeEvidence = {
  verified: boolean
  version: number
  baseBalance: string
  batches: PhysicalPackageBatch[]
}

export type PhysicalReceiptEvidence = {
  confirmedBy: string
  expectedVersion: number
  items: PackageTransferSelection[]
}

export type PackageTransferPlan = {
  baseQuantity: string
  expectedSourceVersion: number
  expectedDestinationVersion: number
  sourceAfter: PhysicalPackageBatch[]
  incoming: PhysicalPackageBatch[]
  destinationAfter: PhysicalPackageBatch[] | null
  sourceLedgerProposalBalances: boolean
  destinationEvidenceCandidateMatches: boolean
  awaitsPhysicalReceipt: boolean
}

/** Fixed 4-decimal inventory arithmetic; no binary floating-point packages. */
const scale = (value: string): bigint | null => {
  if (!/^(?:0|[1-9]\d{0,9})(?:\.\d{1,4})?$/.test(value)) return null
  const [whole, fraction = ''] = value.split('.')
  const result = BigInt(whole) * BigInt(10000) + BigInt((fraction + '0000').slice(0, 4))
  return result <= BigInt('99999999999999') ? result : null
}
const format = (value: bigint): string => {
  const whole = (value / BigInt(10000)).toString()
  const fraction = (value % BigInt(10000)).toString().padStart(4, '0').replace(/0+$/, '')
  return fraction ? whole + '.' + fraction : whole
}
const safeCount = (n: number) => Number.isSafeInteger(n) && n >= 0 && n <= 9999999999
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function validPackages(batches: PhysicalPackageBatch[], balance: string): boolean {
  const total = scale(balance)
  if (total === null || batches.length > 100) return false
  const known = new Set<string>()
  let sum = BigInt(0)
  for (const row of batches) {
    if (!row.id || known.has(row.id) || !safeCount(row.unopened)) return false
    known.add(row.id)
    const capacity = scale(row.capacity), opened = scale(row.openedBase)
    if (capacity === null || capacity <= BigInt(0) ||
        opened === null || opened > capacity) return false
    sum += BigInt(row.unopened) * capacity + opened
  }
  return sum === total
}

function selectedExactly(expected: PackageTransferSelection[], actual: PackageTransferSelection[]): boolean {
  if (expected.length !== actual.length) return false
  const normalized = (rows: PackageTransferSelection[]) => rows
    .map(row => {
      const opened = scale(row.openedBase)
      return opened === null ? null : [row.batchId, row.unopened.toString(), format(opened)].join(':')
    })
    .sort()
  const a = normalized(expected), b = normalized(actual)
  return a.every((value, index) => value !== null && value === b[index])
}

export function planProvenanceTransfer({
  source, destination, baseQuantity, selections, receipt,
}: {
  source: PackageScopeEvidence
  destination: PackageScopeEvidence
  baseQuantity: string
  selections: PackageTransferSelection[]
  receipt?: PhysicalReceiptEvidence | null
}): PackageTransferPlan | null {
  const quantity = scale(baseQuantity)
  if (!source.verified || !Number.isSafeInteger(source.version) || source.version < 0 ||
      !Number.isSafeInteger(destination.version) || destination.version < 0 ||
      quantity === null || quantity <= BigInt(0) ||
      selections.length === 0 || selections.length > 100 ||
      !validPackages(source.batches, source.baseBalance)) return null
  const beforeSource = scale(source.baseBalance)
  if (beforeSource === null || quantity > beforeSource) return null
  const sourceAfter = source.batches.map(row => ({ ...row }))
  const selected = new Set<string>()
  let sum = BigInt(0)
  const incoming: PhysicalPackageBatch[] = []
  for (const line of selections) {
    if (!line.batchId || selected.has(line.batchId) || !safeCount(line.unopened)) return null
    selected.add(line.batchId)
    const group = sourceAfter.find(row => row.id === line.batchId)
    if (!group) return null
    const opened = scale(line.openedBase), capacity = scale(group.capacity)
    const originalOpened = scale(group.openedBase)
    if (opened === null || capacity === null || originalOpened === null ||
      (line.unopened === 0 && opened === BigInt(0)) ||
      line.unopened > group.unopened || opened > originalOpened) return null
    group.unopened -= line.unopened
    group.openedBase = format(originalOpened - opened)
    sum += BigInt(line.unopened) * capacity + opened
    incoming.push({
      id: group.id,
      capacity: group.capacity,
      unopened: line.unopened,
      openedBase: format(opened),
    })
  }
  if (sum !== quantity || !validPackages(sourceAfter, format(beforeSource - quantity))) return null

  // This is only an unauthenticated client-side candidate match. The protected DB\n  // MUST independently authorize the actor, verify the immutable manifest and\n  // witness physical receipt before changing any persisted verification state.
  const destinationBaselineTrusted = destination.verified &&
    validPackages(destination.batches, destination.baseBalance)
  const attested = Boolean(receipt && uuid.test(receipt.confirmedBy) &&
    receipt.expectedVersion === destination.version && selectedExactly(selections, receipt.items))
  const destinationEvidenceCandidateMatches = Boolean(destinationBaselineTrusted && attested)
  const destinationAfter = destinationEvidenceCandidateMatches
    ? [...destination.batches.map(row => ({ ...row })),
      ...incoming.map((row, index) => ({ ...row, id: 'receipt:' + index }))]
    : null
  const destinationBalance = scale(destination.baseBalance)
  if (destinationEvidenceCandidateMatches && (destinationBalance === null ||
      !validPackages(destinationAfter ?? [], format(destinationBalance + quantity)))) return null

  return {
    baseQuantity: format(quantity),
    expectedSourceVersion: source.version,
    expectedDestinationVersion: destination.version,
    sourceAfter,
    incoming,
    destinationAfter,
    sourceLedgerProposalBalances: true,
    destinationEvidenceCandidateMatches,
    awaitsPhysicalReceipt: !destinationEvidenceCandidateMatches,
  }
}
