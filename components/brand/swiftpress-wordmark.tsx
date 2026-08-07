import Link from "next/link";

export function SwiftPressWordmark() {
  return (
    <Link
      href="/"
      aria-label="SwiftPress home"
      className="inline-flex items-center gap-2.5 rounded-xl font-bold tracking-tight text-slate-950"
    >
      <span
        aria-hidden="true"
        className="grid size-10 place-items-center rounded-xl bg-blue-600 text-white shadow-sm"
      >
        <svg
          viewBox="0 0 24 24"
          className="size-6"
          fill="none"
          xmlns="http://www.w3.org/2000/svg"
        >
          <path
            d="M7 3.5h10v4H7v-4Z"
            fill="currentColor"
            opacity="0.8"
          />
          <path
            d="M6.25 7.5h11.5A2.75 2.75 0 0 1 20.5 10.25v5A2.75 2.75 0 0 1 17.75 18H17v2.5H7V18h-.75A2.75 2.75 0 0 1 3.5 15.25v-5A2.75 2.75 0 0 1 6.25 7.5Z"
            stroke="currentColor"
            strokeWidth="1.5"
          />
          <path
            d="M8.5 14.5h7v4.5h-7v-4.5Z"
            fill="currentColor"
          />
          <circle cx="16.75" cy="10.75" r="0.85" fill="currentColor" />
        </svg>
      </span>

      <span className="text-xl">
        Swift<span className="text-blue-600">Press</span>
      </span>
    </Link>
  );
}