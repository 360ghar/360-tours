import { useEffect, useRef, useState } from 'react';
import { toursApi } from '@/api/tours';

import { accountSignal } from '@/lib/accountStorage';

import { reelRooms } from '@/lib/tourGuide';
async function render(tour: string, signal: AbortSignal) {
  const publication = await toursApi.getPublicTour(tour, { track: false });
  const rooms = reelRooms(publication);
  if (!rooms.length) throw Error();
  const canvas = document.createElement('canvas');
  canvas.width = 720;
  canvas.height = 1280;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw Error();
  const stream = canvas.captureStream(24);
  try {
    const recorder = new MediaRecorder(stream, {
      mimeType: 'video/mp4',
      videoBitsPerSecond: 2800000,
    });
    const clips: Blob[] = [];
    recorder.ondataavailable = e => {
      if (e.data.size) clips.push(e.data);
    };
    const done = new Promise<boolean>(resolve => {
      recorder.onstop = () => resolve(true);
      recorder.onerror = () => resolve(false);
    });
    for (const room of rooms) {
      signal.throwIfAborted();
      const response = await fetch(room.url, { signal, credentials: 'omit', redirect: 'error' });
      if (!response.ok) throw Error();
      const bitmap = await createImageBitmap(await response.blob());
      try {
        signal.throwIfAborted();
        if (!clips.length && recorder.state === 'inactive') recorder.start();
        const start = performance.now();
        let t = 0;
        do {
          signal.throwIfAborted();
          const width = Math.min(bitmap.width, (bitmap.height * canvas.width) / canvas.height);
          const x = (bitmap.width - width) * (0.35 + 0.3 * t);
          ctx.drawImage(bitmap, x, 0, width, bitmap.height, 0, 0, 720, 1280);
          ctx.fillStyle = 'rgba(0,0,0,0.75)';
          ctx.fillRect(0, 1080, 720, 200);
          ctx.fillStyle = 'white';
          ctx.font = 'bold 38px sans-serif';
          ctx.fillText(room.title, 36, 1150, 648);
          ctx.font = '26px sans-serif';
          ctx.fillText(room.label ?? '360° tour', 36, 1210, 648);
          await new Promise(resolve => setTimeout(resolve, 40));
          t = (performance.now() - start) / 2500;
        } while (t < 1);
      } finally {
        bitmap.close();
      }
    }
    recorder.stop();
    if (!(await done) || !clips.length) throw Error();
    const latest = await toursApi.getPublicTour(tour, { track: false });
    if (
      latest.release_generation !== publication.release_generation ||
      JSON.stringify(reelRooms(latest)) !== JSON.stringify(rooms)
    )
      throw Error();
    signal.throwIfAborted();
    return new Blob(clips, { type: 'video/mp4' });
  } finally {
    stream.getTracks().forEach(track => track.stop());
  }
}
export function RoomReel({ tour }: { tour: string }) {
  const [status, setStatus] = useState('');
  const [url, setURL] = useState('');
  const job = useRef<AbortController | null>(null);
  useEffect(() => () => job.current?.abort(), [tour]);
  useEffect(
    () => () => {
      if (url) URL.revokeObjectURL(url);
    },
    [url]
  );
  if (
    typeof MediaRecorder === 'undefined' ||
    !MediaRecorder.isTypeSupported?.('video/mp4') ||
    !HTMLCanvasElement.prototype.captureStream ||
    typeof createImageBitmap === 'undefined'
  )
    return null;
  async function create() {
    const task = new AbortController();
    job.current = task;
    setStatus('Recording…');
    const signal = AbortSignal.any([task.signal, accountSignal()]);
    try {
      const blob = await render(tour, signal);
      if (!signal.aborted) {
        setURL(URL.createObjectURL(blob));
        setStatus('');
      }
    } catch {
      if (!signal.aborted)
        setStatus('Could not record this tour. Check public media access and retry.');
    } finally {
      job.current = null;
    }
  }
  return (
    <div className="space-y-1 text-sm">
      {url ? (
        <a download="tour.mp4" href={url} className="underline">
          Download MP4
        </a>
      ) : (
        <button
          type="button"
          className="underline"
          onClick={() => {
            if (job.current) {
              job.current.abort();
              setStatus('');
            } else void create();
          }}
        >
          {status === 'Recording…' ? 'Cancel recording' : 'Make MP4 reel'}
        </button>
      )}
      <p>{status} Uses the first ten public rooms. Downloaded copies survive unpublishing.</p>
    </div>
  );
}
