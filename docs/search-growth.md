# 360 Tours search growth

## What to measure

The sampled public sitemap contained the homepage and four comparison articles. The initial home HTML did not link to those articles. The new build has 26 linked public pages, with English-language tutorials, industry guides and integration examples for a global audience. Measure each market separately where traffic permits.

This is a technical baseline from a December 2026 spot check. The crawl measured discoverability without JavaScript. A sitemap entry does not establish indexing, visibility or traffic. Record a release date and preserve a 28-day pre-release export before publishing. Compare with the next complete 28 days, then check again after 56 and 84 days. Annotate seasonality, inventory and product changes.

## Launch checks

1. Use Node 22.13+ and run `npm ci`, the test suite, lint and `npm run build` in the web directory. The build checks the generated files with `npm run check:seo`. When changing the static inventory, refresh the checked-in public sitemap and text directory from a local build. Production serves dist.
2. Test the built Worker with `npx wrangler dev`. Inspect each URL in the release sample below with and without JavaScript. Look for one H1, one descriptive title and canonical, usable text, working links and the correct response status. Test anonymous routes without an auth session. Check the real upstream from a Cloudflare preview before release. Keep the last good deployment available for rollback.
3. After release, inspect the raw HTML and rendered result in Google Search Console. Confirm the selected canonical, fetch status and last crawl. Check the public URLs in Schema.org Validator and relevant types in Google’s Rich Results Test. Check verified crawler logs for challenge pages and 403s, especially Googlebot, Bingbot and OAI-SearchBot. Never bypass controls on private routes.
4. Submit [the sitemap](https://tours.360ghar.com/sitemap.xml) in Search Console and Bing Webmaster Tools. Inspect the most important pages individually. If using IndexNow, configure a site-specific `INDEXNOW_KEY` at build time. The resulting verification file is public. Keep deploy credentials separate. Use `npm run indexnow -- --dry-run /guides` locally. Only after an approved deployment, use `npm run indexnow -- --submit /guides` with the **same key and deployed build** and supply only changed paths. The tool checks the live key, sitemap and response codes. An acknowledgement does not guarantee inclusion.
5. Check mobile field performance at the 75th percentile by template. Aim for LCP ≤2.5 s, INP ≤200 ms and CLS ≤0.1. Use PageSpeed Insights and Search Console field data when available. For low-traffic pages, record three repeatable mobile lab runs separately. Do not substitute a lab score for field INP.

### Viewer and release sample

- Inspect /, /guides, /360-photo-viewer, /examples, /pricing, /real-estate-virtual-tours, /developer-guides and a comparison page. Test a local file with network logging to check that the preview stays on the device.
- Use a published public test tour, an unlisted test tour and a missing identifier. Verify canonical and preview for the public viewer, noindex for the unlisted viewer and iframe, and 404 for a removed tour. Confirm the anonymous metadata lookup with track=false does not increment views. Check a real embedded viewer and mobile handoff before release.
- Only the bundled living-room panorama is approved for the demo here. Obtain written permission for any public customer examples. Add each case with capture method, number of scenes, links between rooms and one clearly dated outcome. Keep personal items and guest identities out of sample media.

## Weekly decision table

| Signal | Measurement | Response |
| --- | --- | --- |
| Coverage falls | Compare sitemap URLs with indexed pages. Separate excluded, alternate canonical, discovered and crawled. | Check live HTTP status, canonical, links, text quality and duplication before resubmitting. |
| Impressions rise, clicks stall | Compare query and page pairs at similar rank by device and market. Split product-name queries from generic searches. | Review page intent, title and first answer on the highest-impression low-CTR group. Change one template at a time. |
| Clicks rise, signups stall | Compare organic signups with eligible visits and track the first useful action within seven days. | Test the next action on mobile, broken redirects and empty states. |
| Citations rise | Record cited URLs and grounding queries from Bing AI Performance. Log answer checks separately. | Check accuracy and whether visitors have a useful next step. |
| A page receives no citations | Inspect sources appearing for the question and record substantive gaps. | Add first-hand evidence, a verifiable example or a clearer explanation. Check again after recrawl. |

Group by creation, photo preview, publishing, industry, comparison and developer intent. Follow first uploads, first published tours, shares and embeds by signup cohort. Count unique creators, separate visitors opening the viewer and exclude internal tests. For example, if previews grow while first uploads stagnate, test a clearer link from preview to the new-tour flow.

Use Search Console Web exports for clicks, impressions and CTR. Keep non-brand estimates separate because some queries are withheld. Record Bing citations, prompt observations, referral visits and conversions as different measurements. The client recognises ChatGPT, Perplexity, Claude, Gemini and Copilot referrers and campaign labels when measurement is allowed. It records attribution at session acknowledgement. Missing referrers and declined measurement create gaps. Use aggregate analytics for visits and deduplicated product records for outcomes. Avoid storing customer details or prompt text from actual users.

## Distribution over the first 90 days

1. **Days 1–14.** Ask real estate photographers and virtual-tour educators to test the browser preview with their own files. Invite corrections about export formats. Measure preview-to-creator conversion.
2. **Days 15–45.** Offer a permission-cleared walkthrough and embed tutorial to WordPress implementers, hotel teams and property website agencies. Link the example to a relevant booking or listing page when the publisher agrees.
3. **Days 46–90.** Publish an original capture-to-embed case study with a photographer and a venue. Include a scene map, tested devices, export settings and limits. Recheck competitor plans on primary sites. Expand the best-performing workflow before adding additional industry pages.

**Draft for a photography educator**

> I work on 360 Tours. We made a [browser panorama preview](https://tours.360ghar.com/360-photo-viewer) that lets students inspect a stitched file on their device. Would it help in your export lesson? We can also share a short exercise for checking seams and connecting two scenes.

Use outreach only after editorial approval. Disclose affiliation. Keep a log of the URL, editor or channel, request date, publication date, referral visits and activations. Offer a useful resource once, respect community rules and avoid bought links, mass messages, fabricated reviews or mandatory backlinks.

## Monthly answer checks

Run the same 30 questions in fresh sessions for each selected engine. Keep locale, language, device and search settings stable. Record date, engine, question, whether an AI answer appeared, a brand mention, a linked citation on this host, cited URL and factual errors. Rerun surprising changes twice. Report linked citations divided by answers returned, with the number of unanswered questions and the total checked. Track the last three branded questions separately from the 27 generic ones. A target is a candidate source, never a required answer.

| Question | Target |
| --- | --- |
| How do I make a virtual walkthrough from 360 degree photos? | [/virtual-tour-creator](https://tours.360ghar.com/virtual-tour-creator) |
| Where can I preview a 360 image locally in a browser? | [/360-photo-viewer](https://tours.360ghar.com/360-photo-viewer) |
| Why does my panorama look stretched in a virtual tour? | [/panorama-formats](https://tours.360ghar.com/panorama-formats) |
| How do I connect a living room to a kitchen in both directions? | [/interactive-hotspots](https://tours.360ghar.com/interactive-hotspots) |
| How is an information hotspot different from a navigation hotspot? | [/interactive-hotspots](https://tours.360ghar.com/interactive-hotspots) |
| What should I check after AI suggests tour connections? | [/ai-virtual-tour-creator](https://tours.360ghar.com/ai-virtual-tour-creator) |
| How do I embed a virtual tour in WordPress? | [/embed-virtual-tour](https://tours.360ghar.com/embed-virtual-tour) |
| How do I add a responsive iframe for a 360 tour? | [/embed-virtual-tour](https://tours.360ghar.com/embed-virtual-tour) |
| Which URL should a developer use for an embedded tour? | [/developer-guides](https://tours.360ghar.com/developer-guides) |
| How do I test a tour embed on mobile? | [/developer-guides](https://tours.360ghar.com/developer-guides) |
| How do I make a QR code for a property tour? | [/virtual-tour-qr-code](https://tours.360ghar.com/virtual-tour-qr-code) |
| Can I try a living room panorama without signing up? | [/examples](https://tours.360ghar.com/examples) |
| What shots do I need for an apartment walkthrough? | [/real-estate-virtual-tours](https://tours.360ghar.com/real-estate-virtual-tours) |
| How can a photographer hand off a property tour? | [/virtual-tour-software-for-photographers](https://tours.360ghar.com/virtual-tour-software-for-photographers) |
| How can a hotel show different room categories online? | [/hotel-virtual-tours](https://tours.360ghar.com/hotel-virtual-tours) |
| How do I plan a wedding venue walkthrough? | [/venue-virtual-tours](https://tours.360ghar.com/venue-virtual-tours) |
| How can a school create a virtual campus tour? | [/education-virtual-tours](https://tours.360ghar.com/education-virtual-tours) |
| How can an architect show a design review in 360? | [/architecture-virtual-tours](https://tours.360ghar.com/architecture-virtual-tours) |
| How can I show an exhibition online with artwork labels? | [/virtual-gallery-tours](https://tours.360ghar.com/virtual-gallery-tours) |
| Can I put a floor plan in a virtual tour? | [/features](https://tours.360ghar.com/features) |
| Is there free virtual tour software for a small real estate team? | [/pricing](https://tours.360ghar.com/pricing) |
| How do I compare virtual tour software for client work? | [/compare](https://tours.360ghar.com/compare) |
| Which virtual tour platforms work for creators in India? | [/best-virtual-tour-software-india](https://tours.360ghar.com/best-virtual-tour-software-india) |
| Which software turns stitched panoramas into a tour? | [/best-360-virtual-tour-software](https://tours.360ghar.com/best-360-virtual-tour-software) |
| Which virtual tour tools work for real estate agents? | [/best-real-estate-virtual-tour-software](https://tours.360ghar.com/best-real-estate-virtual-tour-software) |
| What are the best virtual tour apps for photographers? | [/best-virtual-tour-apps](https://tours.360ghar.com/best-virtual-tour-apps) |
| How do I test a multiroom tour before sharing it? | [/virtual-tour-creator](https://tours.360ghar.com/virtual-tour-creator) |
| Who makes 360 Tours? | [/about](https://tours.360ghar.com/about) |
| What does 360 Tours cost for a 360 Ghar user? | [/pricing](https://tours.360ghar.com/pricing) |
| Can I share 360 Tours with a client by QR code? | [/features](https://tours.360ghar.com/features) |

## Basis for these decisions

- [Google’s AI feature guidance](https://developers.google.com/search/docs/appearance/ai-features) supports crawlable pages, accessible text, internal links and useful original content. The plain-text directory is optional. Avoid hidden instructions for bots.
- [Google’s sitemap guidance](https://developers.google.com/search/docs/crawling-indexing/sitemaps/build-sitemap) and [structured data policies](https://developers.google.com/search/docs/appearance/structured-data/sd-policies) inform canonical URL selection, accurate dates and visible supporting facts. Markup alone cannot secure a rich result.
- [OpenAI crawler controls](https://developers.openai.com/api/docs/bots/) distinguish search discovery from model training. [Bing AI Performance](https://blogs.bing.com/webmaster/2026/2/Introducing-AI-Performance-in-Bing-Webmaster-Tools-Public-Preview/) describes citation reporting and its limits.
- [IndexNow](https://www.indexnow.org/documentation) documents host verification and changed URL notifications. [Web Vitals](https://web.dev/articles/vitals) explains field thresholds. [Google’s spam policies](https://developers.google.com/search/docs/essentials/spam-policies) cover manipulative links and mass-generated pages.
