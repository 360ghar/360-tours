import type { ImgHTMLAttributes } from 'react';
import { useMediaSource } from '@/hooks/useMediaSource';
export function MediaImage({ src, ...props }: ImgHTMLAttributes<HTMLImageElement>) {
  const url = useMediaSource(src);
  return <img {...props} src={url} />;
}
