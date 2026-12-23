import { describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, waitFor } from '../test-utils';
import { API_BASE_URL } from '@/constants/config';
import { HotspotContentModal } from '@/components/features/HotspotContentModal';
import { sanitizeHotspotHtml } from '@/components/features/hotspotHtmlSanitizer';
import type { Hotspot } from '@/types';

function makeCustomHotspot(html: string): Hotspot {
  return {
    id: 'hotspot-1',
    scene_id: 'scene-1',
    type: 'custom',
    position: { yaw: 0, pitch: 0 },
    target_scene_id: null,
    title: 'Custom content',
    description: null,
    icon: null,
    icon_name: null,
    icon_color: null,
    icon_size: 32,
    content: { html },
    custom_data: {},
    order_index: 0,
    is_active: true,
    created_at: '2026-07-01T00:00:00Z',
    updated_at: '2026-07-01T00:00:00Z',
  };
}

it('mutes private audio before autoplay when the preview resolves', async () => {
  const hotspot: Hotspot = {
    ...makeCustomHotspot(''),
    type: 'audio',
    content: { audio_url: API_BASE_URL + '/tours/t/preview/media/token', autoplay: true },
  };
  const playedMuted: boolean[] = [];
  vi.spyOn(HTMLMediaElement.prototype, 'play').mockImplementation(async function (this: HTMLMediaElement) {
    playedMuted.push(this.muted);
  });
  vi.spyOn(HTMLMediaElement.prototype, 'pause').mockImplementation(() => {});
  vi.stubGlobal('fetch', vi.fn(async () => new Response('clip')));
  vi.stubGlobal('URL', Object.assign(class extends URL {}, {
    createObjectURL: () => 'blob:clip',
    revokeObjectURL: vi.fn(),
  }));
  const props = { hotspot, open: true, onOpenChange: vi.fn() };
  const { rerender, unmount } = render(<HotspotContentModal {...props} muted />);
  try {
    expect(screen.getByText('Loading audio…')).toBeInTheDocument();
    await waitFor(() => expect(playedMuted).toEqual([true]));
    const player = document.querySelector('audio')!;
    expect(player.src).toBe('blob:clip');
    rerender(<HotspotContentModal {...props} muted={false} />);
    expect(player.muted).toBe(false);
  } finally {
    unmount();
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
  }
});

it('starts each audio source paused with a fresh timeline while preserving mute', () => {
  const track = (name: string): Hotspot => ({
    ...makeCustomHotspot(''),
    type: 'audio',
    content: { audio_url: 'https://example.org/' + name + '.mp3' },
  });
  const pause = vi.spyOn(HTMLMediaElement.prototype, 'pause').mockImplementation(() => {});
  const props = { open: true, onOpenChange: vi.fn() };
  const { rerender, unmount } = render(<HotspotContentModal {...props} hotspot={track('first')} />);
  try {
    const first = document.querySelector('audio')!;
    Object.defineProperty(first, 'duration', { value: 135 });
    first.currentTime = 62;
    fireEvent.loadedMetadata(first);
    fireEvent.timeUpdate(first);
    fireEvent.play(first);
    fireEvent.click(screen.getByRole('button', { name: 'Mute audio' }));
    expect(screen.getByText('1:02')).toBeVisible();
    expect(screen.getByText('2:15')).toBeVisible();
    expect(screen.getByRole('button', { name: 'Pause audio' })).toBeVisible();

    rerender(<HotspotContentModal {...props} hotspot={track('second')} />);
    expect(pause.mock.instances).toContain(first);
    expect(screen.getByRole('button', { name: 'Play audio' })).toBeVisible();
    expect(screen.getAllByText('0:00')).toHaveLength(2);
    expect(screen.getByRole('slider')).toHaveValue('0');
    expect(document.querySelector('audio')!.muted).toBe(true);
  } finally {
    unmount();
    vi.restoreAllMocks();
  }
});

describe('HotspotContentModal HTML sanitization', () => {
  it('removes unsafe HTML while preserving basic rich text, links, and images', () => {
    const sanitized = sanitizeHotspotHtml(`
      <p onclick="alert(1)">Hello <strong>there</strong></p>
      <a href="javascript:alert(1)" target="_blank">bad link</a>
      <a href="https://example.com/tour" target="_self">safe link</a>
      <img src="data:image/svg+xml;base64,PHN2Zy8+" onerror="alert(1)" alt="bad" />
      <img src="https://example.com/photo.jpg" width="640" height="480" alt="Photo" />
      <script>alert(1)</script>
      <iframe src="https://example.com"></iframe>
    `);

    const document = new DOMParser().parseFromString(sanitized, 'text/html');
    expect(document.querySelector('script')).toBeNull();
    expect(document.querySelector('iframe')).toBeNull();
    expect(document.querySelector('[onclick]')).toBeNull();
    expect(document.querySelector('[onerror]')).toBeNull();
    expect(document.querySelector('strong')?.textContent).toBe('there');

    const links = document.querySelectorAll('a');
    expect(links[0]?.hasAttribute('href')).toBe(false);
    expect(links[1]?.getAttribute('href')).toBe('https://example.com/tour');
    expect(links[1]?.getAttribute('target')).toBe('_blank');
    expect(links[1]?.getAttribute('rel')).toBe('noopener noreferrer');

    const images = document.querySelectorAll('img');
    expect(images).toHaveLength(1);
    expect(images[0]?.getAttribute('src')).toBe('https://example.com/photo.jpg');
    expect(images[0]?.getAttribute('loading')).toBe('lazy');
  });

  it('wraps sanitized hotspot HTML in a CSP-protected iframe srcDoc', () => {
    render(
      <HotspotContentModal
        hotspot={makeCustomHotspot('<p>Safe</p><script>alert(1)</script>')}
        open
        onOpenChange={vi.fn()}
      />
    );

    const iframe = screen.getByTitle('Hotspot content');
    const srcDoc = iframe.getAttribute('srcdoc') || '';

    expect(iframe).toHaveAttribute('sandbox', 'allow-popups');
    expect(iframe).toHaveAttribute('referrerpolicy', 'no-referrer');
    expect(srcDoc).toContain('Content-Security-Policy');
    expect(srcDoc).toContain('<p>Safe</p>');
    expect(srcDoc).not.toContain('<script>');
  });
});
