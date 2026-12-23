// Run before App imports createBrowserRouter, so routing and analytics can
// never copy a one-time invitation into login redirects or page events.
import { takeCoViewInvite } from './coView';
import { takeRecipientUrl } from './recipient';

takeCoViewInvite();
takeRecipientUrl();
