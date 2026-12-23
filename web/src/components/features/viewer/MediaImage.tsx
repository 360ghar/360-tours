import { useEffect, useState, type ImgHTMLAttributes } from 'react';
import { getMedia, isOwnerMedia } from '@/lib/previewMedia';
import { accountSignal } from '@/lib/accountStorage';
export function MediaImage({ src, ...props }: ImgHTMLAttributes<HTMLImageElement>) {
  const [loaded, setLoaded] = useState<{ url: string; src: string }>();
  const privateSource = src && isOwnerMedia(src) ? src : null;
  useEffect(() => {
    if (!privateSource) return;
    const controller = new AbortController();
    const owner = accountSignal();
    let url: string | undefined;
    const clear = () => {
      controller.abort();
      if (url) URL.revokeObjectURL(url);
    };
    owner.addEventListener('abort', clear);
    getMedia(privateSource, controller.signal)
      .then(async response => {
        if (!response.ok) return;
        const blob = await response.blob();
        if (controller.signal.aborted) return;
        url = URL.createObjectURL(blob);
        setLoaded({ url, src: privateSource });
      })
      .catch(() => undefined);
    return () => {
      owner.removeEventListener('abort', clear);
      clear();
    };
  }, [privateSource]);
  return (
    <img
      {...props}
      src={privateSource ? (loaded?.src === privateSource ? loaded.url : undefined) : src}
    />
  );
}
