'use client'

import { useState, type InputHTMLAttributes } from 'react'

type PasswordInputProps = Omit<InputHTMLAttributes<HTMLInputElement>, 'type'> & {
  containerClassName?: string
  visibilityLabel: string
}

export function PasswordInput({
  className = '',
  containerClassName = 'mt-1.5',
  visibilityLabel,
  disabled,
  ...props
}: PasswordInputProps) {
  const [visible, setVisible] = useState(false)

  return (
    <div className={`relative ${containerClassName}`}>
      <input
        {...props}
        type={visible ? 'text' : 'password'}
        disabled={disabled}
        className={`${className} !mt-0 !pr-14 [&::-ms-clear]:hidden [&::-ms-reveal]:hidden`}
      />
      <button
        type="button"
        aria-label={`${visible ? 'Hide' : 'Show'} ${visibilityLabel}`}
        aria-pressed={visible}
        disabled={disabled}
        onClick={() => setVisible((current) => !current)}
        className="absolute inset-y-0 right-1 flex w-11 items-center justify-center rounded-md text-slate-600 outline-none hover:text-blue-900 focus-visible:ring-2 focus-visible:ring-blue-900 focus-visible:ring-inset disabled:cursor-not-allowed disabled:opacity-50"
      >
        <svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" className="size-5">
          <path d="M2.5 12s3.5-6 9.5-6 9.5 6 9.5 6-3.5 6-9.5 6-9.5-6-9.5-6Z" />
          <circle cx="12" cy="12" r="3" />
          {visible ? <path d="M3 21 21 3" /> : null}
        </svg>
      </button>
    </div>
  )
}
