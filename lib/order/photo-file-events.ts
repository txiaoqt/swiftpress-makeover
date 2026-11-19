'use client'

export type PhotoFileEvent = { submissionId: string; phase: 'pending' | 'changed' }
export const PHOTO_FILE_EVENT = 'swiftpress:photo-file'

/** Invalidation only: no credentials, quotation, prices or payable authority. */
export function notifyPhotoFileChange(event: PhotoFileEvent) {
  window.dispatchEvent(new CustomEvent(PHOTO_FILE_EVENT, { detail: event }))
  if (typeof BroadcastChannel !== 'undefined') {
    const channel = new BroadcastChannel(PHOTO_FILE_EVENT)
    channel.postMessage(event)
    channel.close()
  }
}
