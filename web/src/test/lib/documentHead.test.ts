import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { expect, it } from 'vitest';

// Scripts wait for every style sheet above them. A slow font host then keeps the
// page, an embedded tour included, blank until it answers.
it('does not make the page wait for a style sheet of another host', () => {
  const page = new DOMParser().parseFromString(
    readFileSync(resolve(import.meta.dirname, '../../../index.html'), 'utf8'),
    'text/html'
  );
  const outside = [...page.querySelectorAll('link[rel="stylesheet"][href^="http"]')];
  expect(outside).toHaveLength(1);
  for (const link of outside) {
    expect(link.getAttribute('media')).toBe('print');
    expect(link.getAttribute('onload')).toBe("this.media = 'all'");
  }
});
