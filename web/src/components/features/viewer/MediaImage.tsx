import { useEffect, useRef, useState, type ImgHTMLAttributes } from 'react';
import { useMediaSource } from '@/hooks/useMediaSource';
import { isOwnerMedia } from '@/lib/previewMedia';

export function MediaImage({ src, ...props }: ImgHTMLAttributes<HTMLImageElement>) {
  const image = useRef<HTMLImageElement>(null);
  const [visible, setVisible] = useState(false);
  const defer = props.loading === 'lazy' && src && isOwnerMedia(src) &&
    !visible && typeof IntersectionObserver !== 'undefined';
  useEffect(() => {
    if (!defer || !image.current) return;
    const observer = new IntersectionObserver(entries => {
      if (entries.some(entry => entry.isIntersecting)) setVisible(true);
    }, { rootMargin: '200px' });
    observer.observe(image.current);
    return () => observer.disconnect();
  }, [defer]);
  const url = useMediaSource(defer ? undefined : src);
  return <img {...props} ref={image} src={url} />;
}
