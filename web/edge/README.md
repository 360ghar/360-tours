# Serve a released tour on a verified hostname

This optional Worker handles only HTTPS GET requests to `/view/{tour-id}`. The main app Worker and its routes stay separate. This configuration has no public route or preview. It does not issue certificates or add DNS records.

## Before activation

1. The operator provisions a custom hostname and TLS in the approved Cloudflare for SaaS zone. The owner keeps the exact verification TXT record shown in the domain form.
2. The operator configures the API with `TOUR_HOST_PROVIDER=cloudflare`, the zone ID in `TOUR_HOST_ZONE_ID` and a scoped read token in `TOUR_HOST_API_TOKEN`. Use the same random secret of at least 32 visible ASCII characters for the Worker secret binding and API setting `TOUR_HOST_EDGE_SECRET`. Do not put it in a browser bundle or the Wrangler file.
3. The owner checks verification again. Confirm that the hostname and its certificate are active and that the tour is public and belongs to the verified account.
4. After release approval, connect only the dedicated custom hostname route to this Worker. Leave the main site, API and canonical viewer routes unchanged. Disable shared caching and request header logging on the route. An operator must test the actual certificate and routing before sharing a URL.

The Worker builds the protected origin request itself. It sends no browser credentials, query strings or owner-controlled destinations. Authorization failures return an empty 404. The API returns a fixed HTML page with a frame for the canonical tour. If its inline style changes, update the corresponding CSP hash in `edge/tour-host.mjs` and rerun the Worker test below. Remove the custom hostname route to disconnect it.

From `web/`, run these local checks.

```sh
npx vitest run src/test/tourHost.test.mjs
npx wrangler deploy --dry-run --config edge/wrangler.jsonc
```

For a release check, open a public tour for the owner and confirm that the browser stays on the owner hostname. Try an unrelated owner's tour, a draft and an unpublished tour. Each must return 404. Test withdrawal of TXT and TLS separately.
