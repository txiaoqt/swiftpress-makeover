'use client'
import { PhotoPreferencesForm } from '../../../../../../components/order/photo-preferences-form'
import type { PhotoConfiguration } from '../../../../../../lib/order/registered-customer-photo-print'
import { saveGuestPhotoPrintConfiguration } from './actions'
export function GuestPhotoPrintForm(props: { configuration: PhotoConfiguration; showPricing: boolean }) {
  return <PhotoPreferencesForm {...props} saveAction={saveGuestPhotoPrintConfiguration} />
}
