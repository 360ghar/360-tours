import { useEffect, useState } from 'react';
import { getMedia, isOwnerMedia } from '@/lib/previewMedia';
import { accountSignal } from '@/lib/accountStorage';

// HTML media elements cannot attach an owner bearer. Bound authenticated
// previews even when the response is chunked or has a misleading length.
const CLIP_LIMIT = 32 * 1024 ** 2;
const tooLarge = 'Private audio and video previews support clips up to 32 MiB.';
async function readClip(response: Response): Promise<Blob> {
  if (Number(response.headers.get('content-length')) > CLIP_LIMIT) {
    await response.body?.cancel();
    throw new RangeError(tooLarge);
  }
  if (!response.body) throw Error('Empty clip');
  const reader = response.body.getReader();
  const chunks: BlobPart[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > CLIP_LIMIT) {
      await reader.cancel();
      throw new RangeError(tooLarge);
    }
    chunks.push(value);
  }
  if (!size) throw Error('Empty clip');
  return new Blob(chunks, { type: response.headers.get('content-type') ?? '' });
}

interface MediaResult {
  src: string;
  signal: AbortSignal;
  attempt: number;
  url?: string;
  error?: string;
}

export function useMediaRequest(src?: string | null, clip = false) {
  const [loaded, setLoaded] = useState<MediaResult>();
  const [attempt, retry] = useState(0);
  const privateSource = src && isOwnerMedia(src) ? src : null;
  useEffect(() => {
    if (!privateSource) return;
    const controller = new AbortController();
    const { signal } = controller;
    const owner = accountSignal();
    let url: string | undefined;
    const clear = () => {
      if (signal.aborted) return;
      controller.abort();
      if (url) URL.revokeObjectURL(url);
    };
    function revoke() {
      clear();
      setLoaded(undefined);
    }
    owner.addEventListener('abort', revoke);
    getMedia(privateSource, signal)
      .then(async response => {
        if (!response.ok) {
          await response.body?.cancel();
          throw Error('Request failed');
        }
        const blob = await (clip ? readClip(response) : response.blob());
        if (signal.aborted) return;
        url = URL.createObjectURL(blob);
        setLoaded({ url, src: privateSource, signal, attempt });
      })
      .catch(error => {
        if (signal.aborted) return;
        setLoaded({
          src: privateSource, signal, attempt,
          error: error instanceof RangeError ? tooLarge : 'Could not load this private file.',
        });
      });
    return () => {
      owner.removeEventListener('abort', revoke);
      clear();
    };
  }, [privateSource, attempt, clip]);

  // An A → B → A change must not return a revoked URL from the first A.
  const current = loaded && !loaded.signal.aborted && loaded.src === privateSource &&
    loaded.attempt === attempt ? loaded : undefined;
  return {
    url: privateSource ? current?.url : (src ?? undefined),
    loading: !!privateSource && !current,
    error: current?.error,
    retry: () => retry(value => value + 1),
  };
}

export function useMediaSource(src?: string | null) {
  return useMediaRequest(src).url;
}
