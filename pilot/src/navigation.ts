import { useLocation, useSearchParams as useParams } from 'react-router-dom'
import { refresh } from './transport'

const router = { refresh }
export function useRouter() { return router }
export function usePathname() { return useLocation().pathname }
export function useSearchParams() { return useParams()[0] }
export function rethrowNavigation(error: unknown) {
  // Next redirect exceptions never cross the HTTP boundary.
  if (error instanceof DOMException && error.name === 'AbortError') throw error
}
