'use client'

import { useEffect } from 'react'
import { useRouter } from 'next/navigation'

export function AnalysisRefresh({ active }: { active: boolean }) {
  const router = useRouter()
  useEffect(() => {
    if (!active) return
    const timer = window.setInterval(() => router.refresh(), 2000)
    return () => window.clearInterval(timer)
  }, [active, router])
  return active ? <p role="status" className="mt-5 rounded-xl bg-blue-50 p-4 text-sm font-medium text-blue-950">Analysis is running. This page updates automatically.</p> : null
}
