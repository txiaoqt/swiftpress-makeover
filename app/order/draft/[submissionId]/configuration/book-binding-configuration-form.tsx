'use client'
import { useDocumentAutosave } from '@/components/order/use-document-autosave'
import { useConfigurationSave } from '@/components/order/configuration-save-state'
import { bookSelection } from '@/lib/order/configuration-save'
import { OrderProcessingStatus } from '@/components/order/order-processing-status'

import { useUnifiedOrder } from '../../../../../components/order/unified-order-workflow'

import { PositiveQuantityInput } from '@/components/order/positive-quantity-input'
import { initialQuantity } from '@/lib/order/positive-quantity'

import { useRef, useState, type FormEvent } from 'react'
import { useRouter } from '@/web/nav'
import {
  postgresIntegerMaximum,
  postgresSmallintMaximum,
  type BookBindingPaperSize,
  type RegisteredCustomerBookBindingConfiguration,
} from '../../../../../lib/order/registered-customer-book-binding-configuration'
import { saveRegisteredCustomerBookBindingConfiguration } from './actions'

type BookBindingConfigurationFormProps = {
  initialConfiguration: RegisteredCustomerBookBindingConfiguration
}

type FieldErrors = Partial<
  Record<
    | 'paper_size'
    | 'quantity'
    | 'book_title_line_count'
    | 'book_name_count',
    string
  >
>

const paperSizes: Array<{ value: BookBindingPaperSize; label: string }> = [
  { value: 'short', label: 'Short' },
  { value: 'a4', label: 'A4' },
  { value: 'long', label: 'Long' },
]

function integerError(value: string, minimum: number, label: string) {
  if (!/^(0|[1-9][0-9]*)$/.test(value)) {
    return `${label} must be a whole number.`
  }

  const parsed = Number(value)
  if (!Number.isSafeInteger(parsed) || parsed < minimum) {
    return `${label} must be at least ${minimum}.`
  }

  return ''
}

