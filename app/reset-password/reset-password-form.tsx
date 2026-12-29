"use client";

import Link from "@/web/link";
import { useActionState } from "react";
import { PasswordInput } from "../../components/auth/password-input";
import {
  finishPasswordRecoveryAction,
  resetPasswordAction,
  type ResetPasswordActionState,
} from "./actions";

const initialState: ResetPasswordActionState = {
  status: "idle",
  message: "",
};

export function ResetPasswordForm({ shopName }: { shopName: string }) {
  const [state, formAction, pending] = useActionState(
    resetPasswordAction,
    initialState,
  );

  if (state.status === "success") {
    return (
      <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
        <div className="mx-auto w-full max-w-md">
          <section
            aria-labelledby="password-updated-heading"
            className="rounded-2xl border border-slate-200 bg-white p-6 text-center shadow-sm sm:p-8"
          >
            <h1
              id="password-updated-heading"
              className="text-2xl font-bold tracking-tight text-slate-950"
            >
              Password updated
            </h1>

            <p
              role="status"
              aria-live="polite"
              className="mt-4 rounded-lg border border-emerald-300 bg-emerald-50 p-3 text-sm leading-6 text-emerald-950"
            >
              {state.message}
            </p>

            <form action={finishPasswordRecoveryAction} className="mt-6">
              <button
                type="submit"
                className="inline-flex w-full items-center justify-center rounded-xl bg-teal-700 px-5 py-3 text-sm font-semibold text-white transition hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2"
              >
                Go to sign in
              </button>
            </form>
          </section>
        </div>
      </main>
    );
  }

  return (
    <main className="min-h-screen bg-slate-50 px-5 py-12 sm:px-8">
      <div className="mx-auto w-full max-w-md">
        <div className="mb-8 text-center">
          <Link
            href="/"
            className="inline-flex rounded-md text-2xl font-bold tracking-tight text-slate-950 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-4"
          >
            {shopName}
          </Link>

          <h1 className="mt-8 text-3xl font-bold tracking-tight text-slate-950">
            Create a new password
          </h1>

          <p className="mt-3 text-sm leading-6 text-slate-600">
            Choose a new password for your {shopName} account.
          </p>
        </div>

        <section
          aria-labelledby="reset-password-heading"
          className="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm sm:p-8"
        >
          <h2
            id="reset-password-heading"
            className="text-lg font-semibold text-slate-950"
          >
            Reset password
          </h2>

          <form action={formAction} className="mt-6 space-y-5">
            <div>
              <label
                htmlFor="new-password"
                className="block text-sm font-medium text-slate-800"
              >
                New password
              </label>

              <PasswordInput
                id="new-password"
                name="password"
                visibilityLabel="new password"
                containerClassName="mt-2"
                autoComplete="new-password"
                required
                minLength={6}
                aria-describedby="new-password-help"
                className="mt-2 w-full rounded-xl border border-slate-300 bg-white px-4 py-3 text-base text-slate-950 outline-none transition focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20"
              />

              <p
                id="new-password-help"
                className="mt-2 text-xs leading-5 text-slate-500"
              >
                Use at least 6 characters.
              </p>
            </div>

            <div>
              <label
                htmlFor="confirm-new-password"
                className="block text-sm font-medium text-slate-800"
              >
                Confirm new password
              </label>

              <PasswordInput
                id="confirm-new-password"
                name="confirmPassword"
                visibilityLabel="confirmation password"
                containerClassName="mt-2"
                autoComplete="new-password"
                required
                minLength={6}
                className="mt-2 w-full rounded-xl border border-slate-300 bg-white px-4 py-3 text-base text-slate-950 outline-none transition focus:border-teal-600 focus:ring-2 focus:ring-teal-600/20"
              />
            </div>

            {state.message ? (
              <div
                role="alert"
                aria-live="polite"
                className="rounded-xl border border-red-300 bg-red-50 px-4 py-3 text-sm leading-6 text-red-950"
              >
                {state.message}
              </div>
            ) : null}

            <button
              type="submit"
              disabled={pending}
              className="inline-flex w-full items-center justify-center rounded-xl bg-teal-700 px-5 py-3 text-sm font-semibold text-white transition hover:bg-teal-800 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-teal-600 focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
            >
              {pending ? "Updating password..." : "Update password"}
            </button>
          </form>
        </section>
      </div>
    </main>
  );
}
