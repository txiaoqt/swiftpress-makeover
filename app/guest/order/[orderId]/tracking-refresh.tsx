'use client'

import { useEffect } from 'react'
import { useRouter } from 'next/navigation'

export function TrackingRefresh({ complete }: { complete: boolean }) {
  const router = useRouter()
  useEffect(() => {
    if (complete) return
    const timer = window.setInterval(() => router.refresh(), 15_000)
    return () => window.clearInterval(timer)
  }, [complete, router])
  return <p className="text-xs text-slate-500">Status refreshes securely every 15 seconds.</p>
}
