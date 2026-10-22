'use client'

import {
  useCallback,
  useEffect,
  useRef,
  useState,
  type ChangeEvent,
  type DragEvent,
  type ReactNode,
} from 'react'
import { useRouter } from 'next/navigation'

import { createClient } from '../../../../lib/supabase/client'
import { useRegisteredDraftLifecycle, useRegisteredDraftWriteTracking, useRegisteredDraftExclusiveWrites } from '../../../../components/order/registered-draft-participation'
import { parseManagedUpload, uploadManagedFile } from '../../../../lib/files/managed-upload'
import { DOCX_CANONICAL_WARNING } from '../../../../lib/order/canonical-artifact'
import {
  armRegisteredCustomerAnalysisCycle,
  consumeRegisteredCustomerAnalysisCycle,
  isRegisteredCustomerAnalysisCycleArmed,
} from '../../../../lib/order/registered-customer-analysis-cycle'
import {
  registeredCustomerAnalysisObservationState,
  type RegisteredCustomerAnalysisObservationState,
} from '../../../../lib/order/registered-customer-analysis-observation'
import { parseRegisteredCustomerAnalysisResults } from '../../../../lib/order/registered-customer-analysis-results'
import {
  formatBytes,
  canContinueToTarpaulinConfiguration,
  isTarpaulinDirectImageFile,
  parseRegisteredCustomerUploadContext,
  preflightRegisteredCustomerFile,
  tarpaulinInvalidFileMessage,
  uploadInputAccept,
  type RegisteredCustomerUploadContext,
} from '../../../../lib/order/registered-customer-upload-context'
import { requestRegisteredCustomerFileValidation } from './validation-actions'
import { removeRegisteredCustomerDraftFile } from './file-removal-actions'
import {
  checkRegisteredCustomerAnalysisServiceReadiness,
  proceedToRegisteredCustomerAnalysis,
} from './analysis-actions'

type RegisteredCustomerFileUploadProps = {
  context: RegisteredCustomerUploadContext
  cardHeader: ReactNode
  cardFooter: ReactNode
  cancelAction: ReactNode
}

type OperationState =
  | 'idle'
  | 'uploading'
  | 'registering'
  | 'validating'
  | 'recovering'
  | 'refreshing'
  | 'halted'
  | 'removing'

type ReconciliationResult =
  | {
      state: 'registered'
      fileId: string
    }
  | 'retryable'
  | 'unresolved'

const validationLabels = {
  pending: 'Validating',
  valid: 'Valid',
  invalid: 'Invalid',
} as const

const statusLabels: Partial<
  Record<OperationState, string>
> = {
  removing: 'Removing file…',
  uploading:
    'Uploading your file securely…',
  registering:
    'Adding the file to your order setup…',
  validating:
    'SwiftPress is validating your file automatically…',
  recovering:
    'Recovering an incomplete upload…',
  refreshing:
    'Refreshing your order setup…',
}

const analyzerWakeWindowMs = 90_000
const analyzerReadinessRetryMs = 4_000
const analysisObservationIntervalMs = 1_500

function wait(milliseconds: number) {
  return new Promise<void>((resolve) => {
    window.setTimeout(
      resolve,
      milliseconds,
    )
  })
}

