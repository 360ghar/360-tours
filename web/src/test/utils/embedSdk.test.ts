import { readFileSync } from 'node:fs';
import { afterEach, describe, expect, it } from 'vitest';

type Sdk = { create(target: Element, options: { tourId: string }): { iframe: HTMLIFrameElement } };

const source = readFileSync('public/embed.js', 'utf8');

function addScript(src: string): HTMLScriptElement {
  const script = document.createElement('script');
  script.type = 'text/plain'; // keep jsdom from loading it
  script.src = src;
  document.body.append(script);
  return script;
}

/** Run the SDK the way a browser does, with `current` as the running script. */
function iframeOrigin(current: HTMLScriptElement | null): string {
  Object.defineProperty(document, 'currentScript', { value: current, configurable: true });
  new Function(source)();
  const { Viewer360 } = window as unknown as { Viewer360: Sdk };
  const host = document.createElement('div');
  return new URL(Viewer360.create(host, { tourId: 't1' }).iframe.src).origin;
}

describe('embed.js base URL', () => {
  afterEach(() => {
    document.body.replaceChildren();
    Reflect.deleteProperty(document, 'currentScript');
  });

  it("uses its own script, not a later vendor's embed.js", () => {
    const own = addScript('https://tours.example/embed.js?v=1');
    addScript('https://other.example/x/embed.js');
    expect(iframeOrigin(own)).toBe('https://tours.example');
  });

  it('finds its script by name when the browser does not say which one runs', () => {
    addScript('https://tours.example/embed.js');
    expect(iframeOrigin(null)).toBe('https://tours.example');
  });
});
