// Fail the build when a page starts to download code that it does not use.
// Counts the gzip bytes of the JavaScript that a page needs before it can render.
import { readFileSync, readdirSync } from 'node:fs';
import { gzipSync } from 'node:zlib';

const dist = process.env.DIST_DIR ?? 'dist';
const kb = 1024;
const budgets = {
  index: 325 * kb,
  DashboardPage: 340 * kb,
  // Without the panorama viewer, which follows while the tour is requested.
  PublicTourPage: 410 * kb,
  EmbedTourPage: 380 * kb,
  PanoramaViewer: 550 * kb,
};

const files = readdirSync(`${dist}/assets`).filter(name => name.endsWith('.js'));
const read = name => readFileSync(`${dist}/assets/${name}`, 'utf8');

/** The chunk and every chunk that it imports statically. */
function closure(name, found = new Set()) {
  if (found.has(name)) return found;
  found.add(name);
  for (const [, next] of read(name).matchAll(/(?:from|import)\s*["']\.\/([\w.-]+\.js)["']/g)) {
    closure(next, found);
  }
  return found;
}

const entry = readFileSync(`${dist}/index.html`, 'utf8').match(/src="\/assets\/([^"]+\.js)"/)[1];
let failed = false;
for (const [page, budget] of Object.entries(budgets)) {
  const chunk =
    page === 'index' ? entry : files.find(name => new RegExp(`^${page}-.{8}\\.js$`).test(name));
  if (!chunk) throw new Error(`No chunk for ${page}: update scripts/check-bundle.mjs`);
  const needed = closure(chunk, closure(entry));
  const size = [...needed].reduce((sum, name) => sum + gzipSync(read(name)).length, 0);
  const text = `${page}: ${Math.round(size / kb)} KB of JavaScript (limit ${budget / kb} KB)`;
  if (size > budget) failed = true;
  console.log(size > budget ? `FAIL ${text}` : `OK ${text}`);
}
if (failed) process.exit(1);
