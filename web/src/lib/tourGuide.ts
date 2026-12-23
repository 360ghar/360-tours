import { sceneLabel } from '@/lib/viewerMedia';
import { isOwnerMedia } from '@/lib/previewMedia';
import type { PublicTour } from '@/types';
import type { PublicScene } from '@/types';
import { API_BASE_URL } from '@/constants/config';
import { supabaseAuth } from '@/lib/supabaseAuth';
import { accountSignal } from '@/lib/accountStorage';
export function applyVariant(scene: PublicScene, key: string): PublicScene {
  const variant = scene.assets?.variants?.find(item => key && item.key === key);
  if (!variant?.url) return scene;
  return {
    ...scene,
    image_url: variant.url,
    thumbnail_url: null,
    vr_url: null,
    provenance: variant.provenance,
    verified_capture: false,
    assets: { coverage: scene.assets?.coverage },
  };
}
export async function readGuideResponse(response: Response, append: (text: string) => void) {
  if (!response.ok || !response.body) throw Error('Guide unavailable. Try again later.');
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let pending = '',
    answered = false;
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      pending = (pending + decoder.decode(value, { stream: true })).replace(/\r\n/g, '\n');
      const frames = pending.split('\n\n');
      pending = frames.pop()!;
      for (const frame of frames) {
        const event = frame.match(/^event: *(.+)$/m)?.[1];
        if (event === 'error') throw Error('The guide could not answer. Please retry.');
        if (event === 'done' && answered) return;
        if (event !== 'text_chunk') continue;
        const text = JSON.parse(frame.match(/^data: *(.+)$/m)?.[1] ?? '{}').text;
        if (typeof text === 'string' && text) {
          append(text);
          answered = true;
        }
      }
    }
    throw Error('The guide response was interrupted.');
  } finally {
    await reader.cancel().catch(() => undefined);
  }
}
export async function askGuide(
  question: string,
  language: string,
  room: string,
  property: number | null | undefined,
  signal: AbortSignal,
  append: (text: string) => void
) {
  const token = supabaseAuth.getTokens()?.access_token;
  const combined = AbortSignal.any([signal, accountSignal()]);
  const body = {
    message:
      'Answer in ' +
      language +
      ' about this tour. Room: ' +
      room.slice(0, 80) +
      '. ' +
      question.slice(0, 350),
    context: property == null ? undefined : { type: 'property', id: property },
  };
  const response = await fetch(API_BASE_URL + '/agent/' + (token ? 'chat' : 'chat-public'), {
    method: 'POST',
    redirect: 'error',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'text/event-stream',
      ...(token ? { Authorization: 'Bearer ' + token } : {}),
    },
    body: JSON.stringify(body),
    signal: combined,
  });
  await readGuideResponse(response, text => {
    if (!combined.aborted) append(text);
  });
}
export function presentURL(page: string, room: string) {
  const url = new URL(page);
  // Drop recipient tokens and search parameters before sharing with the display.
  url.search = '';
  url.hash = '';
  url.searchParams.set('scene', room);
  return url.href;
}
export function reelRooms(tour: PublicTour) {
  return tour.scenes
    .slice()
    .sort((a, b) => a.order_index - b.order_index)
    .flatMap(room => {
      const url = room.assets?.web?.url || room.image_url;
      if (!url || isOwnerMedia(url) || !/^https?:|^\//.test(url)) return [];
      return [{ url, title: room.title ?? tour.title, label: sceneLabel(room) }];
    })
    .slice(0, 10);
}
