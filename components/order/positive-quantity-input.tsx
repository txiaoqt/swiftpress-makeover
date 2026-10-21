'use client'

import { useEffect, useRef, useState, type InputHTMLAttributes } from 'react'
import { editableQuantity, initialQuantity, maximumQuantity, validQuantity } from '@/lib/order/positive-quantity'

type Props = Omit<InputHTMLAttributes<HTMLInputElement>, 'value' | 'defaultValue' | 'onChange' | 'type' | 'max'> & {
  value: string | number
  max?: number
  onValueChange: (value: string) => void
  onEdit?: () => void
}

// Only positive copy/piece controls use this component; optional zeros retain their own inputs.
export function PositiveQuantityInput({ value, max = maximumQuantity, onValueChange, onEdit, onBlur, ...props }: Props) {
  const canonical = initialQuantity(value, max)
  const [edit, setEdit] = useState({ canonical, text: canonical })
  const inputRef = useRef<HTMLInputElement>(null)
  if (edit.canonical !== canonical) setEdit({ canonical, text: canonical })

  useEffect(() => {
    const input = inputRef.current
    const form = input?.form
    if (!input || !form) return
    function guard(event: Event) {
      if (input!.disabled || validQuantity(input!.value, max)) return
      event.preventDefault()
      event.stopImmediatePropagation()
      setEdit({ canonical, text: '1' })
      onValueChange('1')
      input!.focus()
    }
    form.addEventListener('submit', guard, true)
    return () => form.removeEventListener('submit', guard, true)
  }, [canonical, max, onValueChange])

  return <input {...props} ref={inputRef} type="text" inputMode="numeric" autoComplete="off"
    value={edit.canonical === canonical ? edit.text : canonical}
    onChange={event => {
      const text = event.target.value
      if (!editableQuantity(text, max)) return
      onEdit?.()
      setEdit({ canonical, text })
      if (validQuantity(text, max)) onValueChange(text)
    }}
    onBlur={event => {
      if (!validQuantity(event.target.value, max)) {
        setEdit({ canonical, text: '1' })
        onValueChange('1')
      }
      onBlur?.(event)
    }} />
}
