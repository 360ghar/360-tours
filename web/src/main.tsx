import { takeCoViewInvite } from './lib/coView';
import { captureLanding } from './lib/customerTouch';
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import './index.css';
import App from './App.tsx';
import { takeRecipientUrl } from './lib/recipient';
takeCoViewInvite();
takeRecipientUrl();
captureLanding();

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>
);

// PWA installability: register the service worker only in production builds so
// the dev server never serves stale cached responses.
if (import.meta.env.PROD && 'serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('/sw.js').catch(error => {
      console.error('Service worker registration failed:', error);
    });
  });
}
