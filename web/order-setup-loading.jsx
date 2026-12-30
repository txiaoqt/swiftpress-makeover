import { useSyncExternalStore } from 'react'
import { earlyUpload } from './early-upload.mjs'

function useAttempt() {
  return useSyncExternalStore(earlyUpload.subscribe, earlyUpload.get, () => null)
}

// Keep the native picker mounted across the service -> draft route change.
export function EarlyFileInput() {
  const attempt = useAttempt()
  if (!attempt) return null
  return <input hidden type="file" id="early-customer-file" key={attempt.token}
    accept={['bw_print', 'colored_print'].includes(attempt.service) ? '.pdf,.docx' : undefined}
    onCancel={() => earlyUpload.select(attempt.token, null)}
    onChange={event => {
      const file = event.target.files?.[0]
      event.target.value = ''
      if (file) earlyUpload.select(attempt.token, file)
    }} />
}

export function OrderSetupLoading() {
  const attempt = useAttempt()
  return <div className="setup-opening mx-auto w-full max-w-3xl py-4 text-[#19285f]">
    <h1 className="text-2xl font-bold tracking-tight sm:text-center sm:text-4xl">Order Setup</h1>
    <p className="mt-2 text-sm text-slate-600 sm:text-center">Add your files and choose your printing options.</p>
    <div className="mt-6 rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
      {attempt && <div className="mb-4">
        <h2 className="mb-3 font-bold">Add files</h2>
        <div className="flex flex-wrap items-center justify-between gap-3 rounded-lg border border-dashed border-blue-300 bg-blue-50 p-3"
          onDragOver={event => event.preventDefault()}
          onDrop={event => {
            event.preventDefault()
            const files = event.dataTransfer.files
            if (!attempt.file && files.length === 1) earlyUpload.select(attempt.token, files[0])
          }}>
          <div className="min-w-0 flex-1 text-sm">
            <p className="break-all font-semibold" aria-live="polite">{attempt.file?.name || 'Choose a file or drop it here'}</p>
            <p className="mt-1 text-xs text-slate-600">Upload starts once your order is verified.</p>
          </div>
          <button type="button" className="min-h-11 rounded-lg border border-blue-200 bg-white px-3 text-sm font-semibold text-blue-700"
            onClick={() => {
              if (attempt.file) return earlyUpload.select(attempt.token, null)
              earlyUpload.opening(attempt.token)
              document.getElementById('early-customer-file')?.click()
            }}>
            {attempt.file ? 'Remove' : 'Choose file'}
          </button>
        </div>
      </div>}
      <p role="status" className="flex items-center gap-3 text-sm font-semibold">
        <span aria-hidden="true" className="size-4 rounded-full border-2 border-blue-600 border-t-transparent motion-safe:animate-spin" />
        Preparing your order…
      </p>
    </div>
  </div>
}
