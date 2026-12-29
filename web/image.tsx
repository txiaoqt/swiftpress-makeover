import type { ComponentProps } from 'react'

export default function Image({ priority, alt, ...props }: ComponentProps<'img'> & { priority?: boolean }) {
  delete (props as { unoptimized?: boolean }).unoptimized
  // eslint-disable-next-line @next/next/no-img-element
  return <img {...props} alt={alt} fetchPriority={priority ? 'high' : 'auto'} />
}
