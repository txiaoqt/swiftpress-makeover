import { cookies } from '@/web/customer-context.mjs'

export const selectedBranchCookieName =
  'swiftpress_selected_branch'

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

export function isBranchUuid(value: string) {
  return uuidPattern.test(value)
}

export async function getSelectedBranchId() {
  const cookieStore = await cookies()

  const value =
    cookieStore
      .get(selectedBranchCookieName)
      ?.value
      ?.trim()
      .toLowerCase() ?? ''

  return isBranchUuid(value)
    ? value
    : null
}

export async function setSelectedBranchId(
  branchId: string,
) {
  const normalizedBranchId =
    branchId.trim().toLowerCase()

  if (!isBranchUuid(normalizedBranchId)) {
    throw new Error(
      'Invalid branch identifier.',
    )
  }

  const cookieStore = await cookies()

  cookieStore.set(
    selectedBranchCookieName,
    normalizedBranchId,
    {
      httpOnly: true,
      sameSite: 'lax',
      secure:
        process.env.NODE_ENV === 'production',
      path: '/',
    },
  )
}