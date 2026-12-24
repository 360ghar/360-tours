import { escapeHtml as e } from './bestPageMarkup.ts';
import { catalogue, HOME, type Guide } from './library.ts';

export function directory(group?: string) {
  const groups = [...new Set(catalogue.map(item => item.group))];
  return (
    '<nav aria-label="Tour resources" class="grid gap-9 sm:grid-cols-2">' +
    groups
      .filter(g => !group || group === g)
      .map(
        g =>
          '<section><h2 class="landing-headline text-xl mb-3">' +
          e(g) +
          '</h2><ul class="space-y-3">' +
          catalogue
            .filter(item => item.group === g)
            .map(
              item =>
                '<li><a class="underline underline-offset-4" href="/' +
                item.slug +
                '">' +
                e(item.title) +
                '</a></li>'
            )
            .join('') +
          '</ul></section>'
      )
      .join('') +
    '</nav>'
  );
}

export const preview =
  '<img class="w-full rounded-2xl" src="/demo/living-room-panorama.webp" alt="Living room panorama in a flat equirectangular projection" width="1774" height="887">';
const start = '<a class="landing-btn-primary" href="/register">Get started</a>';
const article =
  '<article class="mx-auto w-full max-w-[940px] px-6 py-24 space-y-9 text-[var(--landing-text-hero)]">';
const h1 = '<h1 class="landing-headline text-[clamp(2.4rem,6vw,4.5rem)]">';

export function homeMarkup() {
  return (
    article +
    h1 +
    HOME.headline +
    '</h1><p class="landing-body text-xl">' +
    e(HOME.description) +
    '</p>' +
    start +
    preview +
    '<h2 id="features">How does 360 Tours work?</h2><p>Upload a panorama for each viewpoint. Review AI suggestions where available, set the opening view and link scenes with hotspots. Preview the route before publishing.</p>' +
    '<h2 id="pricing">How much does it cost?</h2><p>Public viewing is free. Some creation steps require credits and your consent. File size and format limits apply.</p>' +
    directory() +
    '</article>'
  );
}

export function guideParts(page: Guide) {
  const next = catalogue.find(item => item.slug === page.next)!;
  const example = ['examples', '360-photo-viewer'].includes(page.slug);
  const header =
    '<nav aria-label="Breadcrumb"><a href="/?view=inside">360 Tours</a> / ' +
    (page.slug === 'guides' ? 'Guides' : '<a href="/guides">Guides</a>') +
    '</nav>' +
    '<header><p class="landing-eyebrow mb-4">' +
    e(page.group) +
    '</p>' +
    h1 +
    e(page.title) +
    '</h1><p class="landing-body text-xl mt-5">' +
    e(page.answer) +
    '</p></header>';
  const details =
    page.sections
      .map(
        ([heading, body]) =>
          '<section><h2 class="landing-headline text-2xl mb-3">' +
          e(heading) +
          '</h2><p class="landing-body text-lg">' +
          e(body) +
          '</p></section>'
      )
      .join('') +
    (page.slug === 'developer-guides'
      ? '<pre class="overflow-x-auto rounded-xl bg-black text-white p-5"><code>' +
        e(
          '<iframe src="https://tours.360ghar.com/embed/TOUR_ID"\n  title="Apartment walkthrough" width="100%" height="500"\n  loading="lazy" allow="fullscreen; xr-spatial-tracking; accelerometer; gyroscope"\n  sandbox="allow-scripts allow-same-origin allow-popups allow-forms"\n  referrerpolicy="strict-origin-when-cross-origin"></iframe>'
        ) +
        '</code></pre><p>Replace TOUR_ID with the published identifier.</p>'
      : '') +
    (page.slug === 'guides'
      ? directory()
      : page.slug === 'compare'
        ? directory('Comparisons')
        : '') +
    '<div class="flex flex-wrap gap-6 items-center">' +
    start +
    '<a class="underline" href="/' +
    next.slug +
    '">' +
    e(next.title) +
    ' →</a></div>' +
    '<p class="landing-body text-sm">Published by <a class="underline" href="https://360ghar.com/">360Ghar</a> · <a class="underline" href="/guides">All guides</a></p>';
  return { header, details, example };
}

export function guideMarkup(page: Guide) {
  const { header, details, example } = guideParts(page);
  return article + header + (example ? preview : '') + details + '</article>';
}
