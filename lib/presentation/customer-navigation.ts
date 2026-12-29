export const customerWorkspaceRoutes = [
  '/dashboard',
  '/orders',
  '/orders/:orderId',
  '/order/new',
  '/account',
  '/notifications',
] as const

export function customerWorkspaceOwnsHeader(variant?: string) {
  return process.env.NEXT_PUBLIC_SWIFTPRESS_PORTAL === 'customer' && variant === 'dashboard'
}
