const canonicalUuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

const normalizedExtensionPattern =
  /^[a-z0-9][a-z0-9+_-]*$/

const normalizedMimePattern =
  /^[a-z0-9][a-z0-9!#$&^_.+-]*\/[a-z0-9][a-z0-9!#$&^_.+-]*$/

export const registeredCustomerServiceCodes = [
  'bw_print',
  'colored_print',
  'book_binding',
  'photo_print',
  'tarpaulin_printing',
] as const

export type RegisteredCustomerServiceCode =
  (typeof registeredCustomerServiceCodes)[number]

export type RegisteredCustomerFileValidationStatus =
  | 'pending'
  | 'valid'
  | 'invalid'

export type RegisteredCustomerUploadFile = {
  id: string
  file_sequence: number
  original_file_name: string
  mime_type: string
  extension: string
  size_bytes: number
  validation_status: RegisteredCustomerFileValidationStatus
  validation_message: string | null
}

const safeTarpaulinValidationReasons = new Set([
  'Tarpaulin files must contain exactly one printable page or design.',
  'This file does not match a supported format for the selected service.',
  'SwiftPress could not read this file.',
  'This file appears to be corrupted or unreadable.',
  'Password-protected files are not supported.',
  'SwiftPress could not generate a readable preview for this file.',
])

export function tarpaulinInvalidFileMessage(message: string | null) {
  return safeTarpaulinValidationReasons.has(message ?? '')
    ? `Invalid artwork. ${message}`
    : 'Invalid artwork. Choose a readable file with exactly one printable page or design.'
}

/** Only a closed validator vocabulary may reach a customer; never backend text. */
export function documentInvalidFileMessage(message: string | null) {
  return safeTarpaulinValidationReasons.has(message ?? '') && !message?.startsWith('Tarpaulin ')
    ? message!
    : 'This file could not be validated. Remove it and choose a readable PDF or DOCX.'
}

export type RegisteredCustomerUploadContext = {
  photo_lifecycle_version?: 1
  document_lifecycle_version?: 1
  submission_id: string
  branch_id: string
  service_code: RegisteredCustomerServiceCode
  branch_locked: boolean
  maximum_files: number
  maximum_file_size_bytes: number
  allowed_extensions: string[]
  allowed_mime_types: string[]
  file_count: number
  can_upload_more: boolean
  next_file_sequence: number | null
  next_storage_object_name: string | null
  files: RegisteredCustomerUploadFile[]
  pending_removals: Array<{
    id: string
    file_sequence: number
    original_file_name: string
  }>
}

export function isTarpaulinDirectImageFile(
  context: Pick<RegisteredCustomerUploadContext, 'service_code'>,
  file: Pick<RegisteredCustomerUploadFile, 'extension' | 'mime_type'>,
) {
  const extension = file.extension.trim().toLowerCase().replace(/^\./, '')
  const mimeType = file.mime_type.trim().toLowerCase()

  return (
    context.service_code === 'tarpaulin_printing' &&
    ((extension === 'png' && mimeType === 'image/png') ||
      ((extension === 'jpg' || extension === 'jpeg') &&
        mimeType === 'image/jpeg'))
  )
}

export function shouldRequestRegisteredCustomerFileValidation(
  context: Pick<RegisteredCustomerUploadContext, 'service_code'>,
  file: RegisteredCustomerUploadFile,
) {
  return (
    file.validation_status === 'pending' ||
    (file.validation_status === 'valid' &&
      isTarpaulinDirectImageFile(context, file))
  )
}

export function canContinueToTarpaulinConfiguration(
  context: Pick<RegisteredCustomerUploadContext, 'service_code' | 'files'>,
  reconciledTarpaulinImageIds: ReadonlySet<string>,
) {
  return (
    context.service_code === 'tarpaulin_printing' &&
    context.files.length === 1 &&
    context.files.every(
      (file) =>
        file.validation_status === 'valid' &&
        (!isTarpaulinDirectImageFile(context, file) ||
          reconciledTarpaulinImageIds.has(file.id)),
    )
  )
}

type CandidateFile = {
  name: string
  size: number
  type: string
}

export type CandidateFilePreflight =
  | {
      ok: true
      originalFileName: string
      extension: string
      mimeType: string
    }
  | {
      ok: false
      message: string
    }

function isRecord(
  value: unknown,
): value is Record<string, unknown> {
  return (
    typeof value === 'object' &&
    value !== null &&
    !Array.isArray(value)
  )
}

function hasExactKeys(
  value: Record<string, unknown>,
  expectedKeys: readonly string[],
) {
  const actualKeys = Object.keys(value).sort()
  const sortedExpectedKeys = [...expectedKeys].sort()

  return (
    actualKeys.length === sortedExpectedKeys.length &&
    actualKeys.every(
      (key, index) => key === sortedExpectedKeys[index],
    )
  )
}

function isCanonicalUuid(value: unknown): value is string {
  return (
    typeof value === 'string' &&
    canonicalUuidPattern.test(value)
  )
}

function isPositiveSafeInteger(
  value: unknown,
): value is number {
  return (
    typeof value === 'number' &&
    Number.isSafeInteger(value) &&
    value > 0
  )
}

function isNonNegativeSafeInteger(
  value: unknown,
): value is number {
  return (
    typeof value === 'number' &&
    Number.isSafeInteger(value) &&
    value >= 0
  )
}

function isNormalizedList(
  value: unknown,
  pattern: RegExp,
): value is string[] {
  if (!Array.isArray(value) || value.length === 0) {
    return false
  }

  const seen = new Set<string>()

  for (const item of value) {
    if (
      typeof item !== 'string' ||
      item !== item.trim() ||
      item !== item.toLowerCase() ||
      !pattern.test(item) ||
      seen.has(item)
    ) {
      return false
    }

    seen.add(item)
  }

  return true
}

function isServiceCode(
  value: unknown,
): value is RegisteredCustomerServiceCode {
  return (
    typeof value === 'string' &&
    registeredCustomerServiceCodes.some(
      (serviceCode) => serviceCode === value,
    )
  )
}

function isValidationStatus(
  value: unknown,
): value is RegisteredCustomerFileValidationStatus {
  return (
    value === 'pending' ||
    value === 'valid' ||
    value === 'invalid'
  )
}

function parseUploadFile(
  value: unknown,
): RegisteredCustomerUploadFile | null {
  if (
    !isRecord(value) ||
    !hasExactKeys(value, [
      'id',
      'file_sequence',
      'original_file_name',
      'mime_type',
      'extension',
      'size_bytes',
      'validation_status',
      'validation_message',
    ]) ||
    !isCanonicalUuid(value.id) ||
    !isPositiveSafeInteger(value.file_sequence) ||
    typeof value.original_file_name !== 'string' ||
    value.original_file_name.trim().length === 0 ||
    typeof value.mime_type !== 'string' ||
    value.mime_type.trim().length === 0 ||
    typeof value.extension !== 'string' ||
    value.extension.trim().length === 0 ||
    !isPositiveSafeInteger(value.size_bytes) ||
    !isValidationStatus(value.validation_status) ||
    (value.validation_message !== null &&
      (typeof value.validation_message !== 'string' || value.validation_message.trim().length === 0))
  ) {
    return null
  }

  return {
    id: value.id,
    file_sequence: value.file_sequence,
    original_file_name: value.original_file_name,
    mime_type: value.mime_type,
    extension: value.extension,
    size_bytes: value.size_bytes,
    validation_status: value.validation_status,
    validation_message: value.validation_message as string | null,
  }
}

export function parseRegisteredCustomerUploadContext(
  value: unknown,
  requestedSubmissionId: string,
): RegisteredCustomerUploadContext | null {
  if (
    !isCanonicalUuid(requestedSubmissionId) ||
    !isRecord(value) ||
    !hasExactKeys(value, [
      'submission_id',
      'branch_id',
      'service_code',
      'branch_locked',
      'maximum_files',
      'maximum_file_size_bytes',
      'allowed_extensions',
      'allowed_mime_types',
      'file_count',
      'can_upload_more',
      'next_file_sequence',
      'next_storage_object_name',
      'files',
      'pending_removals',
      ...(Object.hasOwn(value, 'photo_lifecycle_version') ? ['photo_lifecycle_version'] : []),
      ...(Object.hasOwn(value, 'document_lifecycle_version') ? ['document_lifecycle_version'] : []),
    ]) ||
    value.submission_id !== requestedSubmissionId ||
    !isCanonicalUuid(value.submission_id) ||
    !isCanonicalUuid(value.branch_id) ||
    !isServiceCode(value.service_code) ||
    typeof value.branch_locked !== 'boolean' ||
    !isPositiveSafeInteger(value.maximum_files) ||
    !isPositiveSafeInteger(value.maximum_file_size_bytes) ||
    !isNormalizedList(
      value.allowed_extensions,
      normalizedExtensionPattern,
    ) ||
    !isNormalizedList(
      value.allowed_mime_types,
      normalizedMimePattern,
    ) ||
    !isNonNegativeSafeInteger(value.file_count) ||
    typeof value.can_upload_more !== 'boolean' ||
    !Array.isArray(value.files) ||
    !Array.isArray(value.pending_removals)
  ) {
    return null
  }

  if (Object.hasOwn(value, 'photo_lifecycle_version') &&
      (value.photo_lifecycle_version !== 1 || value.service_code !== 'photo_print')) return null
  const photoLifecycle = value.photo_lifecycle_version === 1
  if (Object.hasOwn(value, 'document_lifecycle_version') &&
      (value.document_lifecycle_version !== 1 || !['bw_print', 'colored_print', 'book_binding'].includes(String(value.service_code)))) return null
  const documentLifecycle = value.document_lifecycle_version === 1
  if (value.file_count > value.maximum_files ||
      (documentLifecycle && value.can_upload_more && value.file_count >= value.maximum_files)) return null
  if (photoLifecycle && (value.maximum_files !== 1 || value.file_count > 1 ||
      (value.can_upload_more && value.file_count !== 0))) return null

  const files: RegisteredCustomerUploadFile[] = []
  const fileIds = new Set<string>()
  const fileSequences = new Set<number>()

  for (const rawFile of value.files) {
    const file = parseUploadFile(rawFile)

    if (
      !file ||
      fileIds.has(file.id) ||
      fileSequences.has(file.file_sequence)
    ) {
      return null
    }

    fileIds.add(file.id)
    fileSequences.add(file.file_sequence)
    files.push(file)
  }

  if (value.file_count !== files.length) {
    return null
  }

  const pendingRemovals: RegisteredCustomerUploadContext['pending_removals'] = []
  for (const raw of value.pending_removals) {
    if (!isRecord(raw) || !hasExactKeys(raw, [
      'id', 'file_sequence', 'original_file_name',
    ]) || !isCanonicalUuid(raw.id) ||
        !isPositiveSafeInteger(raw.file_sequence) ||
        typeof raw.original_file_name !== 'string' ||
        raw.original_file_name.trim().length === 0 ||
        fileIds.has(raw.id) || fileSequences.has(raw.file_sequence)) return null
    fileIds.add(raw.id)
    fileSequences.add(raw.file_sequence)
    pendingRemovals.push({
      id: raw.id,
      file_sequence: raw.file_sequence,
      original_file_name: raw.original_file_name,
    })
  }

  if (!photoLifecycle && pendingRemovals.length > 0 && (
    value.can_upload_more || value.next_file_sequence !== null ||
    value.next_storage_object_name !== null
  )) return null

  if (value.can_upload_more) {
    if (
      !isPositiveSafeInteger(value.next_file_sequence) ||
      (!photoLifecycle && !documentLifecycle && value.next_file_sequence > value.maximum_files) ||
      fileSequences.has(value.next_file_sequence) ||
      typeof value.next_storage_object_name !== 'string' ||
      value.next_storage_object_name.trim().length === 0
    ) {
      return null
    }

    const pathParts =
      value.next_storage_object_name.split('/')

    if (
      pathParts.length !== 4 ||
      pathParts[0] !== 'registered' ||
      !isCanonicalUuid(pathParts[1]) ||
      pathParts[2] !== requestedSubmissionId ||
      pathParts[3] !== String(value.next_file_sequence)
    ) {
      return null
    }
  } else if (
    value.next_file_sequence !== null ||
    value.next_storage_object_name !== null
  ) {
    return null
  }

  return {
    ...(photoLifecycle ? { photo_lifecycle_version: 1 as const } : {}),
    ...(documentLifecycle ? { document_lifecycle_version: 1 as const } : {}),
    submission_id: value.submission_id,
    branch_id: value.branch_id,
    service_code: value.service_code,
    branch_locked: value.branch_locked,
    maximum_files: value.maximum_files,
    maximum_file_size_bytes:
      value.maximum_file_size_bytes,
    allowed_extensions: value.allowed_extensions,
    allowed_mime_types: value.allowed_mime_types,
    file_count: value.file_count,
    can_upload_more: value.can_upload_more,
    next_file_sequence: value.next_file_sequence,
    next_storage_object_name:
      value.next_storage_object_name,
    files,
    pending_removals: pendingRemovals,
  }
}

export function preflightRegisteredCustomerFile(
  file: CandidateFile,
  context: Pick<
    RegisteredCustomerUploadContext,
    | 'allowed_extensions'
    | 'allowed_mime_types'
    | 'maximum_file_size_bytes'
    | 'service_code'
  >,
): CandidateFilePreflight {
  const originalFileName = file.name.trim()

  if (!originalFileName) {
    return {
      ok: false,
      message: 'Choose a file with a usable name.',
    }
  }

  if (file.name !== originalFileName) {
    return {
      ok: false,
      message:
        'Rename the file without leading or trailing spaces, then try again.',
    }
  }

  if (
    originalFileName.includes('/') ||
    originalFileName.includes('\\')
  ) {
    return {
      ok: false,
      message:
        'The file name cannot contain slash characters.',
    }
  }

  const finalDotIndex = originalFileName.lastIndexOf('.')

  if (
    finalDotIndex <= 0 ||
    finalDotIndex === originalFileName.length - 1
  ) {
    return {
      ok: false,
      message:
        'Choose a file with a supported file extension.',
    }
  }

  const extension = originalFileName
    .slice(finalDotIndex + 1)
    .toLowerCase()

  if (!context.allowed_extensions.includes(extension)) {
    return {
      ok: false,
      message:
        'That file extension is not supported for this service.',
    }
  }

  if (!Number.isSafeInteger(file.size) || file.size <= 0) {
    return {
      ok: false,
      message: 'Choose a file that is not empty.',
    }
  }

  if (file.size > context.maximum_file_size_bytes) {
    return {
      ok: false,
      message: `Choose a file no larger than ${formatBytes(context.maximum_file_size_bytes)}.`,
    }
  }

  const mimeType = file.type.trim().toLowerCase()

  if (
    !mimeType ||
    !context.allowed_mime_types.includes(mimeType)
  ) {
    return {
      ok: false,
      message:
        'That file type is not supported for this service.',
    }
  }

  return {
    ok: true,
    originalFileName,
    extension,
    mimeType,
  }
}

export function uploadInputAccept(
  context: Pick<
    RegisteredCustomerUploadContext,
    'allowed_extensions' | 'allowed_mime_types'
  >,
) {
  return [
    ...context.allowed_extensions.map(
      (extension) => `.${extension}`,
    ),
    ...context.allowed_mime_types,
  ].join(',')
}

export function formatBytes(bytes: number) {
  if (!Number.isFinite(bytes) || bytes < 0) {
    return 'Unknown size'
  }

  if (bytes < 1024) {
    return `${bytes} ${bytes === 1 ? 'byte' : 'bytes'}`
  }

  const units = ['KB', 'MB', 'GB', 'TB']
  let value = bytes / 1024
  let unitIndex = 0

  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024
    unitIndex += 1
  }

  const fractionDigits = value >= 10 ? 0 : 1

  return `${value.toFixed(fractionDigits)} ${units[unitIndex]}`
}
