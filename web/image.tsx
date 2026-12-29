import type { ComponentProps } from 'react'

export default function Image({ priority, alt, ...props }: ComponentProps<'img'> & { priority?: boolean; unoptimized?: boolean }) {
  delete (props as { unoptimized?: boolean }).unoptimized
  return <img {...props} alt={alt} fetchPriority={priority ? 'high' : 'auto'} />
}
