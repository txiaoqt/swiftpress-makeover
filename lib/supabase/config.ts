export function getSupabasePublicConfig() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL
  const publishableKey =
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY

  if (!url || !publishableKey) {
    throw new Error(
      'Supabase public environment variables are not configured.',
    )
  }

  return { url, publishableKey }
}

export function getPortalCookieOptions() {
  const portal = process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL
  return portal ? {
    name: `swiftpress-${portal}-auth`,
    secure: getSiteUrl().startsWith('https:'),
  } : undefined
}

export function getStaffSiteUrl() {
  const origin = process.env.NEXT_PUBLIC_STAFF_SITE_URL
  if (process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL && !origin) {
    throw new Error('SwiftPress staff site URL is not configured.')
  }
  return origin ? new URL(origin).origin : getSiteUrl()
}

export function getSiteUrl() {
  const siteUrl = process.env.NEXT_PUBLIC_SITE_URL

  if (!siteUrl) {
    throw new Error('SwiftPress site URL is not configured.')
  }

  let parsedUrl: URL

  try {
    parsedUrl = new URL(siteUrl)
  } catch {
    throw new Error('SwiftPress site URL is invalid.')
  }

  if (
    parsedUrl.protocol !== 'http:' &&
    parsedUrl.protocol !== 'https:'
  ) {
    throw new Error(
      'SwiftPress site URL must use HTTP or HTTPS.',
    )
  }

  if (parsedUrl.username || parsedUrl.password) {
    throw new Error(
      'SwiftPress site URL must not contain credentials.',
    )
  }

  return parsedUrl.origin
}
