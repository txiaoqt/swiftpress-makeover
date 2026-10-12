export const maximumQuantity = 2147483647

export function validQuantity(value: string, maximum = maximumQuantity) {
  return /^[1-9][0-9]*$/.test(value) && Number.isSafeInteger(Number(value)) && Number(value) <= maximum
}

export function editableQuantity(value: string, maximum = maximumQuantity) {
  return value === '' || value === '0' || validQuantity(value, maximum)
}

export function initialQuantity(value: unknown, maximum = maximumQuantity) {
  const text = String(value ?? '')
  return validQuantity(text, maximum) ? text : '1'
}
