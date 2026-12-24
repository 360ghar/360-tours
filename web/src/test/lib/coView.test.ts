import { it, expect, vi, beforeEach, afterEach } from 'vitest';
import {
  coView,
  invitationFor,
  coViewUrl,
  dismissInvitation,
  takeCoViewInvite,
} from '@/lib/coView';
import { purgeAccountStorage } from '@/lib/accountStorage';
import { supabaseAuth } from '@/lib/supabaseAuth';
vi.mock('@/lib/supabaseAuth', () => ({
  supabaseAuth: { getTokens: vi.fn(() => ({ access_token: 'fake-owner' })) },
}));
const sockets: MockSocket[] = [];
class MockSocket {
  static OPEN = 1;
  readyState = 1;
  onopen = () => {};
  onmessage: (event: unknown) => void = () => {};
  sent: unknown[] = [];
  url: string;
  constructor(url: string) {
    this.url = url;
    sockets.push(this);
  }
  send(frame: string) {
    this.sent.push(JSON.parse(frame));
  }
  receive(data: unknown) {
    this.onmessage({ data: JSON.stringify(data) });
  }
  close = vi.fn();
}
const invite = 'a'.repeat(43),
  rooms = new Set(['a', 'b']);
const events = { ready: vi.fn(), closed: vi.fn(), follow: vi.fn() };
beforeEach(() => {
  vi.stubGlobal('WebSocket', MockSocket);
  vi.clearAllMocks();
});
afterEach(() => {
  purgeAccountStorage();
  dismissInvitation();
  history.replaceState(null, '', '/');
  vi.unstubAllGlobals();
  vi.useRealTimers();
});
it('strips the invitation before routing without forwarding the recipient code', () => {
  history.replaceState(null, '', '/view/t?share_code=private#co_view=' + invite);
  takeCoViewInvite();
  expect(location.hash).toBe('');
  expect(invitationFor('other')).toBeUndefined();
  expect(invitationFor('t')).toBe(invite);
  expect(coViewUrl('t', invite)).toBe(location.origin + '/view/t#co_view=' + invite);
});
it('joins without auth and ignores unknown rooms and mismatched tours or releases', () => {
  const active = coView('t', 'g', rooms, { role: 'viewer', invite }, events);
  sockets.at(-1)!.onopen();
  expect(sockets.at(-1)!.url).not.toContain(invite);
  expect(sockets.at(-1)!.sent).toEqual([{ type: 'join', invite }]);
  expect(supabaseAuth.getTokens).not.toHaveBeenCalled();
  sockets.at(-1)!.receive({ type: 'scene', scene_id: 'x' });
  sockets.at(-1)!.receive({ type: 'scene', scene_id: 'b', tour_id: 'wrong' });
  sockets.at(-1)!.receive({ type: 'scene', scene_id: 'b', release_generation: 'wrong' });
  expect(events.follow).not.toHaveBeenCalled();
  sockets.at(-1)!.receive({ type: 'scene', scene_id: 'b' });
  expect(events.follow).toHaveBeenCalledWith('b');
  active.room('a');
  active.stop();
  sockets.at(-1)!.receive({ type: 'scene', scene_id: 'a' });
  expect(events.follow).toHaveBeenCalledTimes(1);
  expect(sockets.at(-1)!.sent).toHaveLength(1);
});
it('sends auth once in the host frame, validates outbound rooms and disconnects at expiry', () => {
  vi.useFakeTimers();
  const active = coView('t', 'g', rooms, { role: 'host', scene: 'a' }, events);
  sockets.at(-1)!.onopen();
  expect(sockets.at(-1)!.url).not.toContain('fake-owner');
  expect(sockets.at(-1)!.sent).toEqual([{ type: 'host', token: 'fake-owner', scene_id: 'a' }]);
  sockets.at(-1)!.receive({ type: 'ready', scene_id: 'a', invite, expires_in: 21 });
  active.room('draft');
  active.room('b');
  vi.advanceTimersByTime(21000);
  expect(sockets.at(-1)!.sent.slice(1)).toEqual([
    { type: 'scene', scene_id: 'b' },
    { type: 'ping' },
  ]);
  expect(sockets.at(-1)!.close).toHaveBeenCalled();
});
it('aborts before sending any token after an account change', () => {
  coView('t', 'g', rooms, { role: 'host', scene: 'a' }, events);
  purgeAccountStorage();
  sockets.at(-1)!.onopen();
  expect(sockets.at(-1)!.sent).toHaveLength(0);
  expect(sockets.at(-1)!.close).toHaveBeenCalled();
});
