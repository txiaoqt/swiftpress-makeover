import 'server-only'

import type { SupabaseClient } from '@supabase/supabase-js'

import { createAdminClient } from '../supabase/admin'
import { normalizeRegisteredCustomerSubmissionId } from './registered-customer-submission'

export type ActiveOrderCancellationStatus =
  | 'accepted'
  | 'already_canceled'
  | 'protected'
  | 'unavailable'

type StorageObject = { bucket: string; path: string }

function parseStatus(value: unknown): ActiveOrderCancellationStatus | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const status = (value as Record<string, unknown>).status
  return status === 'accepted' || status === 'already_canceled' || status === 'protected'
    ? status
    : null
}

function parseCleanupObjects(value: unknown): StorageObject[] | null {
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const record = value as Record<string, unknown>
  if (record.cleanup_ready !== true) return []
  if (!Array.isArray(record.objects)) return null
  const objects = record.objects.filter(
    (candidate): candidate is StorageObject =>
      Boolean(candidate) &&
      typeof candidate === 'object' &&
      !Array.isArray(candidate) &&
      typeof (candidate as Record<string, unknown>).bucket === 'string' &&
      typeof (candidate as Record<string, unknown>).path === 'string',
  )
  return objects.length === record.objects.length ? objects : null
}

async function removeCanceledStorageObjects(objects: StorageObject[]) {
  if (objects.length === 0) return
  const admin = createAdminClient()
  const grouped = new Map<string, StorageObject[]>()
  for (const object of objects) {
    grouped.set(object.bucket, [...(grouped.get(object.bucket) ?? []), object])
  }
  await Promise.all(
    [...grouped].map(async ([bucket, bucketObjects]) => {
      const { error } = await admin.storage
        .from(bucket)
        .remove(bucketObjects.map((object) => object.path))
      if (error) {
        console.error('Canceled active-order storage cleanup is pending', {
          bucket,
          objectCount: bucketObjects.length,
        })
      }
    }),
  )
}

export async function requestRegisteredCustomerActiveOrderCancellation(
  supabase: SupabaseClient,
  submissionId: unknown,
): Promise<ActiveOrderCancellationStatus> {
  const normalized = normalizeRegisteredCustomerSubmissionId(submissionId)
  if (!normalized) return 'unavailable'

  const request = await supabase.rpc(
    'request_registered_customer_active_order_cancellation',
    { p_submission_id: normalized },
  )
  if (request.error) return 'unavailable'
  const status = parseStatus(request.data)
  if (!status || status === 'protected') return status ?? 'unavailable'

  const admin = createAdminClient()
  const cleanup = await admin.rpc(
    'finalize_registered_customer_active_order_cancellation',
    { p_submission_id: normalized },
  )
  const objects = cleanup.error ? null : parseCleanupObjects(cleanup.data)
  if (objects) await removeCanceledStorageObjects(objects)
  return status
}
