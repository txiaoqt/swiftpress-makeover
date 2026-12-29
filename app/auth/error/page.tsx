import { getPublicShopBranding } from '@/lib/public/shop-branding'
import Link from '@/web/link'

export default async function AuthenticationErrorPage({ searchParams }: { searchParams?: Promise<{ reason?: string }> }) {
  const { shop_name: shopName } = await getPublicShopBranding()
  const reason = (await searchParams)?.reason
  const staffGoogle = reason === 'staff-google'
  const unavailable = reason === 'unavailable'
  return (
    <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
      <div className="mx-auto w-full max-w-md">
        <section
          aria-labelledby="authentication-error-heading"
          role="alert"
          className="rounded-2xl border border-red-300 bg-red-50 p-6 text-center text-red-950 shadow-sm sm:p-8"
        >
          <p className="text-sm font-semibold uppercase tracking-[0.14em] text-red-900">
            {shopName}
          </p>

          <h1
            id="authentication-error-heading"
            className="mt-4 text-2xl font-bold tracking-tight text-slate-950"
          >
            {staffGoogle ? 'Staff accounts require password sign-in' : 'Authentication could not be completed'}
          </h1>

          <p className="mt-4 text-sm leading-6 text-slate-600">
            {staffGoogle ? 'Google sign-in is available to Registered Customers only. Use your staff email and password, or contact your Super Admin for onboarding help.' : unavailable ? 'Session verification is temporarily unavailable. Return to sign in and retry; this does not mean your account was rejected.' : `Return to sign in and try again. ${shopName} could not establish a valid session.`}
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
