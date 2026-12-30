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
import { claimUnifiedAnalysis, unifiedAnalysisAttemptKey, unifiedFileSetKey, isUnifiedDocumentService } from '../../../../lib/order/unified-order-state'
import { useAnalysisDispatchRecovery } from '../../../../lib/order/use-analysis-dispatch-recovery'
import { useRouter } from '@/web/nav'
import { notifyPhotoFileChange } from '../../../../lib/order/photo-file-events'
import { OrderProcessingStatus } from '../../../../components/order/order-processing-status'

import { createClient } from '../../../../lib/supabase/client'
import { readWithRecovery } from '../../../../lib/backend/read-recovery'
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
import { observeRegisteredCustomerAnalysis, parseRegisteredCustomerAnalysisStatus } from '../../../../lib/order/registered-customer-analysis-status'
import {
  formatBytes,
  canContinueToTarpaulinConfiguration,
  isTarpaulinDirectImageFile,
  parseRegisteredCustomerUploadContext,
  preflightRegisteredCustomerFile,
  tarpaulinInvalidFileMessage,
  documentInvalidFileMessage,
  uploadInputAccept,
  type RegisteredCustomerUploadContext,
} from '../../../../lib/order/registered-customer-upload-context'
import { requestRegisteredCustomerFileValidation } from './validation-actions'
import { removeRegisteredCustomerDraftFile } from './file-removal-actions'
import {
  checkRegisteredCustomerAnalysisServiceReadiness,
  proceedToRegisteredCustomerAnalysis,
  recoverRegisteredCustomerAnalysis,
} from './analysis-actions'

import { completeDocumentDisplay } from '../../../../lib/order/complete-document-display'
import type { DocumentCostDisplay } from '../../../../lib/order/document-cost-display'

type RegisteredCustomerFileUploadProps = {
  onRemoval?: (id: string | null) => void
  beginPricing?: () => (quote?: DocumentCostDisplay) => void
  customerId: string
  context: RegisteredCustomerUploadContext
  unified?: boolean
  initialAnalysisState?: RegisteredCustomerAnalysisObservationState
  initialCompletionConfirmed?: boolean
  analysisFiles?: Array<{ file_id: string; analysis: null | { status: string } }>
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
    'Checking your file…',
  recovering:
    'Recovering an incomplete upload…',
  refreshing:
    'Refreshing your order setup…',
}

const analyzerWakeWindowMs = 90_000
const analyzerReadinessRetryMs = 4_000

function wait(milliseconds: number) {
  return new Promise<void>((resolve) => {
    window.setTimeout(
      resolve,
      milliseconds,
    )
  })
}

