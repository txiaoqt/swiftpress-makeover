/** Catalog observations never authorize a Storage mutation or finalization. */
export function parseReconciliationObservation(value: unknown) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const row = value as Record<string, unknown>
  if (row.protocol !== 1 || row.authorizes_deletion !== false || row.physical_absence !== 'unverified') return null
  for (const key of ['seeded', 'observed', 'present', 'absent', 'reappeared', 'review']) {
    if (!Number.isSafeInteger(row[key]) || (row[key] as number) < 0 || (row[key] as number) > 20) return null
  }
  const observed = row.observed as number
  if ((row.seeded as number) > 10
    || (row.present as number) + (row.absent as number) + (row.review as number) !== observed
    || (row.reappeared as number) > (row.present as number) + (row.review as number)) return null
  return { observed, review: row.review as number, reappeared: row.reappeared as number }
}
