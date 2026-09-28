'use client'
import { useEffect, useRef, useState } from 'react'
import { useRouter } from 'next/navigation'

export function GuestPaymentRefresh({ active }: { active: boolean }) {
  const router = useRouter()
  const count = useRef(0)
  const [exhausted, setExhausted] = useState(false)
  useEffect(() => {
    if (!active) return
    const timer = setInterval(() => {
      if (++count.current > 40) { clearInterval(timer); setExhausted(true); return }
      router.refresh() // Protected server reads only; never confirms payment.
    }, 5000)
    return () => clearInterval(timer)
  }, [active, router])
  return active ? <p role="status" className="mx-auto mt-4 flex w-full flex-wrap items-center justify-center gap-x-2 gap-y-1 text-center text-sm text-slate-600 sm:w-[70%]">{exhausted ? 'Still awaiting payment confirmation.' : 'Checking for payment updates…'} <button type="button" onClick={() => router.refresh()} className="rounded px-2 py-1 font-semibold text-[#4774f6] underline outline-none focus-visible:ring-2 focus-visible:ring-blue-600 focus-visible:ring-offset-2">Refresh status</button></p> : null
}
