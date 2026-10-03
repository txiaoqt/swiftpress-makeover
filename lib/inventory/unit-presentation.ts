const names: Record<string, [string, string]> = {
  square_foot: ['square foot', 'square feet'], linear_foot: ['linear foot', 'linear feet'],
  piece: ['piece', 'pieces'], sheet: ['sheet', 'sheets'], meter: ['meter', 'meters'],
  milliliter: ['milliliter', 'milliliters'], pack: ['package', 'packages'],
}

export function inventoryUnit(unit: string, quantity = 1): string {
  const pair = names[unit] ?? [unit.replaceAll('_', ' '), `${unit.replaceAll('_', ' ')}s`]
  return pair[Math.abs(quantity) === 1 ? 0 : 1]
}

export function inventoryUnitLabel(unit: string): string {
  const text = inventoryUnit(unit)
  return text.charAt(0).toUpperCase() + text.slice(1)
}

export function restockUnits(base: string, reporting: string | null): string[] {
  return reporting && reporting !== base ? [base, reporting] : [base]
}

export function inventoryQuantity(value: number): string {
  return new Intl.NumberFormat('en-PH', { maximumFractionDigits: 4 }).format(value)
}
