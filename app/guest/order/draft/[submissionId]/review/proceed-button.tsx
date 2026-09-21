'use client'
import {useActionState} from 'react'
import {proceedGuestSubmission,type GuestProceedState,type GuestServiceCode} from './actions'
const initial:GuestProceedState={status:'idle',message:''}
export function GuestProceedButton({submissionId,serviceCode}:{submissionId:string;serviceCode:GuestServiceCode}){const [state,action,pending]=useActionState(proceedGuestSubmission.bind(null,submissionId,serviceCode),initial);return <form action={action}><button disabled={pending||state.status==='success'} className="min-h-12 w-full rounded-xl bg-[#4774f6] px-5 py-3 font-semibold text-white disabled:opacity-60">{pending?'Locking reviewed order…':state.status==='success'?'Order locked':'Proceed to Payment Selection'}</button>{state.message?<p role={state.status==='error'?'alert':'status'} className={`mt-3 rounded-xl p-4 text-sm ${state.status==='error'?'bg-red-50 text-red-900':'bg-emerald-50 text-emerald-950'}`}>{state.message}</p>:null}</form>}
