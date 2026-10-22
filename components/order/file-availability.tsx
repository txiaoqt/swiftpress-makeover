import type { ReactNode } from 'react'
import type { FileAvailability } from '../../lib/files/availability'

export function FileAvailabilityControls({ state, children }: { state?: FileAvailability; children: ReactNode }) {
  if (state === 'available') return children
  return <p className="mt-2 text-xs text-slate-500">{state === 'expired'
    ? 'ⓘ Files have expired and are no longer available.'
    : 'Files are temporarily unavailable.'}</p>
}
