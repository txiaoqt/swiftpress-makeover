import { Link } from 'react-router-dom'
/** @param {import('react').ComponentProps<'a'> & {href: string, replace?: boolean, scroll?: boolean, prefetch?: boolean | null}} props */
export default function AppLink({ href, replace, scroll, ...props }) {
  delete props.prefetch
  if (
    typeof href !== 'string' || !/^\/(?!\/|api\/)/.test(href) || /\/export(?:\?|$)/.test(href) ||
    props.download
  ) {
    return <a href={href} {...props} />
  }
  return <Link to={href} replace={replace} preventScrollReset={scroll === false} {...props} />
}
export function useLinkStatus() {
  return { pending: false }
}
