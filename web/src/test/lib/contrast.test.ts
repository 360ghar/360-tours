import { readFileSync } from 'node:fs';
import { expect, it } from 'vitest';

const css = readFileSync('src/index.css', 'utf8');
const tokens = (selector: string) =>
  Object.fromEntries(
    [...css.split(`\n${selector} {`)[1].split('\n}')[0].matchAll(/(--[\w-]+):\s*(#\w{6})/g)].map(
      m => [m[1], m[2]]
    )
  );
const light = tokens(':root');
const themes = { light, dark: { ...light, ...tokens('.dark') } };

const luminance = (hex: string) =>
  [1, 3, 5]
    .map(i => parseInt(hex.slice(i, i + 2), 16) / 255)
    .map(c => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4))
    .reduce((sum, c, i) => sum + c * [0.2126, 0.7152, 0.0722][i], 0);
const contrast = (a: string, b: string) => {
  const [low, high] = [luminance(a), luminance(b)].sort((x, y) => x - y);
  return (high + 0.05) / (low + 0.05);
};

it.each([
  ['--color-text-muted', '--color-background'],
  ['--color-text-muted', '--color-surface'],
  ['--color-text-muted', '--color-surface-elevated'],
  ['--color-success-700', '--color-success-50'],
])('%s on %s reads at WCAG AA in both themes', (text, paper) => {
  for (const theme of Object.values(themes))
    expect(contrast(theme[text], theme[paper])).toBeGreaterThanOrEqual(4.5);
});