export function BookBindingConfigurationForm({
  initialConfiguration,
}: BookBindingConfigurationFormProps) {
  const router = useRouter()
  const unified = useUnifiedOrder()
  const inFlightRef = useRef(false)
  const automatic = !!unified?.autosave
  const needsInitialQuote = automatic && initialConfiguration.paper_size === null
  const [paperSize, setPaperSize] = useState<BookBindingPaperSize | null>(
    (unified?.preferences.paperSize === 'a5' ? null : unified?.preferences.paperSize) ?? initialConfiguration.paper_size ?? (needsInitialQuote ? 'short' : null),
  )
  const [quantity, setQuantity] = useState(unified?.preferences.copies ?? initialQuantity(initialConfiguration.quantity))
  const [titleLineCount, setTitleLineCount] = useState(
    unified?.preferences.titleLines ?? String(initialConfiguration.book_title_line_count),
  )
  const [nameCount, setNameCount] = useState(
    unified?.preferences.names ?? String(initialConfiguration.book_name_count),
  )
  const [fieldErrors, setFieldErrors] = useState<FieldErrors>({})
  const [status, setStatus] = useState<'idle' | 'saving' | 'error'>(
    'idle',
  )
  const [statusMessage, setStatusMessage] = useState('')
  const saveState = useConfigurationSave(initialConfiguration.submission_id,
    bookSelection(paperSize, quantity, titleLineCount, nameCount),
    bookSelection(initialConfiguration.paper_size, initialConfiguration.quantity, initialConfiguration.book_title_line_count, initialConfiguration.book_name_count),
    { confirmedCurrent: unified?.current, invalidate: unified?.current ? unified.invalidate : undefined, reconcile: unified && !unified.current && !unified.frozen && !unified.savingPreferences ? unified.recheck : undefined })

  const autosave = useDocumentAutosave(automatic, saveState.key,
    saveState.needsSave && !!paperSize && ((needsInitialQuote && !!unified?.analysisReady) || Object.keys(unified?.preferences ?? {}).length > 0), !!(unified?.savingPreferences || unified?.frozen))



  function resetOperationFeedback() {
    setStatus('idle')
    setStatusMessage('')
  }

  function changeQuantity(delta: number) {
    const current = Number(quantity)
    const next = Number.isSafeInteger(current) ? Math.min(2147483647, Math.max(1, current + delta)) : 1
    setQuantity(String(next))
    unified?.stage?.({ copies: String(next) })
    setFieldErrors((errors) => ({ ...errors, quantity: undefined }))
    resetOperationFeedback()
  }

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (inFlightRef.current || !saveState.needsSave || (automatic && unified?.savingPreferences)) return

    const nextErrors: FieldErrors = {}
    if (!paperSize) nextErrors.paper_size = 'Select a paper size.'

    const quantityMessage = integerError(quantity, 1, 'Copies')
    if (
      quantityMessage ||
      (/^(0|[1-9][0-9]*)$/.test(quantity) &&
        Number(quantity) > postgresIntegerMaximum)
    ) {
      nextErrors.quantity = quantityMessage ||
        `Copies must not exceed ${postgresIntegerMaximum}.`
    }

    const titleMessage = integerError(titleLineCount, 0, 'Title lines')
    if (
      titleMessage ||
      (/^(0|[1-9][0-9]*)$/.test(titleLineCount) &&
        Number(titleLineCount) > postgresSmallintMaximum)
    ) {
      nextErrors.book_title_line_count = titleMessage ||
        `Title lines must not exceed ${postgresSmallintMaximum}.`
    }

    const namesMessage = integerError(nameCount, 0, 'Names')
    if (
      namesMessage ||
      (/^(0|[1-9][0-9]*)$/.test(nameCount) &&
        Number(nameCount) > postgresSmallintMaximum)
    ) {
      nextErrors.book_name_count = namesMessage ||
        `Names must not exceed ${postgresSmallintMaximum}.`
    }

    if (Object.keys(nextErrors).length > 0) {
      setFieldErrors(nextErrors)
      setStatus('error')
      setStatusMessage('Review the highlighted fields and try again.')
      return
    }

    if (automatic) {
      autosave.begin()
      saveState.requireSave()
      unified?.beginPreferences?.()
    } else unified?.start()
    inFlightRef.current = true
    setFieldErrors({})
    setStatus('saving')
    setStatusMessage('Saving…')

    try {
      const result = await saveRegisteredCustomerBookBindingConfiguration(
        initialConfiguration.submission_id,
        {
          paper_size: paperSize,
          quantity,
          book_title_line_count: titleLineCount,
          book_name_count: nameCount,
        },
      )

      if (!autosave.isLatest()) { resetOperationFeedback(); return }
      if (result.status === 'invalid') {
        setFieldErrors(result.fieldErrors)
        setStatus('error')
        setStatusMessage('Review the highlighted fields and try again.')
        return
      }

      if (result.status === 'unavailable') {
        setStatus('error')
        setStatusMessage(result.message)
        return
      }

      setPaperSize(result.configuration.paper_size)
      setQuantity(String(result.configuration.quantity))
      setTitleLineCount(String(result.configuration.book_title_line_count))
      setNameCount(String(result.configuration.book_name_count))
      saveState.markSaved()
      setStatus('idle')
      setStatusMessage('')
      if (automatic && unified?.acceptQuote?.(result.preview)) return
      if (automatic) unified?.showPreview?.(result.preview)
      if (unified) unified.saved()
      else router.push(result.reviewPath)
    } catch {
      if (!autosave.isLatest()) { resetOperationFeedback(); return }
      setStatus('error')
      setStatusMessage('Configuration could not be saved. Please try again.')
    } finally {
      inFlightRef.current = false
      unified?.finish()
    }
  }

  const isSaving = status === 'saving' && !automatic

  return (
    <form ref={autosave.form} onSubmit={handleSubmit} noValidate>
      <fieldset disabled={isSaving} className="min-w-0">
        <legend className="sr-only">Book Binding configuration details</legend>

        <div className="grid min-w-0 gap-6 lg:grid-cols-2 lg:gap-8 [&>div]:min-w-0">
          <div>
            <fieldset className="min-w-0">
              <legend className="text-sm font-semibold text-slate-900">Paper Size</legend>
              <div className="mt-3 grid grid-cols-3 gap-2" aria-describedby={fieldErrors.paper_size ? 'paper-size-error' : undefined}>
                {paperSizes.map((option) => (
                  <label key={option.value} className="relative cursor-pointer">
                    <input
                      type="radio"
                      name="paper_size"
                      value={option.value}
                      checked={paperSize === option.value}
                      onChange={() => {
                        setPaperSize(option.value)
                        unified?.stage?.({ paperSize: option.value })
                        setFieldErrors((errors) => ({ ...errors, paper_size: undefined }))
                        resetOperationFeedback()
                      }}
                      className="peer sr-only"
                    />
                    <span className="flex min-h-12 items-center justify-center rounded-lg border border-slate-200 bg-white px-3 text-sm font-semibold text-slate-800 outline-none transition peer-checked:border-[#315fdc] peer-checked:bg-[#315fdc] peer-checked:text-white peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc] peer-focus-visible:ring-offset-2 peer-disabled:cursor-not-allowed peer-disabled:opacity-60">
                      {option.label}
                    </span>
                  </label>
                ))}
              </div>
              {fieldErrors.paper_size ? <p id="paper-size-error" className="mt-2 text-sm font-medium text-red-700">{fieldErrors.paper_size}</p> : null}
            </fieldset>

            <div className="mt-6">
              <label htmlFor="book-title-line-count" className="text-sm font-semibold text-slate-900">Title Lines on Cover</label>
              <input
                id="book-title-line-count"
                name="book_title_line_count"
                type="text"
                inputMode="numeric"
                autoComplete="off"
                value={titleLineCount}
                onChange={(event) => {
                  setTitleLineCount(event.target.value)
                  unified?.stage?.({ titleLines: event.target.value })
                  setFieldErrors((errors) => ({ ...errors, book_title_line_count: undefined }))
                  resetOperationFeedback()
                }}
                aria-invalid={Boolean(fieldErrors.book_title_line_count)}
                aria-describedby={fieldErrors.book_title_line_count ? 'title-lines-error cover-details-help' : 'cover-details-help'}
                className="mt-3 min-h-12 min-w-0 w-full rounded-lg border border-slate-300 bg-white px-4 text-slate-950 outline-none focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:opacity-60"
              />
              {fieldErrors.book_title_line_count ? <p id="title-lines-error" className="mt-2 text-sm font-medium text-red-700">{fieldErrors.book_title_line_count}</p> : null}
            </div>
          </div>

          <div>
            <div>
              <label htmlFor="book-binding-quantity" className="text-sm font-semibold text-slate-900">Copies</label>
              <div className="mt-3 flex items-center">
                <button type="button" onClick={() => changeQuantity(-1)} disabled={isSaving || Number(quantity) <= 1} aria-label="Decrease copies" className="flex size-12 shrink-0 items-center justify-center rounded-l-lg border border-slate-300 bg-white text-2xl font-semibold text-[#243b81] outline-none transition hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50">−</button>
                <PositiveQuantityInput onEdit={() => { setFieldErrors((errors) => ({ ...errors, quantity: undefined })); resetOperationFeedback() }}
                  id="book-binding-quantity"
                  name="quantity"
                  inputMode="numeric"
                  autoComplete="off"
                  value={quantity}

                  aria-invalid={Boolean(fieldErrors.quantity)}
                  aria-describedby={fieldErrors.quantity ? 'quantity-error' : undefined}
                  className="min-h-12 min-w-0 flex-1 border-y border-slate-300 bg-white px-3 text-center font-semibold text-slate-950 outline-none focus-visible:z-10 focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:opacity-60" onValueChange={value => { setQuantity(value); unified?.stage?.({ copies: value }); setFieldErrors((errors) => ({ ...errors, quantity: undefined })); resetOperationFeedback() }} />
                <button type="button" onClick={() => changeQuantity(1)} disabled={isSaving} aria-label="Increase copies" className="flex size-12 shrink-0 items-center justify-center rounded-r-lg border border-slate-300 bg-white text-2xl font-semibold text-[#243b81] outline-none transition hover:bg-slate-50 focus-visible:z-10 focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50">+</button>
              </div>
              {fieldErrors.quantity ? <p id="quantity-error" className="mt-2 text-sm font-medium text-red-700">{fieldErrors.quantity}</p> : null}
            </div>

            <div className="mt-6">
              <label htmlFor="book-name-count" className="text-sm font-semibold text-slate-900">Names on Cover</label>
              <input
                id="book-name-count"
                name="book_name_count"
                type="text"
                inputMode="numeric"
                autoComplete="off"
                value={nameCount}
                onChange={(event) => {
                  setNameCount(event.target.value)
                  unified?.stage?.({ names: event.target.value })
                  setFieldErrors((errors) => ({ ...errors, book_name_count: undefined }))
                  resetOperationFeedback()
                }}
                aria-invalid={Boolean(fieldErrors.book_name_count)}
                aria-describedby={fieldErrors.book_name_count ? 'names-error cover-details-help' : 'cover-details-help'}
                className="mt-3 min-h-12 min-w-0 w-full rounded-lg border border-slate-300 bg-white px-4 text-slate-950 outline-none focus-visible:border-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc]/30 disabled:cursor-not-allowed disabled:opacity-60"
              />
              {fieldErrors.book_name_count ? <p id="names-error" className="mt-2 text-sm font-medium text-red-700">{fieldErrors.book_name_count}</p> : null}
            </div>
          </div>
        </div>

        <p id="cover-details-help" className="mt-6 border-l-2 border-blue-200 px-3 py-1 text-sm leading-6 text-slate-600">
          SwiftPress uses the cover details when calculating the applicable Book Binding cost.
        </p>
      </fieldset>

      <div aria-live="polite" aria-atomic="true">
        {statusMessage ? (
          status === 'saving' ? <OrderProcessingStatus className="mt-3" label="Saving" /> : <p role={status === 'error' ? 'alert' : 'status'} className={status === 'error' ? 'mt-5 rounded-lg border border-red-200 bg-red-50 p-4 text-sm font-medium text-red-900' : 'mt-3 text-sm text-slate-600'}>
            {statusMessage}
          </p>
        ) : null}
      </div>

      {automatic && status !== 'error' ? <p role="status" className="mt-3 text-sm text-slate-600">{status === 'saving' ? '' : unified?.savingPreferences ? 'Updating cost…' : saveState.needsSave ? 'Changes save automatically.' : 'Preferences saved'}</p> : <button type="submit" disabled={isSaving || !saveState.needsSave} aria-busy={isSaving} className={unified ? "ml-0 mt-5 flex h-9 w-[75%] max-w-[21rem] items-center justify-center rounded-md border border-[#2563eb] bg-white px-4 text-sm font-semibold text-[#2563eb] outline-none transition-colors hover:bg-blue-50 focus-visible:ring-2 focus-visible:ring-[#2563eb] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60 sm:h-10" : "mx-auto mt-6 flex min-h-12 w-full max-w-sm items-center justify-center rounded-lg bg-[#4774f6] px-6 py-3 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"}>
        {isSaving ? 'Saving…' : automatic ? 'Retry' : unified ? 'Save' : 'Save and Review Cost'}
      </button>}
    </form>
  )
}
