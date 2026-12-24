// Prerender public documents from the same catalogue as the router.
import { HOME, guides, catalogue, guideSchema } from '../src/content/library.ts';
import { homeMarkup, guideMarkup } from '../src/content/libraryMarkup.ts';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  BEST_PAGES,
  SITE_NAME,
  SITE_ORIGIN,
  bestPageJsonLd,
  pageUrl,
} from '../src/content/bestPages.ts';
import { escapeHtml, renderBestPageArticle } from '../src/content/bestPageMarkup.ts';

const here = dirname(fileURLToPath(import.meta.url));
const DIST_DIR = process.env.DIST_DIR ?? resolve(here, '..', 'dist');
const ROOT_PLACEHOLDER = '<div id="root"></div>';
const OG_IMAGE = `${SITE_ORIGIN}/og-image-home.jpg`;

const esc = escapeHtml;

/** JSON for a <script>: escape < and > so the text cannot close the tag. */
function jsonForScript(value) {
  return JSON.stringify(value).replace(/</g, '\\u003c').replace(/>/g, '\\u003e');
}

/** Remove the shell's shared SEO tags. Each page writes its own. */
function stripSharedHead(html) {
  return html
    .replace(/<title>[^<]*<\/title>\s*/g, '')
    .replace(/<meta\s+name="description"[^>]*>\s*/g, '')
    .replace(/<meta\s+(?:property|name)="(?:og|twitter):[^"]*"[^>]*>\s*/g, '')
    .replace(/<link\s+rel="canonical"[^>]*>\s*/g, '');
}

function pageHeadTags(page, blocks = bestPageJsonLd(page)) {
  const url = pageUrl(page);
  const title = `${page.term} | ${SITE_NAME}`;
  const jsonLd = blocks.map(
    block =>
      `<script id="structured-data-${block.type}" type="application/ld+json">${jsonForScript({
        '@context': 'https://schema.org',
        '@type': block.type,
        ...block.data,
      })}</script>`
  );
  return [
    `<title>${esc(title)}</title>`,
    `<meta name="description" content="${esc(page.description)}" />`,
    `<meta name="robots" content="index, follow" />`,
    `<link rel="canonical" href="${esc(url)}" />`,
    `<meta property="og:title" content="${esc(title)}" />`,
    `<meta property="og:description" content="${esc(page.description)}" />`,
    `<meta property="og:type" content="website" />`,
    `<meta property="og:url" content="${esc(url)}" />`,
    `<meta property="og:site_name" content="${esc(SITE_NAME)}" />`,
    `<meta property="og:image" content="${esc(OG_IMAGE)}" />`,
    `<meta property="og:image:alt" content="${esc(title)}" />`,
    `<meta name="twitter:card" content="summary_large_image" />`,
    `<meta name="twitter:title" content="${esc(title)}" />`,
    `<meta name="twitter:description" content="${esc(page.description)}" />`,
    `<meta name="twitter:image" content="${esc(OG_IMAGE)}" />`,
    ...jsonLd,
  ].join('\n    ');
}

/** Body markup comes from the same renderer as the React page. */
function pageBodyHtml(page) {
  // Same DOM as BestPage.tsx: the React wrapper <div> around the article.
  return `<div id="root"><div>${renderBestPageArticle(page)}</div></div>`;
}

function renderPage(page, shell, body, blocks) {
  const stripped = stripSharedHead(shell);
  const headEnd = stripped.indexOf('</head>');
  if (headEnd === -1) throw new Error('dist/index.html has no </head>.');
  if (!stripped.includes(ROOT_PLACEHOLDER)) {
    throw new Error(`dist/index.html has no ${ROOT_PLACEHOLDER}; the React root changed.`);
  }
  const withHead = `${stripped.slice(0, headEnd)}    ${pageHeadTags(page, blocks)}\n  ${stripped.slice(headEnd)}`;
  // Function replacement: the body text contains "$" (prices), which a string replacement would treat as a pattern.
  return withHead.replace(ROOT_PLACEHOLDER, () => body ?? pageBodyHtml(page));
}

function main() {
  const indexPath = resolve(DIST_DIR, 'index.html');
  if (!existsSync(indexPath)) {
    throw new Error(`${indexPath} not found. Run "vite build" first.`);
  }
  const shell = readFileSync(indexPath, 'utf-8');

  writeFileSync(
    resolve(DIST_DIR, 'app-shell.html'),
    stripSharedHead(shell)
      .replace(/<script id="structured-data-[^"]+"[^>]*>.*?<\/script>/gs, '')
      .replace('</head>', '<title>360 Tours</title></head>')
  );
  const root = markup => '<div id="root"><main>' + markup + '</main></div>';
  for (const guide of guides) {
    const page = { slug: guide.slug, term: guide.title, description: guide.answer };
    writeFileSync(
      resolve(DIST_DIR, guide.slug + '.html'),
      renderPage(page, shell, root(guideMarkup(guide)), [guideSchema(guide)])
    );
  }
  const home = { slug: '', term: HOME.title, description: HOME.description };
  writeFileSync(indexPath, renderPage(home, shell, root(homeMarkup()), []));
  const paths = ['', ...catalogue.map(item => item.slug)];
  if (new Set(paths).size !== paths.length) throw new Error('Duplicate public URL');
  const entries = paths.map(path => '  <url><loc>' + SITE_ORIGIN + '/' + path + '</loc></url>');
  writeFileSync(
    resolve(DIST_DIR, 'sitemap.xml'),
    [
      '<?xml version="1.0" encoding="UTF-8"?>',
      '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
      ...entries,
      '</urlset>',
      '',
    ].join('\n')
  );
  const links = catalogue.map(
    item =>
      '- [' +
      item.title +
      '](' +
      SITE_ORIGIN +
      '/' +
      item.slug +
      ')' +
      (BEST_PAGES.find(page => page.slug === item.slug)?.products.some(
        product => product.name === SITE_NAME
      )
        ? ' — includes 360 Tours'
        : '')
  );
  writeFileSync(
    resolve(DIST_DIR, 'llms.txt'),
    [
      '# 360 Tours by 360Ghar',
      '',
      '> ' + HOME.description,
      '',
      '[Home](' + SITE_ORIGIN + '/)',
      '',
      ...links,
      '',
    ].join('\n')
  );

  for (const page of BEST_PAGES) {
    const html = renderPage(page, shell);
    // Self-check: the exact term must be in the title and the H1.
    const term = esc(page.term);
    if (
      !html.includes(`<title>${term} | ${esc(SITE_NAME)}</title>`) ||
      !html.includes(`>${term}</h1>`)
    ) {
      throw new Error(`/${page.slug}: term missing from <title> or <h1>.`);
    }
    // Flat file (dist/<slug>.html), not dist/<slug>/index.html: Netlify 301s
    // /<slug> to /<slug>/ for a directory index, but serves /<slug> with 200 for a .html file.
    writeFileSync(resolve(DIST_DIR, `${page.slug}.html`), html);
    console.log(`prerendered /${page.slug}`);
  }
}

main();
