import { CustomerHeader } from '../../../../components/layout/customer-branding-header'

export default function LoadingOrderUpload() {
  return (
    <>
      <CustomerHeader variant="order" showBranchLink={false} />

      <main
        aria-busy="true"
        className="min-h-screen bg-white px-5 pb-20 pt-10 sm:px-8"
      >
        <div className="mx-auto w-full max-w-5xl">
          <p className="sr-only" role="status">
            Loading your order setup…
          </p>

          <div className="mx-auto mt-14 max-w-md animate-pulse">
            <div className="mx-auto h-8 w-72 rounded-full bg-slate-200" />
            <div className="mx-auto mt-7 h-10 w-44 rounded-lg bg-slate-200" />
            <div className="mx-auto mt-4 h-5 w-72 rounded bg-slate-100" />
          </div>

          <div className="mt-10 animate-pulse rounded-2xl border border-slate-200 bg-white p-4 shadow-md sm:p-8">
            <div className="h-28 rounded-xl bg-[#edf0ff]" />
            <div className="mt-7 h-7 w-40 rounded bg-slate-200" />
            <div className="mt-4 h-44 rounded-xl bg-[#edf0ff]" />
            <div className="mt-8 h-7 w-48 rounded bg-slate-200" />
            <div className="mt-4 h-20 rounded-xl bg-slate-100" />
          </div>
        </div>
      </main>
    </>
  )
}
