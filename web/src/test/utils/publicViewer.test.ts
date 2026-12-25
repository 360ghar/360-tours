import * as fc from 'fast-check';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { SAFE_LINK_PROTOCOLS } from '@/utils/hotspotValidation';
import { openHotspotLink } from '@/utils/publicViewer';

const open = vi.fn<typeof window.open>(() => null);

beforeEach(() => {
  open.mockClear();
  vi.stubGlobal('open', open);
});
afterEach(() => vi.unstubAllGlobals());

describe('openHotspotLink', () => {
  it('opens a new tab without an opener', () => {
    expect(openHotspotLink('https://example.com/a', '_blank')).toBe(true);
    expect(open).toHaveBeenCalledWith('https://example.com/a', '_blank', 'noopener,noreferrer');
  });

  it('still opens an old stored link that has no scheme, relative to the page', () => {
    expect(openHotspotLink('/contact', '_self')).toBe(true);
    expect(open).toHaveBeenCalledWith(
      new URL('/contact', window.location.href).href,
      '_self',
      undefined
    );
  });

  it('opens a link only when the editor would accept its scheme', async () => {
    const scheme = fc.oneof(
      fc.constantFrom('http', 'https', 'mailto', 'tel', 'HTTPS'),
      fc.constantFrom('javascript', 'JaVaScRiPt', 'data', 'vbscript', 'blob', 'file', 'ftp'),
      fc.stringMatching(/^[a-z][a-z0-9+.-]{0,8}$/)
    );
    await fc.assert(
      fc.property(scheme, fc.constantFrom('', ' ', '\n'), (name, lead) => {
        open.mockClear();
        const allowed = SAFE_LINK_PROTOCOLS.includes(`${name.toLowerCase()}:`);
        expect(openHotspotLink(`${lead}${name}://example.com/a`, '_blank')).toBe(allowed);
        expect(open).toHaveBeenCalledTimes(allowed ? 1 : 0);
      })
    );
  });
});
