'use client'

import { useActionState } from 'react'
import { StatusNotice } from '@/components/ui/status-notice'

type ActionState = { status: 'idle' | 'success' | 'error'; message: string }
type StandardAction = (state: ActionState, formData: FormData) => Promise<ActionState>

export const initialStandardActionState: ActionState = { status: 'idle', message: '' }

export function StandardOrderAction({ action, orderId, serviceCode, label, tone = 'blue' }: {
  action: StandardAction
  orderId: string
  serviceCode: string
  label: string
  tone?: 'blue' | 'teal'
}) {
  const [state, formAction, pending] = useActionState(action, initialStandardActionState)
  return <form action={formAction} className="space-y-2">
    <input type="hidden" name="order_id" value={orderId} />
    <input type="hidden" name="service_code" value={serviceCode} />
    <button disabled={pending} className={`min-h-10 rounded-lg px-4 text-sm font-bold text-white disabled:cursor-wait disabled:opacity-60 ${tone === 'teal' ? 'bg-teal-700 hover:bg-teal-800' : 'bg-[#315fdc] hover:bg-[#243b81]'}`}>{pending ? 'Working…' : label}</button>
    {state.message ? <StatusNotice tone={state.status === 'error' ? 'error' : 'success'} className="max-w-xs text-xs">{state.message}</StatusNotice> : null}
  </form>
}
