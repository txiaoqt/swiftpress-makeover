import Link from'next/link'
import{notFound,redirect}from'next/navigation'
import{readGuestPaymentState}from'./actions'
import { GuestWorkflowProgress } from '../../../../workflow-progress'
import { GuestPaymentRefresh } from './payment-refresh'
import{GuestPaymentPanel}from'./payment-panel'
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
export default async function GuestPaymentPage({params}:{params:Promise<{submissionId:string}>}){
  const{submissionId}=await params
  if(!uuid.test(submissionId))notFound()
  const state=await readGuestPaymentState(submissionId)
  if(!state)notFound()
  if(state.orderId&&['processing','ready_for_claiming','completed'].includes(state.orderStatus??''))redirect(`/guest/order/${state.orderId}`)
  const confirmed=state.paymentStatus==='successful'&&state.orderStatus==='confirmed'
  const pending=state.paymentStatus==='pending'&&state.orderStatus==='pending'&&state.orderId
  return <main className="min-h-screen bg-white px-5 pb-20 pt-8 sm:px-8 sm:pt-10"><div className="mx-auto max-w-5xl">
    <GuestWorkflowProgress submissionId={submissionId} step="Payment" photo={state.serviceCode === 'photo_print'} locked backNavigation={<Link href={`/guest/order/draft/${submissionId}/review`} className="mt-4 inline-flex min-h-11 items-center rounded-lg px-2 text-sm font-semibold text-[#315fdc] outline-none hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2"><span aria-hidden className="mr-2">←</span>Back to cost review</Link>} />
    <header className="mt-5 text-center"><p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">Secure Guest order</p><h1 className="mt-2 text-4xl font-bold text-[#19285f]">{confirmed?'Payment confirmed':pending?'Payment confirmation pending':'Choose payment'}</h1></header>
    {confirmed&&state.orderId?<section className="mx-auto mt-8 max-w-5xl rounded-2xl bg-emerald-50 p-6 text-center"><p className="font-semibold text-emerald-950">Your payment was verified and order {state.orderReference} is confirmed.</p></section>:pending?<section className="mx-auto mt-5 w-full rounded-2xl border border-amber-200 bg-amber-50 p-4 text-center sm:w-[70%]"><span aria-hidden="true" className="mx-auto grid size-12 place-items-center rounded-full bg-teal-50 text-teal-700"><svg viewBox="0 0 24 24" fill="none" className="size-6" stroke="currentColor" strokeWidth="1.8"><circle cx="12" cy="12" r="8.5"/><path d="M12 7.5v5l3 1.75" strokeLinecap="round" strokeLinejoin="round"/></svg></span><p className="mt-2 font-semibold text-amber-950">Order {state.orderReference} is waiting for branch staff to confirm payment.</p></section>:<GuestPaymentPanel submissionId={submissionId} state={state}/>}
    {pending?<div className="mx-auto mt-6 w-full sm:w-[70%]"><Link href={`/guest/order/${state.orderId}`} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Track your order</Link></div>:null}
    {confirmed&&state.orderId?<div className="mx-auto mt-6 w-full sm:w-[70%]"><Link href={`/guest/order/${state.orderId}`} className="flex min-h-12 w-full items-center justify-center rounded-xl bg-[#4774f6] px-5 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2">Track your order</Link></div>:null}
    <GuestPaymentRefresh active={!confirmed} />
  </div></main>
}
