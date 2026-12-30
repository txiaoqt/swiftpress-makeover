'use client'
import { PhotoPreferencesForm } from '../../../../components/order/photo-preferences-form'
import type { PhotoConfiguration } from '../../../../lib/order/registered-customer-photo-print'
import { savePhotoConfiguration } from './photo-actions'
export function PhotoPrintSetup(props: { configuration: PhotoConfiguration; showPricing: boolean }) {
  return <PhotoPreferencesForm {...props} autoQuote saveAction={savePhotoConfiguration} />
}