export function RegisteredCustomerFileUpload({
  customerId,
  context: renderedContext,
  beginPricing,
  onRemoval,
  unified = false,
  initialAnalysisState = 'idle',
  initialCompletionConfirmed = false,
  analysisFiles = [],
  cardHeader,
  cardFooter,
  cancelAction,
}: RegisteredCustomerFileUploadProps) {
  const router = useRouter()
  const pricingCallback = useRef(beginPricing)
  useEffect(() => { pricingCallback.current = beginPricing }, [beginPricing])
  const [pricingFiles, setPricingFiles] = useState<string | null>(null)
  // Bridge the empty draft only until the keyed page refresh arrives. Use
  // the server-verified file set so the normal status observer can start now.
  const [handoff, setHandoff] = useState<{
    owner: string; previous: RegisteredCustomerUploadContext; draft: RegisteredCustomerUploadContext
  } | null>(null)
  const context = handoff && handoff.previous === renderedContext && handoff.owner === customerId && !renderedContext.files.length &&
    !renderedContext.pending_removals.length && handoff.draft.submission_id === renderedContext.submission_id &&
    handoff.draft.branch_id === renderedContext.branch_id && handoff.draft.service_code === renderedContext.service_code
    ? handoff.draft : renderedContext
  const autoAnalysisAttempt = useRef('')
  const analysisScope = useRef({ active: true })
  const latestAnalysisState = useRef(initialAnalysisState)
  const analysisFailureMessage = useRef('')
  const analysisFileSet = unifiedFileSetKey(context.files)
  useEffect(() => {
    const scope = { active: true }
    analysisScope.current = scope
    return () => { scope.active = false }
  }, [customerId, context.submission_id, analysisFileSet])
  const startDocumentAnalysisAfterValidationRef = useRef<((files?: Array<{ id: string }>) => Promise<void>) | null>(null)
  useRegisteredDraftLifecycle()
  const writeTrackingEnabled = useRegisteredDraftWriteTracking()
  const exclusiveWritesEnabled = useRegisteredDraftExclusiveWrites()
  const recoverySeen = useRef<string | null>(null)
  const managedAttempt = useRef<string | null>(null)
  const uploadRecoveryKey = exclusiveWritesEnabled && context.can_upload_more && !context.files.some(file => file.validation_status === 'pending')
    ? `${context.submission_id}:${context.next_file_sequence}` : null
  const [settledUploadRecovery, setSettledUploadRecovery] = useState<string | null>(null)
  const [failedUploadRecovery, setFailedUploadRecovery] = useState<string | null>(null)
  const uploadRecoveryPending = uploadRecoveryKey !== null && settledUploadRecovery !== uploadRecoveryKey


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
  const analysisObservedFileSetRef = useRef(unifiedFileSetKey(context.files))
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
  // The page has already checked this draft's exact files and configuration.
  // Preserve the message across the keyed remount while the live check runs.
  const completionMessage = 'All current files have completed validation and analysis.'
  const [statusMessage, setStatusMessage] = useState(initialCompletionConfirmed ? completionMessage : '')
  // Photo only: show selected file while upload/validation is still in-flight;
  // do not pretend the file is already registered or valid.
  const [incoming, setIncoming] = useState<{ name: string; size: number; id?: string } | null>(null)
  const [removedId, setRemovedId] = useState<string | null>(null)
  // A confirmed deletion must not reappear while the old page is still mounted.
  const visibleFiles = context.files.filter(file => file.id !== removedId)
  const waitingForRemoval = removedId !== null && visibleFiles.length !== context.files.length
  const pendingFile = incoming && !context.files.some(file => file.id === incoming.id) &&
    (incoming.id || ['uploading', 'registering', 'validating'].includes(operationState)) ? incoming : null
  useEffect(() => {
    if (operationState === 'idle' && !waitingForRemoval) onRemoval?.(null)
    if (incoming && context.files.some(file => file.id === incoming.id)) setIncoming(null)
  }, [context.files, incoming, operationState, waitingForRemoval, onRemoval])
  useEffect(() => () => onRemoval?.(null), [onRemoval])
  const [isDragging, setIsDragging] =
    useState(false)
  const [isProceeding, setIsProceeding] =
    useState(false)
  const [analysisObservationState, setAnalysisObservationState] =
    useState<RegisteredCustomerAnalysisObservationState>(initialAnalysisState)
  const [analysisObservationCycle, setAnalysisObservationCycle] =
    useState(0)
  const reconciliationKey = `${context.submission_id}:${unifiedFileSetKey(context.files)}`
  const reconciliationAttemptKey = unifiedAnalysisAttemptKey('registered', context.submission_id, context.service_code, unifiedFileSetKey(context.files), customerId)
  const [pendingReconciliationKey, setPendingReconciliationKey] = useState<string | null>(null)
  const reconciliationPending = pendingReconciliationKey === reconciliationKey
  const setReconciliationPending = useCallback((pending: boolean) => {
    setPendingReconciliationKey(current => pending ? reconciliationKey : current === reconciliationKey ? null : current)
    try {
      if (pending) window.sessionStorage.setItem(reconciliationAttemptKey, 'reconciliation-pending')
      else if (window.sessionStorage.getItem(reconciliationAttemptKey) === 'reconciliation-pending') {
        window.sessionStorage.setItem(reconciliationAttemptKey, 'pending')
      }
    } catch {}
  }, [reconciliationKey, reconciliationAttemptKey])
  useEffect(() => {
    let disposed = false
    try {
      const legacyKey = unifiedAnalysisAttemptKey('registered', context.submission_id, context.service_code, analysisFileSet)
      if (customerId && context.service_code === 'colored_print' &&
          window.sessionStorage.getItem(reconciliationAttemptKey) === null &&
          window.sessionStorage.getItem(legacyKey) === 'reconciliation-pending') {
        // This draft was owner-checked by the server. Preserve only its unresolved
        // semantic reconciliation, never a legacy automatic-admission marker.
        window.sessionStorage.setItem(reconciliationAttemptKey, 'reconciliation-pending')
        window.sessionStorage.removeItem(legacyKey)
      }
      if (context.service_code === 'colored_print' && window.sessionStorage.getItem(reconciliationAttemptKey) === 'reconciliation-pending') {
        queueMicrotask(() => { if (!disposed) setPendingReconciliationKey(reconciliationKey) })
      }
    } catch {}
    return () => { disposed = true }
  }, [customerId, context.submission_id, context.service_code, analysisFileSet, reconciliationKey, reconciliationAttemptKey])
  const recoverScopedAnalysis = useCallback((submissionId: string, queuedOnly?: boolean, reconcileCompleted?: boolean) =>
    recoverRegisteredCustomerAnalysis(submissionId, queuedOnly, reconcileCompleted, customerId), [customerId])
  const recoveryExhausted = useAnalysisDispatchRecovery(context.submission_id,
    (analysisObservationState === 'queued' || analysisObservationState === 'processing' ||
      (unified && analysisObservationState === 'idle' &&
        ['bw_print', 'colored_print', 'book_binding'].includes(context.service_code) &&
        context.files.length > 0 && context.files.every(file => file.validation_status === 'valid'))) &&
      context.pending_removals.length === 0,
    analysisObservationCycle, recoverScopedAnalysis, () => router.refresh(), unifiedFileSetKey(context.files),
    isUnifiedDocumentService(context.service_code) && context.files.length > 0 && context.pending_removals.length === 0,
    { pending: reconciliationPending, onResult: setReconciliationPending })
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

  const photoLifecycle = context.photo_lifecycle_version === 1
  const removalBlocks = !photoLifecycle && context.pending_removals.length > 0
  const canChooseFile =
    context.can_upload_more && !waitingForRemoval && !pendingFile &&
    !uploadRecoveryPending && (uploadRecoveryKey === null || failedUploadRecovery !== uploadRecoveryKey) &&
    !removalBlocks &&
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
    !removalBlocks &&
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
      async (fileId: string, newlyRegistered = false) => {
        if (!context.files.some(file => file.id === fileId)) {
          setIncoming(previous => previous ? { ...previous, id: fileId } : null)
        }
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
            : 'Checking your file…',
        )
        setOperationState(
          isCanonicalReconciliation ? 'recovering' : 'validating',
        )

        let documentValidated = false
        let validatedFiles: Array<{ id: string }> | undefined
        let validatedNewArtwork = false
        let validationUnavailable = false
        let observingAdmittedColorFile = false
        const reportUnavailable = () => {
          validationUnavailable = true
          showError(context.service_code === 'tarpaulin_printing'
            ? 'Artwork validation could not be confirmed. Refresh this order before uploading again.'
            : 'Your file is saved. Validation could not be confirmed. Check upload status to retry.')
        }
        try {
          const firstDocument = newlyRegistered && unified && !context.files.length &&
            isUnifiedDocumentService(context.service_code)
          const result = await requestRegisteredCustomerFileValidation(
            context.submission_id,
            fileId,
            firstDocument ? customerId : undefined,
          )
          validatedNewArtwork = unified && context.service_code === 'tarpaulin_printing' && context.files.length === 0 && result.status === 'valid'
          if (result.status === 'unavailable' || result.status === 'pending') {
            reportUnavailable()
            return
          }
          if (firstDocument && result.analysisAdmitted && result.status === 'valid') {
            const admitted = parseRegisteredCustomerUploadContext(result.admittedContext, context.submission_id)
            if (admitted && admitted.files.length === 1 && admitted.files[0].id === fileId &&
                admitted.files[0].validation_status === 'valid' && !admitted.pending_removals.length) {
              setHandoff({ owner: customerId, previous: context, draft: admitted })
              observingAdmittedColorFile = context.service_code === 'colored_print'
            }
            const key = unifiedAnalysisAttemptKey('registered', context.submission_id,
              context.service_code, unifiedFileSetKey([{ id: fileId }]), customerId)
            autoAnalysisAttempt.current = key
            try {
              claimUnifiedAnalysis(window.sessionStorage, key)
            } catch {
              // Storage is optional once the server has confirmed admission.
            }
            analysisCycleArmedRef.current = true
            armRegisteredCustomerAnalysisCycle(context.submission_id)
            return
          }
          documentValidated = unified && isUnifiedDocumentService(context.service_code) && result.status === 'valid'
          validatedFiles = result.validatedFiles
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
        } catch {
          reportUnavailable()
        } finally {
          operationInFlightRef.current =
            false
          setOperationState(validationUnavailable ? 'halted' : 'idle')
          setStatusMessage('')
          // Read the fresh validated document file set and queue analysis before
          // the refresh can unmount this upload component.
          if (documentValidated) {
            try { await startDocumentAnalysisAfterValidationRef.current?.(validatedFiles) } catch {
              setStatusMessage('Automatic analysis is unavailable. Select Retry analysis to continue.')
            }
          }
          // Photo validation returns from a Server Action. Let the unified
          // coordinator leave that continuation before refreshing its authority.
          if (photoLifecycle && unified) {
            notifyPhotoFileChange({ submissionId: context.submission_id, phase: 'changed' })
          } else if (validationUnavailable) {
            // Keep uncertainty visible and do not resend validation or hide it
            // behind a second automatic router transition.
          } else if (observingAdmittedColorFile) {
            // The confirmed local snapshot can show the file and observe the
            // queue immediately. Completion will refresh the protected draft.
          } else if (validatedNewArtwork) {
            // First artwork validation replaces the empty upload/coordinator tree.
            // Re-enter the same protected draft after leaving that transition;
            // printing preferences have not yet been offered for this empty draft.
            window.location.replace(`/order/draft/${context.submission_id}`)
          } else {
            router.refresh()
          }
        }
      },
      [
        clearInput,
        context,
        customerId,
        photoLifecycle,
        router,
        showError,
        unified,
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
    // Preserve the capability identity for independent trusted cleanup in every mode.
    return 'unresolved'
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
    setIncoming({ name: file.name, size: file.size })
    setOperationState('uploading')

    if (exclusiveWritesEnabled) {
      try {
        managedAttempt.current = null
        const response = await fetch('/api/order/draft-upload', { method: 'POST', headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ submissionId: context.submission_id, originalFileName: file.name, mimeType: preflight.mimeType, sizeBytes: file.size }), signal: AbortSignal.timeout(15_000) })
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
        await validateRegisteredFile(registered.data, true)
      } catch {
        setOperationState('halted'); operationInFlightRef.current = false
        showError('Upload status could not be confirmed. Refresh before trying again.')
      }
      return
    }
    if (writeTrackingEnabled || photoLifecycle) {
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
      const reconciled = await reconcileUpload(expectedSequence)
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
          true,
        )

        return
      }

      registrationErrorCode =
        registrationError?.code ?? null
    }

    const reconciliation =
      await reconcileUpload(
        expectedSequence,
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
    if (photoLifecycle) notifyPhotoFileChange({ submissionId: context.submission_id, phase: 'pending' })
    setOperationState('removing')
    setStatusMessage('')
    onRemoval?.(fileId)
    setErrorMessage('')
    removalDialogRef.current?.close()
    try {
      const result = await removeRegisteredCustomerDraftFile(context.submission_id, fileId)
      if (result.status === 'removed' || result.status === 'already_removed') {
        setRemovedId(fileId)
        setHandoff(null)
        setIncoming(null)
        setStatusMessage('File removed.')
        const remaining = context.files.filter(file => file.id !== fileId)
        // Removal invalidates the persisted quote even when all remaining
        // analyses are complete. Price that exact set before reading the page.
        if (initialCompletionConfirmed && remaining.length && remaining.length < context.files.length &&
            pricingCallback.current && isUnifiedDocumentService(context.service_code)) {
          const scope = analysisScope.current
          const publish = pricingCallback.current()
          const quote = await completeDocumentDisplay(customerId, context.submission_id, context.service_code,
            context.branch_id, unifiedFileSetKey(remaining)).catch(() => undefined)
          if (scope.active && scope === analysisScope.current && quote) publish(quote)
        }
        setOperationState('idle')
      } else {
        onRemoval?.(null)
        setOperationState(result.status === 'retryable' ? 'halted' : 'idle')
        showError(result.status === 'protected'
          ? 'This file can no longer be removed because the order has already moved to the next step.'
          : 'Removal could not be completed yet. Retry removal before uploading a replacement.')
      }
    } catch {
      onRemoval?.(null)
      setOperationState('halted')
      showError('Removal could not be completed yet. Retry removal before uploading a replacement.')
    } finally {
      operationInFlightRef.current = false
      if (photoLifecycle) notifyPhotoFileChange({ submissionId: context.submission_id, phase: 'changed' })
      setSelectedRemovalId(null)
      // The unified Photo coordinator serializes the changed event's refresh.
      if (!photoLifecycle || !unified) {
        if (onRemoval && router.refreshPage) void router.refreshPage()
        else router.refresh()
      }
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

  const proceedToAnalysis = useCallback(async () => {
    if (
      proceedInFlightRef.current ||
      !supportsAnalysis
    ) {
      return
    }

    const scope = analysisScope.current
    const isCurrent = () => scope.active && analysisScope.current === scope
    const isCompleted = () => latestAnalysisState.current === 'completed'
    const fail = (message: string) => { analysisFailureMessage.current = message; showError(message) }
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

      while (isCurrent() && Date.now() < deadline) {
        const readiness =
          await checkRegisteredCustomerAnalysisServiceReadiness(customerId)
        if (!isCurrent()) return
        if (isCompleted() && !reconciliationPending) { setIsProceeding(false); return }

        if (
          readiness.status === 'unavailable'
        ) {
          fail(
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

          // Keep an uncertain Colored reconciliation alive even if a sibling
          // finishes independently before this action's response is observed.
          if (context.service_code === 'colored_print') setReconciliationPending(true)
          const result =
            await proceedToRegisteredCustomerAnalysis(
              context.submission_id, customerId,
            )
          if (!isCurrent()) return
          if (result.status !== 'unavailable') setReconciliationPending(false)
          if (isCompleted() && !result.reconciliationPending) {
            setIsProceeding(false)
            setAnalysisObservationCycle(cycle => cycle + 1)
            return
          }

          if (
            result.status === 'ready'
          ) {
            analysisAccepted = true
            analysisCycleArmedRef.current = true
            armRegisteredCustomerAnalysisCycle(
              context.submission_id,
            )
            setStatusMessage('')
            setAnalysisObservationCycle(
              (cycle) => cycle + 1,
            )
            return
          }

          fail(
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

      if (!isCurrent()) return
      fail(
        'The analysis service is taking longer than expected to start. Please try again in a moment.',
      )
    } catch {
      if (!isCurrent() || (isCompleted() && !reconciliationPending)) return
      fail(
        'SwiftPress could not start analysis right now. Please try again later.',
      )
    } finally {
      if (isCurrent() && !analysisAccepted) {
        proceedInFlightRef.current =
          false
        setIsProceeding(false)
      }
    }
  }, [supportsAnalysis, customerId, context.submission_id, context.service_code, reconciliationPending, setReconciliationPending, showError])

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
        if (result.error || (result.data !== null && (typeof result.data !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(result.data)))) throw new Error('Saved upload status unavailable')
        if (typeof result.data === 'string') router.refresh()
      } catch { setFailedUploadRecovery(key) /* Retain uncertain writes; recovery never deletes or resends bytes. */ }
      finally { operationInFlightRef.current = false; setSettledUploadRecovery(key) }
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

  const startUnifiedDocumentAnalysis = useCallback((files: ReadonlyArray<{ id: string }>) => {
    if (!unified || !supportsAnalysis || files.length === 0 || proceedInFlightRef.current || operationInFlightRef.current) return
    const key = unifiedAnalysisAttemptKey('registered', context.submission_id, context.service_code, unifiedFileSetKey(files), customerId)
    if (autoAnalysisAttempt.current === key) return
    autoAnalysisAttempt.current = key
    latestAnalysisState.current = 'idle'
    const scope = analysisScope.current
    try {
      if (claimUnifiedAnalysis(window.sessionStorage, key)) {
        void proceedToAnalysis()
      } else {
        // A browser marker is not a failed job. Reconcile through the existing
        // owner-checked, idempotent gate, then observe the saved result again.
        setStatusMessage('Checking your saved analysis request.')
        void recoverScopedAnalysis(context.submission_id, false,
          window.sessionStorage.getItem(key) === 'reconciliation-pending').then(result => {
          if (!scope.active || analysisScope.current !== scope) return
          if (result && typeof result === 'object') setReconciliationPending(result.reconciliationPending)
          setAnalysisObservationCycle(cycle => cycle + 1)
          if (result === true || (result && typeof result === 'object' && result.changed)) router.refresh()
        }).catch(() => {
          if (scope.active && analysisScope.current === scope && latestAnalysisState.current === 'idle') {
            setStatusMessage('Analysis status could not be checked. Select Retry analysis to continue.')
          }
        })
      }
    } catch {
      setStatusMessage('Automatic analysis is unavailable. Select Retry analysis to continue.')
    }
  }, [unified, supportsAnalysis, customerId, context.service_code, context.submission_id, proceedToAnalysis, recoverScopedAnalysis, setReconciliationPending, router])

  useEffect(() => {
    startDocumentAnalysisAfterValidationRef.current = async (files) => {
      if (!unified || !supportsAnalysis) return
      const scope = analysisScope.current
      if (!files) {
        const { data, error } = await createClient().rpc('get_registered_customer_upload_context', {
          p_submission_id: context.submission_id,
        })
        const fresh = error ? null : parseRegisteredCustomerUploadContext(data, context.submission_id)
        if (!fresh || fresh.pending_removals.length || fresh.files.some(file => file.validation_status !== 'valid')) return
        files = fresh.files
      }
      if (!scope.active || analysisScope.current !== scope || files.length === 0) return
      const analysis = await readWithRecovery('get_registered_customer_file_analysis_status', () =>
        createClient().rpc('get_registered_customer_file_analysis_status', {
          p_submission_id: context.submission_id,
        }))
      const status = analysis.error ? null : parseRegisteredCustomerAnalysisStatus(analysis.data)
      if (!scope.active || analysisScope.current !== scope || !status || status.submission_id !== context.submission_id || unifiedFileSetKey(status.files.map(file => ({ id: file.file_id }))) !== unifiedFileSetKey(files) || registeredCustomerAnalysisObservationState(status) !== 'idle') return
      startUnifiedDocumentAnalysis(files)
    }
    return () => { startDocumentAnalysisAfterValidationRef.current = null }
  }, [unified, supportsAnalysis, context.service_code, context.submission_id, startUnifiedDocumentAnalysis])

  // Automatic admission starts only after the observer (or validation handoff)
  // verifies that this exact file set is idle. Local state and old markers are
  // never evidence that completed analysis must run again.

  useEffect(() => {
    if (!canObserveAnalysis) {
      return
    }

    const fileSet = unifiedFileSetKey(context.files)
    if (unified && analysisObservedFileSetRef.current !== fileSet) {
      analysisObservedFileSetRef.current = fileSet
      analysisNavigationStartedRef.current = false
    }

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

    return observeRegisteredCustomerAnalysis({
      submissionId: context.submission_id,
      inFlight: analysisObservationInFlightRef,
      schedule: (callback, delay) => window.setTimeout(callback, delay),
      clear: (timer) => window.clearTimeout(timer),
      read: async (signal) => {
        const { data, error } = await readWithRecovery(
          'get_registered_customer_file_analysis_status',
          () => createClient().rpc('get_registered_customer_file_analysis_status', {
            p_submission_id: context.submission_id,
          }).abortSignal(signal),
          signal,
        )
        if (error) throw error
        return data
      },
      onStatus: (results) => {
        if (analysisNavigationStartedRef.current) return false
        // A different live file set must not complete or dispatch the old projection.
        if (unified && unifiedFileSetKey(results.files.map(file => ({ id: file.file_id }))) !== unifiedFileSetKey(context.files)) {
          if (operationInFlightRef.current) return true
          analysisNavigationStartedRef.current = true
          router.refresh()
          return false
        }
        const nextState = registeredCustomerAnalysisObservationState(results)
        const alreadyRendered = initialCompletionConfirmed && latestAnalysisState.current === 'completed'
        latestAnalysisState.current = nextState

        if (nextState === 'idle') {
          if (unified && (proceedInFlightRef.current || operationInFlightRef.current)) return true
          setAnalysisObservationState('idle')
          analysisCycleArmedRef.current = false
          consumeRegisteredCustomerAnalysisCycle(
            context.submission_id,
          )
          proceedInFlightRef.current = false
          setIsProceeding(false)
          if (unified && !removalBlocks && !operationInFlightRef.current &&
              unifiedFileSetKey(results.files.map(file => ({ id: file.file_id }))) === unifiedFileSetKey(context.files)) {
            startUnifiedDocumentAnalysis(context.files)
          }
          return false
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

        const previousAnalysisFailure = analysisFailureMessage.current
        if (nextState !== 'failed' && previousAnalysisFailure) {
          setErrorMessage(current => current === previousAnalysisFailure ? '' : current)
          analysisFailureMessage.current = ''
        }
        setStatusMessage('')
        setAnalysisObservationState(nextState)

        if (nextState === 'completed') {
          if (reconciliationPending) {
            setStatusMessage('Analysis recovery is checking your current documents.')
            return false
          }
          if (unified) {
            proceedInFlightRef.current = false
            setIsProceeding(false)
            analysisCycleArmedRef.current = false
            consumeRegisteredCustomerAnalysisCycle(context.submission_id)
            try {
              if (window.sessionStorage.getItem(reconciliationAttemptKey) === 'reconciliation-pending') return false
              window.sessionStorage.removeItem(reconciliationAttemptKey)
            } catch {}
            setStatusMessage(completionMessage)
            if (!alreadyRendered && !analysisNavigationStartedRef.current) {
              analysisNavigationStartedRef.current = true
              const refresh = () => router.refreshPage ? router.refreshPage() : router.refresh()
              if (pricingCallback.current && isUnifiedDocumentService(context.service_code)) {
                const scope = analysisScope.current
                const publish = pricingCallback.current()
                setPricingFiles(analysisFileSet)
                void completeDocumentDisplay(customerId, context.submission_id, context.service_code,
                  context.branch_id, analysisFileSet).catch(() => undefined).then(quote => {
                  if (!scope.active || scope !== analysisScope.current) return
                  if (!operationInFlightRef.current) publish(quote)
                  setPricingFiles(null)
                  void refresh()
                })
              } else void refresh()
            }
            return false
          }
          const shouldRedirect =
            analysisCycleArmedRef.current ||
            isRegisteredCustomerAnalysisCycleArmed(
              context.submission_id,
            )

          if (!shouldRedirect) {
            proceedInFlightRef.current = false
            setIsProceeding(false)
            return false
          }

          analysisCycleArmedRef.current = false
          consumeRegisteredCustomerAnalysisCycle(
            context.submission_id,
          )
          analysisNavigationStartedRef.current = true
          router.replace(
            `/order/draft/${context.submission_id}/analysis`,
          )
          return false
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
          return false
        }

        setIsProceeding(true)
        return true
      },
    })
  }, [
    analysisObservationCycle,
    reconciliationPending,
    reconciliationAttemptKey,
    proceedToAnalysis,
    startUnifiedDocumentAnalysis,
    canObserveAnalysis,
    initialCompletionConfirmed,
    unified,
    context.files,
    removalBlocks,
    context.service_code,
    context.submission_id,
    router,
    showError,
  ])

  return (
    <>
      {unified ? cardHeader : null}
      <div className="mt-[18px] rounded-xl border border-slate-200 bg-white p-3.5 shadow-sm sm:p-7">
        {!unified ? cardHeader : null}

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
              {unified && <span aria-hidden="true" className="mr-2.5 inline-grid size-7 place-items-center rounded-full bg-[#0f766e] text-sm text-white">1</span>}Add files
            </h2>
          </div>

          <p className="text-sm font-semibold text-slate-700">
            {visibleFiles.length + (pendingFile ? 1 : 0)} of{' '}
            {context.maximum_files}{' '}
            file
            {context.maximum_files === 1
              ? ''
              : 's'}
          </p>
        </div>
        {removalBlocks ? <p role="status" className="mt-4 rounded-lg border border-amber-200 bg-amber-50 p-4 text-sm text-amber-950">Finish removing the file before continuing. You can retry removal below.</p> : null}
        {context.can_upload_more && !removalBlocks ? (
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
            {uploadRecoveryPending ? <p role="status" className="mb-3 text-sm text-slate-600">Checking for a saved upload...</p> : uploadRecoveryKey !== null && failedUploadRecovery === uploadRecoveryKey ? <p role="alert" className="mb-3 text-sm text-amber-900">Saved upload status could not be checked. <button type="button" className="underline" onClick={() => window.location.reload()}>Reload before uploading</button>.</p> : null}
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
              className={`grid grid-cols-[2.5rem_minmax(0,1fr)] items-center gap-3 rounded-lg border-2 border-dashed px-3 py-3 outline-none transition sm:flex sm:min-h-28 sm:flex-wrap sm:gap-4 sm:px-6 sm:py-5 ${
                isDragging
                  ? 'border-[#315fdc] bg-[#e3e9ff]'
                  : 'border-[#b9c4e7] bg-[#edf0ff]'
              } ${canChooseFile ? 'cursor-pointer hover:border-[#315fdc] hover:bg-[#e8edff]' : 'cursor-not-allowed opacity-60'} peer-focus-visible:ring-2 peer-focus-visible:ring-[#315fdc] peer-focus-visible:ring-offset-2`}
            >
              <span
                aria-hidden="true"
                className="flex size-10 shrink-0 items-center justify-center rounded-lg sm:size-12 bg-[#c5d2ff] text-[#315fdc]"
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
                  <span className="sm:hidden">Choose file</span>
                  <span className="hidden sm:inline">Choose files or drag them here</span>
                </span>
                <span className="mt-1 block text-sm leading-5 text-slate-600">
                  {context.allowed_extensions
                    .map((extension) => extension.toUpperCase())
                    .join(' or ')}{' '}
                  · Up to <strong>50 MB</strong> each
                </span>
              </span>
              <span className="col-span-2 hidden sm:inline-flex min-h-11 items-center justify-center rounded-lg border border-[#9ab0fc] bg-white px-4 text-sm font-bold text-[#315fdc] sm:ml-auto">Choose file</span>
            </label>
          </div>
        ) : !removalBlocks ? (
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
        ) : null}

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
          {analysisObservationState === 'queued' || analysisObservationState === 'processing' ?
            <OrderProcessingStatus className="mt-4" indicator="spinner" label={analysisObservationState === 'queued' ? 'Starting analysis' : 'Analysis in progress'} /> :
            statusMessage || statusLabels[operationState] ?
            <OrderProcessingStatus className={pendingFile && !cancelUploadRequested && ['uploading', 'registering', 'validating'].includes(operationState) ? "sr-only" : statusMessage === completionMessage ? "mt-4 max-sm:sr-only" : "mt-4"} indicator={isProceeding || (operationState !== 'idle' && operationState !== 'halted') ? 'dots' : 'none'} label={statusMessage || statusLabels[operationState] || ''} /> : null}
          {unified && recoveryExhausted && <p role="status" className="mt-2 text-xs text-orange-700">Analysis is taking longer than expected. Refresh to check its status or contact staff.</p>}
        </div>

        {errorMessage ? (
          <div
            ref={errorRef}
            role="alert"
            tabIndex={-1}
            className="mt-4 rounded-lg border border-red-200 bg-red-50 p-4 text-sm font-medium text-red-900 outline-none focus-visible:ring-2 focus-visible:ring-red-600 focus-visible:ring-offset-2"
          >
            {errorMessage}
            {operationState === 'halted' && <button type="button" onClick={() => window.location.reload()} className="mt-3 block min-h-11 rounded-lg border border-red-300 bg-white px-4 text-sm font-semibold">Check upload status</button>}
          </div>
        ) : null}
      </section>

      <section
        aria-labelledby="current-files-heading"
        className="mt-6 border-t border-slate-200 pt-5 max-sm:mt-0 max-sm:border-0 max-sm:pt-0"
      >
        <div className="flex flex-col gap-2 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <h2
              id="current-files-heading"
              className="max-sm:sr-only text-xl font-bold text-[#19285f]"
            >
              Current files
            </h2>

            <p className="max-sm:sr-only mt-1 text-sm leading-6 text-slate-600">
              Files are validated automatically.
            </p>
          </div>
        </div>

        {visibleFiles.length || pendingFile ? (
          <ol className="mt-4 space-y-3">
            {visibleFiles.map(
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
                    {supportsAnalysis && file.validation_status === 'invalid' ? <p className="mt-2 max-w-2xl text-sm text-red-800">{documentInvalidFileMessage(file.validation_message)}</p> : null}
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
                      pricingFiles === analysisFileSet && file.validation_status === 'valid' &&
                        !analysisFiles.some(item => item.file_id === file.id && item.analysis?.status === 'completed')
                        ? 'Pricing…'
                        : file.validation_status === 'pending' && operationState === 'halted'
                        ? 'Validation pending'
                        : unified && !(analysisObservationState === 'completed' && analysisObservedFileSetRef.current === analysisFileSet) &&
                          (['queued', 'processing'].includes(analysisFiles.find(result => result.file_id === file.id)?.analysis?.status ?? '') ||
                            (handoff?.draft === context && file.validation_status === 'valid' && analysisObservationState !== 'failed'))
                          ? 'Analyzing…' : validationLabels[file.validation_status]
                    }
                  </span>
                  <button type="button" disabled={isBusy || isProceeding || waitingForRemoval}
                    onClick={() => {
                      setSelectedRemovalId(file.id)
                      removalDialogRef.current?.showModal()
                    }}
                    className="min-h-11 rounded-lg px-4 text-sm font-semibold text-red-700 outline-none focus-visible:ring-2 focus-visible:ring-red-600 disabled:opacity-50">
                    {operationState === 'removing' && file.id === selectedRemovalId ? 'Removing…' : 'Remove'}
                  </button>
                  </div>
                </li>
              ),
            )}
            {pendingFile && (
              <li key="incoming" className="flex flex-col gap-3 rounded-lg border border-slate-200 bg-slate-50 p-4 sm:flex-row sm:items-center sm:justify-between">
                <div className="min-w-0">
                  <p className="break-words font-semibold text-slate-950">{pendingFile.name}</p>
                  <p className="mt-1 text-sm text-slate-600">{formatBytes(pendingFile.size)}</p>
                </div>
                <div className="flex min-h-11 items-center">
                  <span role="status" className="rounded-full bg-blue-50 px-3 py-1 text-sm font-semibold text-blue-800">
                    {cancelUploadRequested ? 'Canceling…' : operationState === 'uploading' ? 'Uploading…'
                      : operationState === 'registering' ? 'Adding file…' : operationState === 'validating' ? 'Checking file…'
                      : operationState === 'halted' ? 'Validation pending' : 'Updating status…'}
                  </span>
                </div>
              </li>
            )}
          </ol>
        ) : (
          <div className="mt-4 rounded-lg border border-slate-200 bg-slate-50 px-4 py-3 text-sm leading-6 text-slate-600">
            No files added yet.
          </div>
        )}
        {removalBlocks ? (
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

      {!removalBlocks ? cardFooter : null}

      <div className="mx-auto mt-4 flex w-full max-w-xl flex-col gap-3">
      {!unified && context.service_code === 'tarpaulin_printing' ? <button type="button"
        disabled={isBusy || !canContinueToConfiguration}
        onClick={() => router.push(`/order/draft/${context.submission_id}/configuration`)}
        className="flex min-h-11 w-full items-center justify-center rounded-lg bg-[#4774f6] px-5 py-2.5 font-semibold text-white disabled:opacity-50">
        Continue to Configuration
      </button> : null}
      {(!unified || (statusMessage.includes('recovery') || statusMessage.includes('Retry analysis') || !!errorMessage || (recoveryExhausted && analysisObservationState === 'idle'))) && (context.service_code === 'book_binding' || context.service_code === 'bw_print' || context.service_code === 'colored_print') ? (
        <button
          type="button"
          onClick={() =>
            void proceedToAnalysis()
          }
          disabled={
            isBusy ||
            isProceeding ||
            removalBlocks ||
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
              : unified ? 'Retry analysis' : 'Proceed to Analysis'}
        </button>
      ) : null}
        {cancelAction}
      </div>
    </>
  )
}
