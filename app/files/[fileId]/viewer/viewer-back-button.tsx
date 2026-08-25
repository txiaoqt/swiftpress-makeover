'use client'

export function ViewerBackButton() {
  return <button type="button" onClick={() => window.history.back()} aria-label="Return to previous page" className="inline-flex size-11 items-center justify-center rounded-lg text-[#143d55] outline-none hover:bg-slate-100 focus-visible:ring-2 focus-visible:ring-[#315fdc]">
    <svg aria-hidden="true" viewBox="0 0 24 24" className="size-6 fill-none stroke-current stroke-2" strokeLinecap="round" strokeLinejoin="round"><path d="m15 18-6-6 6-6" /></svg>
  </button>
}
