import { it, expect } from 'vitest';
import { readGuideResponse, applyVariant } from '@/lib/tourGuide';
import { makeScene } from '@/test/fixtures';
it('handles split SSE and Hindi glyphs, skipping tool data', async () => {
  const bytes = new TextEncoder().encode(
    'event: tool_call_start\ndata: {"text":"private"}\n\nevent: text_chunk\r\ndata: {"text":"घर"}\r\n\r\nevent: done\ndata: {}\n\n'
  );
  const response = new Response(
    new ReadableStream({
      start(controller) {
        for (const n of bytes) controller.enqueue(new Uint8Array([n]));
        controller.close();
      },
    })
  );
  let text = '';
  await readGuideResponse(response, t => (text += t));
  expect(text).toBe('घर');
});
it('fails closed on truncated streams', async () => {
  await expect(
    readGuideResponse(new Response('event: text_chunk\ndata: {"text":"test"}\n\n'), () => {})
  ).rejects.toThrow(/interrupted/);
});
it('strips all original image assets and verification on variant change', () => {
  const scene = {
    ...makeScene(),
    verified_capture: true,
    assets: {
      depth_url: 'old',
      variants: [{ key: 'f', url: 'new', label: 'Furnished', provenance: 'ai_edited' as const }],
    },
  };
  expect(applyVariant(scene, 'f')).toMatchObject({
    verified_capture: false,
    image_url: 'new',
    provenance: 'ai_edited',
    thumbnail_url: null,
  });
  expect(applyVariant(scene, 'f').assets?.depth_url).toBeUndefined();
  expect(applyVariant(scene, '')).toBe(scene);
});
import { presentURL } from '@/lib/tourGuide';
import { reelRooms } from '@/lib/tourGuide';
import { makePublicScene, makePublicTour } from '@/test/fixtures';
it('presents just the public room without forwarding the share token', () => {
  expect(presentURL('https://test/view/a?share_code=recipient#frag', 'r')).toBe(
    'https://test/view/a?scene=r'
  );
});
it('orders public reel images and preserves synthetic imagery labels', () => {
  const scenes = [
    makePublicScene({ title: 'Exit', image_url: 'https://test/2', order_index: 1 }),
    makePublicScene({
      title: 'Hall',
      image_url: 'https://test/1',
      order_index: 0,
      provenance: 'ai_edited',
    }),
    makePublicScene({ title: 'Unpublished', image_url: 'blob:local', order_index: 2 }),
  ];
  expect(reelRooms(makePublicTour({ scenes }))).toEqual([
    { title: 'Hall', url: 'https://test/1', label: 'AI edited' },
    { title: 'Exit', url: 'https://test/2', label: null },
  ]);
});
