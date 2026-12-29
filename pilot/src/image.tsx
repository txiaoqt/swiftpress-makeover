import type { ComponentProps } from 'react'

export default function Image({ priority, alt, ...props }: ComponentProps<'img'> & { priority?: boolean }) {
  return <img {...props} alt={alt} fetchPriority={priority ? 'high' : 'auto'} />
}