export function RegisteredCustomerFileUpload({
  context,
  cardHeader,
  cardFooter,
  cancelAction,
}: RegisteredCustomerFileUploadProps) {
  const router = useRouter()
  const lifecycleEnabled = useRegisteredDraftLifecycle()
  const writeTrackingEnabled = useRegisteredDraftWriteTracking()
  const exclusiveWritesEnabled = useRegisteredDraftExclusiveWrites()
  const recoverySeen = useRef<string | null>(null)
  const managedAttempt = useRef<string | null>(null)

  const inputRef =
    useRef<HTMLInputElement>(null)
  const errorRef =
    useRef<HTMLDivElement>(null)
  const operationInFlightRef =
    useRef(false)
  const proceedInFlightRef =
    useRef(false)
  const validationAttemptsRef =
    useRef(new Set<string>())
  const analysisObservationInFlightRef =
    useRef(false)
  const analysisNavigationStartedRef =
    useRef(false)
  const analysisCycleArmedRef =
    useRef(false)
  const analysisCycleSubmissionIdRef =
    useRef(context.submission_id)
  const removalDialogRef = useRef<HTMLDialogElement>(null)
  const cancelUploadRequestedRef = useRef(false)
  const [cancelUploadRequested, setCancelUploadRequested] = useState(false)
  const [selectedRemovalId, setSelectedRemovalId] = useState<string | null>(null)

  const [operationState, setOperationState] =
    useState<OperationState>('idle')
  const [errorMessage, setErrorMessage] =
    useState('')
  const [statusMessage, setStatusMessage] =
    useState('')
  const [isDragging, setIsDragging] =
    useState(false)
  const [isProceeding, setIsProceeding] =
    useState(false)
  const [analysisObservationState, setAnalysisObservationState] =
    useState<RegisteredCustomerAnalysisObservationState>('idle')
  const [analysisObservationCycle, setAnalysisObservationCycle] =
    useState(0)
  const [reconciledTarpaulinImageIds, setReconciledTarpaulinImageIds] =
    useState<Set<string>>(() => new Set())

  const isBusy =
    operationState !== 'idle' &&
    operationState !== 'halted'
  const supportsAnalysis =
    context.service_code === 'book_binding' ||
    context.service_code === 'bw_print' ||
    context.service_code === 'colored_print'
  const canObserveAnalysis =
    supportsAnalysis &&
    context.files.length > 0 &&
    context.files.every(
      (file) => file.validation_status === 'valid',
    )

  const canChooseFile =
    context.can_upload_more &&
    context.pending_removals.length === 0 &&
    operationState === 'idle' &&
    !isProceeding
  const tarpaulinImageAwaitingReconciliation =
    context.files.find(
      (file) =>
        file.validation_status === 'valid' &&
        isTarpaulinDirectImageFile(context, file) &&
        !reconciledTarpaulinImageIds.has(file.id),
    )
  const canContinueToConfiguration =
    context.pending_removals.length === 0 &&
    canContinueToTarpaulinConfiguration(
      context,
      reconciledTarpaulinImageIds,
    )

  const clearInput = useCallback(() => {
    if (inputRef.current) {
      inputRef.current.value = ''
    }
  }, [])

  const showError = useCallback((message: string) => {
    setErrorMessage(message)
    setStatusMessage('')

    window.requestAnimationFrame(() => {
      errorRef.current?.focus()
    })
  }, [])

  const validateRegisteredFile =
    useCallback(
      async (fileId: string) => {
        validationAttemptsRef.current.add(
          fileId,
        )

        clearInput()
        setErrorMessage('')
        const file = context.files.find(
          (candidate) => candidate.id === fileId,
        )
        const isTarpaulinDirectImage =
          file !== undefined &&
          isTarpaulinDirectImageFile(context, file)
        const isCanonicalReconciliation =
          file?.validation_status === 'valid' &&
          isTarpaulinDirectImage
        setStatusMessage(
          isCanonicalReconciliation
            ? 'SwiftPress is reconciling the validated Tarpaulin artwork.'
            : 'SwiftPress is validating your file automatically.',
        )
        setOperationState(
          isCanonicalReconciliation ? 'recovering' : 'validating',
        )

        try {
          const result = await requestRegisteredCustomerFileValidation(
            context.submission_id,
            fileId,
          )
          if (
            result.status === 'valid' &&
            isTarpaulinDirectImage
          ) {
            setReconciledTarpaulinImageIds((current) => {
              const next = new Set(current)
              next.add(fileId)
              return next
            })
          } else if (isTarpaulinDirectImage) {
            showError(
              'SwiftPress could not reconcile the validated Tarpaulin artwork. Refresh to retry.',
            )
          }
        } finally {
          operationInFlightRef.current =
            false
          setOperationState('idle')
          router.refresh()
        }
      },
      [
        clearInput,
        context,
        router,
        showError,
      ],
    )

  async function readAuthoritativeContext() {
    const supabase = createClient()

    const { data, error } =
      await supabase.rpc(
        'get_registered_customer_upload_context',
        {
          p_submission_id:
            context.submission_id,
        },
      )

    if (error) {
      return null
    }

    return parseRegisteredCustomerUploadContext(
      data,
      context.submission_id,
    )
  }

  async function reconcileUpload(
    expectedSequence: number,
    objectName: string,
  ): Promise<ReconciliationResult> {
    setOperationState('recovering')

    const firstContext =
      await readAuthoritativeContext()

    if (!firstContext) {
      return 'unresolved'
    }

    const firstRegisteredFile =
      firstContext.files.find(
        (file) =>
          file.file_sequence ===
          expectedSequence,
      )

    if (firstRegisteredFile) {
      return {
        state: 'registered',
        fileId: firstRegisteredFile.id,
      }
    }

    // A missing registration cannot prove an admitted Storage write stopped.
    // Keep the capability's immutable identity reserved for review.
    if (lifecycleEnabled) return 'unresolved'

    const supabase = createClient()

    const { error: removalError } =
      await supabase.storage
        .from('order-files')
        .remove([objectName])

    const secondContext =
      await readAuthoritativeContext()

    if (!secondContext) {
      return 'unresolved'
    }

    const secondRegisteredFile =
      secondContext.files.find(
        (file) =>
          file.file_sequence ===
          expectedSequence,
      )

    if (secondRegisteredFile) {
      return {
        state: 'registered',
        fileId: secondRegisteredFile.id,
      }
    }

    return removalError
      ? 'unresolved'
      : 'retryable'
  }

  async function processFile(file: File) {
    if (
      !canChooseFile ||
      operationInFlightRef.current
    ) {
      return
    }

    operationInFlightRef.current = true
    cancelUploadRequestedRef.current = false
    setCancelUploadRequested(false)

    setErrorMessage('')
    setStatusMessage('')

    const preflight =
      preflightRegisteredCustomerFile(
        file,
        context,
      )

    if (!preflight.ok) {
      operationInFlightRef.current =
        false
      clearInput()
      showError(preflight.message)
      return
    }

    const objectName =
      context.next_storage_object_name
    const expectedSequence =
      context.next_file_sequence

    if (
      !objectName ||
      expectedSequence === null
    ) {
      setOperationState('halted')

      showError(
        'This order setup does not currently have another upload slot. Refresh the page before trying again.',
      )

      return
    }

    const supabase = createClient()

    setOperationState('uploading')

    if (exclusiveWritesEnabled) {
      try {
        managedAttempt.current = null
        const response = await fetch('/api/order/draft-upload', { method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ submissionId: context.submission_id, originalFileName: file.name, mimeType: preflight.mimeType, sizeBytes: file.size }) })
        const admission = response.ok ? parseManagedUpload(await response.json(), context.submission_id) : null
        if (!admission) throw new Error('Secure upload admission unavailable')
        managedAttempt.current = admission.attempt_id
        if (cancelUploadRequestedRef.current) {
          const canceled = await supabase.rpc('cancel_managed_registered_upload', { p_attempt_id: admission.attempt_id })
            .abortSignal(AbortSignal.timeout(5_000))
          if (canceled.error || canceled.data !== true) throw new Error('Cancellation pending')
          setOperationState('idle'); operationInFlightRef.current = false
          return
        }
        await uploadManagedFile(admission, file)
        if (cancelUploadRequestedRef.current) {
          const canceled = await supabase.rpc('cancel_managed_registered_upload', { p_attempt_id: admission.attempt_id })
          if (canceled.error || canceled.data !== true) throw new Error('Cancellation pending')
          setOperationState('idle'); operationInFlightRef.current = false; router.refresh()
          return
        }
        const registered = await supabase.rpc('register_managed_registered_draft_file', { p_attempt_id: admission.attempt_id })
        if (registered.error || typeof registered.data !== 'string') throw new Error('File registration unavailable')
        if (cancelUploadRequestedRef.current) {
          const removed = await removeRegisteredCustomerDraftFile(context.submission_id, registered.data)
          if (!['removed', 'already_removed'].includes(removed.status)) throw new Error('Removal pending')
          setOperationState('idle'); operationInFlightRef.current = false; router.refresh()
          return
        }
        await validateRegisteredFile(registered.data)
      } catch {
        setOperationState('halted'); operationInFlightRef.current = false
        showError('Upload status could not be confirmed. Refresh before trying again.')
      }
      return
    }
    if (writeTrackingEnabled) {
      // Persist capability before bytes. No untracked fallback or identity reuse.
      const { data: attemptId, error: admissionError } = await supabase.rpc(
        'admit_registered_draft_write', {
          p_submission_id: context.submission_id, p_object_path: objectName,
        },
      ).abortSignal(AbortSignal.timeout(5_000))
      if (admissionError || typeof attemptId !== 'string') {
        setOperationState('halted')
        showError('Secure upload admission is unavailable. Refresh before trying again.')
        return
      }
    }

    const { error: uploadError } =
      await supabase.storage
        .from('order-files')
        .upload(objectName, file, {
          contentType:
            preflight.mimeType,
          upsert: false,
        })

    if (cancelUploadRequestedRef.current) {
      const reconciled = await reconcileUpload(expectedSequence, objectName)
      if (reconciled === 'unresolved') {
        setOperationState('halted')
        showError('Removal could not be completed yet. Refresh and retry.')
        return
      }
      if (reconciled !== 'retryable') {
        const removed = await removeRegisteredCustomerDraftFile(
          context.submission_id, reconciled.fileId,
        )
        if (removed.status !== 'removed' && removed.status !== 'already_removed') {
          setOperationState('halted')
          showError('Removal could not be completed yet. Retry removal before uploading a replacement.')
          router.refresh()
          return
        }
      }
      clearInput()
      setOperationState('idle')
      operationInFlightRef.current = false
      setStatusMessage('File removed. You can upload another file.')
      router.refresh()
      return
    }

    let registrationErrorCode:
      | string
      | null = null

    if (!uploadError) {
      setOperationState('registering')

      const {
        data: registeredFileId,
        error: registrationError,
      } = await supabase.rpc(
        'register_registered_customer_staged_file',
        {
          p_object_name: objectName,
          p_original_file_name:
            preflight.originalFileName,
        },
      )

      if (
        !registrationError &&
        typeof registeredFileId ===
          'string'
      ) {
        if (cancelUploadRequestedRef.current) {
          const removed = await removeRegisteredCustomerDraftFile(
            context.submission_id, registeredFileId,
          )
          const succeeded = removed.status === 'removed' || removed.status === 'already_removed'
          setOperationState(succeeded ? 'idle' : 'halted')
          operationInFlightRef.current = false
          setStatusMessage(succeeded ? 'File removed. You can upload another file.'
            : 'Removal could not be completed yet. Retry removal before uploading a replacement.')
          router.refresh()
          return
        }
        await validateRegisteredFile(
          registeredFileId,
        )

        return
      }

      registrationErrorCode =
        registrationError?.code ?? null
    }

    const reconciliation =
      await reconcileUpload(
        expectedSequence,
        objectName,
      )

    if (
      reconciliation !== 'retryable' &&
      reconciliation !== 'unresolved'
    ) {
      await validateRegisteredFile(
        reconciliation.fileId,
      )

      return
    }

    clearInput()

    if (
      reconciliation === 'unresolved'
    ) {
      setOperationState('halted')

      showError(
        'SwiftPress could not safely reconcile this upload. Refresh the page before trying again.',
      )

      return
    }

    if (
      registrationErrorCode ===
        '55000' ||
      registrationErrorCode ===
        '42501' ||
      registrationErrorCode === 'P0002'
    ) {
      setOperationState('halted')

      showError(
        registrationErrorCode ===
          '55000'
          ? 'This order setup no longer accepts file uploads.'
          : 'This order setup is unavailable or cannot be accessed. Refresh the page before trying again.',
      )

      return
    }

    setOperationState('idle')
    operationInFlightRef.current = false

    showError(
      registrationErrorCode ===
        '22023' ||
        registrationErrorCode ===
          '23514'
        ? 'The file did not meet the current service rules. Choose another supported file and try again.'
        : 'The upload did not complete. The incomplete upload was safely removed, so you can try again.',
    )
  }

  async function removeFile(fileId: string) {
    if (operationInFlightRef.current || isProceeding) return
    operationInFlightRef.current = true
    setOperationState('removing')
    setErrorMessage('')
    removalDialogRef.current?.close()
    try {
      const result = await removeRegisteredCustomerDraftFile(context.submission_id, fileId)
      if (result.status === 'removed' || result.status === 'already_removed') {
        setStatusMessage('File removed. You can upload another file.')
        setOperationState('idle')
      } else {
        setOperationState(result.status === 'retryable' ? 'halted' : 'idle')
        showError(result.status === 'protected'
          ? 'This file can no longer be removed because the order has already moved to the next step.'
          : 'Removal could not be completed yet. Retry removal before uploading a replacement.')
      }
    } catch {
      setOperationState('halted')
      showError('Removal could not be completed yet. Retry removal before uploading a replacement.')
    } finally {
      operationInFlightRef.current = false
      setSelectedRemovalId(null)
      router.refresh()
    }
  }

  function handleInputChange(
    event: ChangeEvent<HTMLInputElement>,
  ) {
    const file =
      event.target.files?.[0]

    if (file) {
      void processFile(file)
    }
  }

  async function proceedToAnalysis() {
    if (
      proceedInFlightRef.current ||
      !supportsAnalysis
    ) {
      return
    }

    proceedInFlightRef.current = true
    setIsProceeding(true)
    setErrorMessage('')
    setStatusMessage(
      'Preparing your documents for analysis.',
    )

    let analysisAccepted = false

    try {
      const deadline =
        Date.now() +
        analyzerWakeWindowMs

      while (Date.now() < deadline) {
        const readiness =
          await checkRegisteredCustomerAnalysisServiceReadiness()

        if (
          readiness.status === 'unavailable'
        ) {
          showError(
            'SwiftPress could not reach the analysis service right now. Please try again later.',
          )

          return
        }

        if (
          readiness.status === 'ready'
        ) {
          setStatusMessage(
            'Analysis service is ready. Starting document analysis…',
          )

          const result =
            await proceedToRegisteredCustomerAnalysis(
              context.submission_id,
            )

          if (
            result.status === 'ready'
          ) {
            analysisAccepted = true
            analysisCycleArmedRef.current = true
            armRegisteredCustomerAnalysisCycle(
              context.submission_id,
            )
            setStatusMessage('')
            setAnalysisObservationState('queued')
            setAnalysisObservationCycle(
              (cycle) => cycle + 1,
            )
            return
          }

          showError(
            result.status === 'blocked'
              ? 'All current files must finish validation successfully before analysis can begin.'
              : 'SwiftPress could not start analysis right now. Please try again later.',
          )

          return
        }

        setStatusMessage(
          'Starting the analysis service. This may take a little while on the first request…',
        )

        const remainingMilliseconds =
          deadline - Date.now()

        if (
          remainingMilliseconds <= 0
        ) {
          break
        }

        await wait(
          Math.min(
            analyzerReadinessRetryMs,
            remainingMilliseconds,
          ),
        )
      }

      showError(
        'The analysis service is taking longer than expected to start. Please try again in a moment.',
      )
    } catch {
      showError(
        'SwiftPress could not start analysis right now. Please try again later.',
      )
    } finally {
      if (!analysisAccepted) {
        proceedInFlightRef.current =
          false
        setIsProceeding(false)
      }
    }
  }

  function handleDragOver(
    event: DragEvent<HTMLDivElement>,
  ) {
    event.preventDefault()

    if (canChooseFile) {
      event.dataTransfer.dropEffect =
        'copy'
      setIsDragging(true)
    }
  }

  function handleDragLeave(
    event: DragEvent<HTMLDivElement>,
  ) {
    if (
      !event.currentTarget.contains(
        event.relatedTarget as
          | Node
          | null,
      )
    ) {
      setIsDragging(false)
    }
  }

  function handleDrop(
    event: DragEvent<HTMLDivElement>,
  ) {
    event.preventDefault()
    setIsDragging(false)

    if (!canChooseFile) {
      return
    }

    const files =
      event.dataTransfer.files

    if (files.length !== 1) {
      showError(
        'Choose one file at a time.',
      )
      return
    }

    void processFile(files[0])
  }

  useEffect(() => {
    const key = `${context.submission_id}:${context.next_file_sequence}`
    if (!exclusiveWritesEnabled || !context.can_upload_more || context.files.some((file) => file.validation_status === 'pending') ||
      operationInFlightRef.current || recoverySeen.current === key) return
    recoverySeen.current = key
    operationInFlightRef.current = true
    void (async () => {
      try {
        const result = await createClient().rpc('recover_managed_registered_draft_upload', { p_submission_id: context.submission_id })
          .abortSignal(AbortSignal.timeout(5_000))
        if (!result.error && typeof result.data === 'string') router.refresh()
      } catch { /* Keep unacknowledged attempts; recovery never deletes. */ }
      finally { operationInFlightRef.current = false }
    })()
  }, [context.submission_id, context.next_file_sequence, context.can_upload_more, context.files, exclusiveWritesEnabled, router])

  useEffect(() => {
    if (operationInFlightRef.current) {
      return
    }

    const pendingFile =
      context.files.find(
        (file) =>
          file.validation_status ===
            'pending' &&
          !validationAttemptsRef.current.has(
            file.id,
          ),
      )

    const fileToValidate =
      pendingFile ??
      (tarpaulinImageAwaitingReconciliation &&
      !validationAttemptsRef.current.has(
        tarpaulinImageAwaitingReconciliation.id,
      )
        ? tarpaulinImageAwaitingReconciliation
        : undefined)

    if (!fileToValidate) {
      return
    }

    operationInFlightRef.current = true

    void validateRegisteredFile(
      fileToValidate.id,
    )
  }, [
    context.files,
    tarpaulinImageAwaitingReconciliation,
    validateRegisteredFile,
  ])

  useEffect(() => {
    if (!canObserveAnalysis) {
      return
    }

    let isMounted = true
    let observationTimer: number | null = null

    if (
      analysisCycleSubmissionIdRef.current !==
      context.submission_id
    ) {
      analysisCycleSubmissionIdRef.current =
        context.submission_id
      analysisCycleArmedRef.current = false
      analysisNavigationStartedRef.current = false
      proceedInFlightRef.current = false
    }

    analysisCycleArmedRef.current =
      analysisCycleArmedRef.current ||
      isRegisteredCustomerAnalysisCycleArmed(
        context.submission_id,
      )

    function scheduleNextObservation() {
      if (!isMounted) return
      observationTimer = window.setTimeout(
        () => void observeAnalysis(),
        analysisObservationIntervalMs,
      )
    }

    async function observeAnalysis() {
      if (
        !isMounted ||
        analysisNavigationStartedRef.current
      ) {
        return
      }

      if (analysisObservationInFlightRef.current) {
        scheduleNextObservation()
        return
      }

      analysisObservationInFlightRef.current = true

      try {
        const supabase = createClient()
        const { data, error } = await supabase.rpc(
          'get_registered_customer_file_analysis_results',
          {
            p_submission_id: context.submission_id,
          },
        )

        if (!isMounted) return

        const results = error
          ? null
          : parseRegisteredCustomerAnalysisResults(data)

        if (
          !results ||
          results.submission_id !== context.submission_id
        ) {
          scheduleNextObservation()
          return
        }

        const nextState =
          registeredCustomerAnalysisObservationState(results)

        if (nextState === 'idle') {
          analysisCycleArmedRef.current = false
          consumeRegisteredCustomerAnalysisCycle(
            context.submission_id,
          )
          proceedInFlightRef.current = false
          setIsProceeding(false)
          return
        }

        if (
          nextState === 'queued' ||
          nextState === 'processing'
        ) {
          analysisCycleArmedRef.current = true
          armRegisteredCustomerAnalysisCycle(
            context.submission_id,
          )
        }

        setStatusMessage('')
        setAnalysisObservationState(nextState)

        if (nextState === 'completed') {
          const shouldRedirect =
            analysisCycleArmedRef.current ||
            isRegisteredCustomerAnalysisCycleArmed(
              context.submission_id,
            )

          if (!shouldRedirect) {
            proceedInFlightRef.current = false
            setIsProceeding(false)
            return
          }

          analysisCycleArmedRef.current = false
          consumeRegisteredCustomerAnalysisCycle(
            context.submission_id,
          )
          analysisNavigationStartedRef.current = true
          router.replace(
            `/order/draft/${context.submission_id}/analysis`,
          )
          return
        }

        if (nextState === 'failed') {
          analysisCycleArmedRef.current = false
          consumeRegisteredCustomerAnalysisCycle(
            context.submission_id,
          )
          proceedInFlightRef.current = false
          setIsProceeding(false)
          showError(
            'Analysis could not be completed for one or more documents. Please contact SwiftPress for assistance with your order setup.',
          )
          return
        }

        setIsProceeding(true)
        scheduleNextObservation()
      } catch {
        if (isMounted) {
          scheduleNextObservation()
        }
      } finally {
        analysisObservationInFlightRef.current = false
      }
    }

    void observeAnalysis()

    return () => {
      isMounted = false
      if (observationTimer !== null) {
        window.clearTimeout(observationTimer)
      }
    }
  }, [
    analysisObservationCycle,
    canObserveAnalysis,
    context.submission_id,
    router,
    showError,
  ])

  return (
    <>
      <div className="mt-6 rounded-lg border border-slate-200 bg-white p-4 shadow-sm sm:p-6">
        {cardHeader}

        <div className="mt-5">
      <section
        aria-labelledby="file-upload-heading"
      >
        <div className="flex flex-col gap-2 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <h2
              id="file-upload-heading"
              className="text-xl font-bold text-[#19285f]"
            >
              Add files
            </h2>
          </div>

          <p className="text-sm font-semibold text-slate-700">
            {context.file_count} of{' '}
            {context.maximum_files}{' '}
            file
            {context.maximum_files === 1
              ? ''
              : 's'}
          </p>
        </div>

        {context.pending_removals.length > 0 ? <p role="status" className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">Finish removing the file before continuing. You can retry removal below.</p> : null}
        {context.can_upload_more && context.pending_removals.length === 0 ? (
          <div
            onDragOver={handleDragOver}
            onDragLeave={
              handleDragLeave
            }
            onDrop={handleDrop}
            aria-busy={
              isBusy || isProceeding
            }
            className="mt-4"
          >
            <input
              ref={inputRef}
              id="registered-customer-file"
              type="file"
              accept={uploadInputAccept(
                context,
              )}
              disabled={!canChooseFile}
              onChange={
                handleInputChange
              }
              className="peer sr-only"
            />

            <label
              htmlFor="registered-customer-file"
              className={`flex min-h-28 items-center gap-4 rounded-lg border-2 border-dashed px-5 py-5 outline-none transition sm:px-6 ${
                isDragging
                  ? 'border-[#315fdc] bg-[#e3e9ff]'
                  : 'border-[#b9c4e7] bg-[#edf0ff]'
              } ${canChooseFile ? 'cursor-pointer hover:border-[#315fdc] hover:bg-[#e8edff]' : 'cursor-not-allowed opacity-60'} peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc] peer-focus-visible:ring-offset-2`}
            >
              <span
                aria-hidden="true"
                className="flex size-12 shrink-0 items-center justify-center rounded-lg bg-[#c5d2ff] text-[#315fdc]"
              >
                <svg
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="2"
                  className="size-6"
                >
                  <path d="M12 16V4m0 0L7 9m5-5 5 5" />
                  <path d="M5 14v4a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-4" />
                </svg>
              </span>

              <span className="min-w-0 text-left">
                <span className="block text-base font-semibold text-[#19285f]">
                  Choose files or drag them here
                </span>
                <span className="mt-1 block text-sm leading-5 text-slate-600">
                  {context.allowed_extensions
                    .map((extension) => extension.toUpperCase())
                    .join(' or ')}{' '}
                  · Up to <strong>50 MB</strong> each
                </span>
              </span>
            </label>
          </div>
        ) : (
          <div className="mt-4 rounded-lg border border-teal-200 bg-teal-50 p-4">
            <p className="font-semibold text-teal-950">
              File limit reached
            </p>

            <p className="mt-1 text-sm leading-6 text-slate-700">
              This order setup has no
              additional upload slot
              available.
            </p>
          </div>
        )}

        <div
          aria-live="polite"
          aria-atomic="true"
        >
          {(operationState === 'uploading' || operationState === 'registering') ? (
            <button type="button" onClick={() => {
              cancelUploadRequestedRef.current = true
              if (managedAttempt.current) {
                const attemptId = managedAttempt.current
                void (async () => { try {
                  await createClient().rpc('cancel_managed_registered_upload', { p_attempt_id: attemptId }).abortSignal(AbortSignal.timeout(5_000))
                } catch { /* Recheck cancellation after the in-flight request. */ } })()
              }
              setCancelUploadRequested(true)
              setStatusMessage('Canceling upload…')
            }} disabled={cancelUploadRequested}
              className="mt-4 min-h-11 rounded-lg border border-slate-300 px-4 py-2 text-sm font-semibold text-[#19285f] outline-none focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">
              Cancel upload
            </button>
          ) : null}
          {analysisObservationState === 'queued' ||
          analysisObservationState === 'processing' ? (
            <div
              role="status"
              aria-busy="true"
              className="mt-6 flex flex-col items-center justify-center text-center"
            >
              <span
                aria-hidden="true"
                className="size-8 animate-spin rounded-full border-4 border-slate-200 border-t-[#4774f6]"
              />
              <p className="mt-3 text-sm font-medium text-slate-700">
                {analysisObservationState === 'queued'
                  ? 'Analysis is starting…'
                  : 'Analysis is in progress…'}
              </p>
            </div>
          ) : statusMessage ||
          statusLabels[
            operationState
          ] ? (
            <p
              role="status"
              className="mt-4 rounded-lg border border-blue-200 bg-blue-50 p-4 text-sm font-medium text-blue-950"
            >
              {statusMessage ||
                statusLabels[
                  operationState
                ]}
            </p>
          ) : null}
        </div>

        {errorMessage ? (
          <div
            ref={errorRef}
            role="alert"
            tabIndex={-1}
            className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-sm font-medium text-red-900 outline-none focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2"
          >
            {errorMessage}
          </div>
        ) : null}
      </section>

      <section
        aria-labelledby="current-files-heading"
        className="mt-6 border-t border-slate-200 pt-5"
      >
        <div className="flex flex-col gap-2 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <h2
              id="current-files-heading"
              className="text-xl font-bold text-[#19285f]"
            >
              Current files
            </h2>

            <p className="mt-1 text-sm leading-6 text-slate-600">
              Files are validated automatically.
            </p>
          </div>
        </div>

        {context.files.length > 0 ? (
          <ol className="mt-4 space-y-3">
            {context.files.map(
              (file) => (
                <li
                  key={file.id}
                  className="flex flex-col gap-3 rounded-lg border border-slate-200 bg-slate-50 p-4 sm:flex-row sm:items-center sm:justify-between"
                >
                  <div className="min-w-0">
                    <p className="break-words font-semibold text-slate-950">
                      {
                        file.original_file_name
                      }
                    </p>

                    <p className="mt-1 text-sm text-slate-600">
                      File{' '}
                      {
                        file.file_sequence
                      }{' '}
                      ·{' '}
                      {formatBytes(
                        file.size_bytes,
                      )}{' '}
                      ·{' '}
                      {file.extension.toUpperCase()}
                    </p>
                    {file.extension === 'docx' && file.validation_status === 'valid' ? (
                      <p className="mt-2 max-w-2xl text-sm text-amber-950">{DOCX_CANONICAL_WARNING}</p>
                    ) : null}
                    {context.service_code === 'tarpaulin_printing' && file.validation_status === 'invalid' ? (
                      <p className="mt-2 max-w-2xl text-sm text-red-800">{tarpaulinInvalidFileMessage(file.validation_message)}</p>
                    ) : null}
                  </div>

                  <div className="flex flex-wrap items-center gap-3">
                  <span
                    className={`w-fit shrink-0 rounded-full px-3 py-1 text-sm font-semibold ${
                      file.validation_status ===
                      'valid'
                        ? 'bg-emerald-100 text-emerald-900'
                        : file.validation_status ===
                            'invalid'
                          ? 'bg-red-100 text-red-900'
                          : 'bg-amber-100 text-amber-950'
                    }`}
                  >
                    {
                      validationLabels[
                        file
                          .validation_status
                      ]
                    }
                  </span>
                  <button type="button" disabled={isBusy || isProceeding}
                    onClick={() => {
                      setSelectedRemovalId(file.id)
                      removalDialogRef.current?.showModal()
                    }}
                    className="min-h-11 rounded-lg px-4 text-sm font-semibold text-red-700 outline-none focus-visible:ring-2 focus-visible:ring-red-600 disabled:opacity-50">
                    Remove
                  </button>
                  </div>
                </li>
              ),
            )}
          </ol>
        ) : (
          <div className="mt-4 rounded-lg border border-slate-200 bg-slate-50 px-4 py-3 text-sm leading-6 text-slate-600">
            No files added yet.
          </div>
        )}
        {context.pending_removals.length > 0 ? (
          <ul className="mt-4 space-y-3" aria-label="Pending removals">
            {context.pending_removals.map((file) => (
              <li key={file.id} className="flex flex-col gap-3 rounded-lg border border-amber-200 bg-amber-50 p-4 sm:flex-row sm:items-center sm:justify-between">
                <span className="min-w-0 break-words text-sm font-semibold text-amber-950">{file.original_file_name} · Removal pending</span>
                <button type="button" disabled={isBusy || isProceeding}
                  onClick={() => void removeFile(file.id)}
                  className="min-h-11 rounded-lg px-4 text-sm font-semibold text-[#315fdc] outline-none focus-visible:ring-2 focus-visible:ring-blue-600 disabled:opacity-50">
                  Retry removal
                </button>
              </li>
            ))}
          </ul>
        ) : null}
      </section>

      <dialog ref={removalDialogRef} aria-labelledby="remove-file-title"
        aria-describedby="remove-file-description" onClose={() => setSelectedRemovalId(null)}
        className="m-auto w-[min(92vw,28rem)] rounded-2xl border border-slate-200 p-6 shadow-2xl backdrop:bg-slate-950/50">
        <h2 id="remove-file-title" className="text-xl font-bold text-[#19285f]">Remove this file?</h2>
        <p id="remove-file-description" className="mt-3 text-sm text-slate-700">The file will be removed from this order. You can upload another file afterward.</p>
        <div className="mt-6 flex flex-wrap justify-end gap-3">
          <button type="button" onClick={() => removalDialogRef.current?.close()}
            className="min-h-11 rounded-lg border border-slate-300 px-4 font-semibold focus-visible:ring-2 focus-visible:ring-blue-600">Keep file</button>
          <button type="button" disabled={!selectedRemovalId} onClick={() => selectedRemovalId && void removeFile(selectedRemovalId)}
            className="min-h-11 rounded-lg bg-red-700 px-4 font-semibold text-white focus-visible:ring-2 focus-visible:ring-red-600 disabled:opacity-50">Remove file</button>
        </div>
      </dialog>

        </div>

      </div>

      {context.pending_removals.length === 0 ? cardFooter : null}

      <div className="mx-auto mt-4 flex w-full max-w-xl flex-col gap-3">
      {context.service_code === 'tarpaulin_printing' ? <button type="button"
        disabled={isBusy || !canContinueToConfiguration}
        onClick={() => router.push(`/order/draft/${context.submission_id}/configuration`)}
        className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 font-semibold text-white disabled:opacity-50">
        Continue to Configuration
      </button> : null}
      {context.service_code === 'book_binding' || context.service_code === 'bw_print' || context.service_code === 'colored_print' ? (
        <button
          type="button"
          onClick={() =>
            void proceedToAnalysis()
          }
          disabled={
            isBusy ||
            isProceeding ||
            context.pending_removals.length > 0 ||
            analysisObservationState === 'failed' ||
            context.files.length === 0 ||
            context.files.some(
              (file) =>
                file.validation_status !==
                'valid',
            )
          }
          aria-busy={isProceeding}
          className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 text-sm font-semibold text-white outline-none transition hover:bg-[#315fdc] focus-visible:ring-2 focus-visible:ring-[#315fdc] focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-60"
        >
          {isProceeding
            ? analysisObservationState === 'processing'
              ? 'Analysis in progress…'
              : 'Starting analysis…'
            : analysisObservationState === 'failed'
              ? 'Analysis could not be completed'
              : 'Proceed to Analysis'}
        </button>
      ) : null}
        {cancelAction}
      </div>
    </>
  )
}
