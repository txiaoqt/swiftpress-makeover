import assert from 'node:assert/strict'
import { test } from 'node:test'
import { editableQuantity, initialQuantity, maximumQuantity, validQuantity } from '../../lib/order/positive-quantity.ts'

for (const value of ['', '0']) {
  test('temporary edit ' + JSON.stringify(value), () => {
    assert.equal(editableQuantity(value), true)
    assert.equal(validQuantity(value), false)
    assert.equal(initialQuantity(value), '1')
  })
}
for (const value of ['1', '9', '10', '199', '200', String(maximumQuantity)]) {
  test('positive whole quantity ' + value, () => {
    assert.equal(editableQuantity(value), true)
    assert.equal(validQuantity(value), true)
    assert.equal(initialQuantity(value), value)
  })
}
for (const value of ['075', '098', '00', '01', ' 1', '1 ', '+1', '-1', '1.0', '.5', '1e2', '1E2', 'abc', '2a', '2 00', '200\n', '\uFF12\uFF10\uFF10', '\u0662\u0660\u0660', '1,000', String(maximumQuantity + 1), '9007199254740992']) {
  test('reject typing or pasted input ' + JSON.stringify(value), () => {
    assert.equal(editableQuantity(value), false)
    assert.equal(validQuantity(value), false)
    assert.equal(initialQuantity(value), '1')
  })
}
test('Tarpaulin retains inclusive maximum of ten', () => {
  assert.equal(validQuantity('10', 10), true)
  assert.equal(editableQuantity('11', 10), false)
  assert.equal(initialQuantity(11, 10), '1')
})
test('selected lamination quantity is bounded by copies', () => {
  assert.equal(validQuantity('3', 3), true)
  assert.equal(editableQuantity('4', 3), false)
})
test('missing or invalid saved quantities default to one', () => {
  for (const value of [null, undefined, NaN, Infinity, -1, 0, 1.5]) assert.equal(initialQuantity(value), '1')
  assert.equal(initialQuantity(200), '200')
})
