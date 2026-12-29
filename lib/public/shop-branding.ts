import 'server-only'
import { requireRequest } from '@/web/request-scope.mjs'
import { readWithRecovery } from '../backend/read-recovery'

import { cache } from 'react'

import { createPublicClient } from '../supabase/public'

export type PublicShopBranding = {
  shop_name: string
  tagline: string | null
  logo_bucket: string | null
  logo_object_path: string | null
  show_pricing: boolean
  currency_code: 'PHP'
}

const publicDefaults: PublicShopBranding = {
  shop_name: 'SwiftPress',
  tagline: null,
  logo_bucket: null,
  logo_object_path: null,
  show_pricing: true,
  currency_code: 'PHP',
}

export const getPublicShopBranding = cache(async (): Promise<PublicShopBranding> => {
  // Branding is current request data, independent of Auth and build-time network.
  await requireRequest()
  const supabase = createPublicClient()
  const { data, error } = await readWithRecovery('public_shop_branding', () => supabase
    .from('public_shop_branding')
    .select('shop_name, tagline, logo_bucket, logo_object_path, show_pricing, currency_code')
    .single())

  // App-first compatibility: only the absent public resource permits fallback.
  if (error?.code === 'PGRST205') return { ...publicDefaults }
  if (error) throw new Error('Unable to load public shop branding.')
  const nullableText = (value: unknown) => value === null || typeof value === 'string'
  if (!data || typeof data.shop_name !== 'string' || !data.shop_name.trim() ||
      !nullableText(data.tagline) || !nullableText(data.logo_bucket) ||
      !nullableText(data.logo_object_path) || typeof data.show_pricing !== 'boolean' ||
      data.currency_code !== 'PHP') {
    throw new Error('Invalid public shop branding response.')
  }
  return {
    shop_name: data.shop_name,
    tagline: data.tagline,
    logo_bucket: data.logo_bucket,
    logo_object_path: data.logo_object_path,
    show_pricing: data.show_pricing,
    currency_code: data.currency_code,
  }
})
