import { Link as RouterLink } from 'react-router-dom'
import type { ComponentProps } from 'react'

export default function Link({ href, ...props }:
  ComponentProps<'a'> & { href: string; prefetch?: boolean }) {
  delete props.prefetch
  if (/^\/super-admin(?:\/(branches|staff))?([?#]|$)/.test(href)) {
    return <RouterLink to={href} {...props} />
  }
  return <a href={href} {...props} />
}

// Local routes commit synchronously and show their own loading state.
export function useLinkStatus() { return { pending: false } }
