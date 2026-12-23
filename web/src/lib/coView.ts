import { API_BASE_URL } from '@/constants/config';
import { accountSignal } from './accountStorage';
import { supabaseAuth } from './supabaseAuth';
const valid = /^[A-Za-z0-9_-]{43}$/;
let incoming: { tour: string; code: string } | undefined;
export function takeCoViewInvite() {
  const url = new URL(location.href);
  const params = new URLSearchParams(url.hash.slice(1));
  if (!params.has('co_view')) return;
  const code = params.get('co_view') ?? '';
  const tour = url.pathname.match(/^\/view\/([a-zA-Z0-9_-]+)\/?$/)?.[1];
  history.replaceState(history.state, '', url.pathname + url.search);
  incoming = tour && valid.test(code) ? { tour, code } : undefined;
}
export function invitationFor(id: string) {
  return incoming?.tour === id ? incoming.code : undefined;
}
export function dismissInvitation() {
  incoming = undefined;
}
export function coViewUrl(tour: string, code: string) {
  if (!valid.test(code)) throw Error('Invalid invite');
  return location.origin + '/view/' + encodeURIComponent(tour) + '#co_view=' + code;
}
type Mode = { role: 'host'; scene: string } | { role: 'viewer'; invite: string };
type Events = {
  ready: (invite?: string, expires?: number) => void;
  follow: (room: string) => void;
  closed: (message: string) => void;
};
export function coView(
  tour: string,
  generation: string,
  rooms: Set<string>,
  mode: Mode,
  events: Events
) {
  if (!generation || !tour || !rooms.size || !/^[a-zA-Z0-9_-]+$/.test(tour))
    throw Error('Tour unavailable.');
  if (mode.role === 'host' ? !rooms.has(mode.scene) : !valid.test(mode.invite))
    throw Error('Check tour and room.');
  const api = new URL(API_BASE_URL, location.origin);
  if (
    api.protocol !== 'https:' &&
    !(api.protocol === 'http:' && ['localhost', '127.0.0.1', '[::1]'].includes(api.hostname))
  )
    throw Error('Co-view requires a secure connection.');
  api.protocol = api.protocol === 'https:' ? 'wss:' : 'ws:';
  api.hash = '';
  api.search = '';
  api.pathname =
    api.pathname.replace(/\/$/, '') + '/public/tours/' + encodeURIComponent(tour) + '/co-view';
  const account = accountSignal();
  const socket = new WebSocket(api.href);
  let active = true,
    ready = false;
  const unavailable = 'Live connection lost. Start again or request a new invitation.';
  let timer = setTimeout(() => finish(unavailable), 15000);
  const ping = setInterval(() => send({ type: 'ping' }), 20000);
  function send(data: object) {
    if (active && socket.readyState === WebSocket.OPEN) {
      try {
        socket.send(JSON.stringify(data));
      } catch {
        finish(unavailable);
      }
    }
  }
  function finish(message?: string) {
    if (!active) return;
    active = false;
    clearTimeout(timer);
    clearInterval(ping);
    account.removeEventListener('abort', accountChanged);
    window.removeEventListener('offline', offline);
    socket.close();
    if (message) events.closed(message);
  }
  function accountChanged() {
    finish('Signed-in account changed. Live session ended.');
  }
  function offline() {
    finish('Offline. Live session ended.');
  }
  account.addEventListener('abort', accountChanged);
  window.addEventListener('offline', offline);
  socket.onopen = () => {
    if (!active || account.aborted) return;
    // Anonymous guests never send a bearer, including when already signed in.
    if (mode.role === 'viewer') send({ type: 'join', invite: mode.invite });
    else {
      const token = supabaseAuth.getTokens()?.access_token;
      if (!token) return finish('Sign in again to lead this tour.');
      send({ type: 'host', token, scene_id: mode.scene });
    }
  };
  socket.onmessage = event => {
    if (!active || typeof event.data !== 'string' || event.data.length > 4096) return;
    let message;
    try {
      message = JSON.parse(event.data);
    } catch {
      return;
    }
    if (
      !message ||
      typeof message !== 'object' ||
      ('tour_id' in message && message.tour_id !== tour) ||
      ('release_generation' in message && message.release_generation !== generation)
    )
      return;
    if (message.type === 'end') return finish('Live session ended.');
    if (!rooms.has(message.scene_id)) return;
    if (
      !ready &&
      mode.role === 'host' &&
      message.type === 'ready' &&
      typeof message.invite === 'string' &&
      valid.test(message.invite) &&
      Number.isInteger(message.expires_in) &&
      message.expires_in > 0 &&
      message.expires_in <= 1800
    ) {
      clearTimeout(timer);
      timer = setTimeout(() => finish('Invitation expired.'), message.expires_in * 1000);
      ready = true;
      events.ready(message.invite, message.expires_in);
    }
    if (mode.role === 'viewer' && message.type === 'scene') {
      if (!ready) {
        clearTimeout(timer);
        ready = true;
        events.ready();
      }
      events.follow(message.scene_id);
    }
  };
  socket.onclose = e =>
    finish(e.code >= 4400 && e.code < 4500 ? 'Invitation expired or access denied.' : unavailable);
  socket.onerror = () => finish(unavailable);
  return {
    room: (room: string) => {
      if (ready && mode.role === 'host' && rooms.has(room)) send({ type: 'scene', scene_id: room });
    },
    stop: () => {
      if (mode.role === 'host' && ready) send({ type: 'end' });
      finish();
    },
  };
}
