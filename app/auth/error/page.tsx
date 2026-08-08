import Link from 'next/link'

export default function AuthenticationErrorPage() {
  return (
    <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
      <div className="mx-auto w-full max-w-md">
        <section
          aria-labelledby="authentication-error-heading"
          className="rounded-2xl border border-slate-200 bg-white p-6 text-center shadow-sm sm:p-8"
        >
          <p className="text-sm font-semibold uppercase tracking-[0.14em] text-teal-700">
            SwiftPress
          </p>

          <h1
            id="authentication-error-heading"
            className="mt-4 text-2xl font-bold tracking-tight text-slate-950"
          >
            Google authentication could not be completed
          </h1>

          <p className="mt-4 text-sm leading-6 text-slate-600">
            Return to sign in and try again. SwiftPress
            could not establish an approved Registered
            Customer session.
          </p>

          <Link
            href="/login"
            className="mt-6 inline-flex min-h-12 w-full items-center justify-center rounded-xl bg-teal-800 px-5 py-3 font-semibold text-white outline-none transition hover:bg-teal-900 focus-visible:ring-2 focus-visible:ring-teal-700 focus-visible:ring-offset-2"
          >
            Return to sign in
          </Link>
        </section>
      </div>
    </main>
  )
}