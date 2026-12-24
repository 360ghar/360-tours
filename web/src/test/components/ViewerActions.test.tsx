import { it, vi, expect, beforeEach } from 'vitest';
import { render, screen, fireEvent, waitFor } from '../test-utils';
import { makePublicTour, makeUser } from '../fixtures';
import { useAuthStore } from '@/stores';
import { ViewerActions } from '@/components/features/viewer/ViewerActions';
import { RecipientLinks } from '@/components/features/viewer/RecipientLinks';
import { clearRecipient, takeRecipientUrl } from '@/lib/recipient';
import { publication } from '@/api/tourPublication';
import { toursApi } from '@/api/tours';
vi.mock('@/api/tourPublication', () => ({
  publication: { list: vi.fn(), link: vi.fn(), feature: vi.fn(), revoke: vi.fn() },
}));
beforeEach(() => {
  clearRecipient();
  useAuthStore.setState({ user: makeUser() });
  vi.clearAllMocks();
});
it('attributes an open only after consent to the same tour generation', () => {
  const code = 'a'.repeat(32);
  history.replaceState(null, '', '/view/t?scene=s&share_code=' + code);
  takeRecipientUrl();
  expect(location.search).toBe('?scene=s');
  const track = vi.spyOn(toursApi, 'trackEvent').mockResolvedValue(undefined);
  const tour = { ...makePublicTour({ id: 't' }), release_generation: 'release' };
  render(<ViewerActions tour={tour} sessionId="visit" />);
  expect(track).not.toHaveBeenCalled();
  fireEvent.click(screen.getByText('Allow'));
  expect(track).toHaveBeenCalledWith('t', {
    session_id: 'visit',
    share_code: code,
    release_generation: 'release',
    event_type: 'session_start',
  });
  expect(screen.queryByText('Allow')).toBeNull();
});
it('retains the same request UUID across a lost recipient link response', async () => {
  vi.mocked(publication.list).mockResolvedValue({
    items: [],
    limit: 10,
    next_cursor: null,
    has_more: false,
    total: 0,
  });
  vi.mocked(publication.link).mockRejectedValue(Error('timeout'));
  render(<RecipientLinks tour="t" />);
  fireEvent.click(screen.getByText('WhatsApp recipient links'));
  const create = screen.getByText('Create a link');
  await waitFor(() => expect(create).toBeEnabled());
  fireEvent.click(create);
  await screen.findByRole('alert');
  fireEvent.click(create);
  await waitFor(() => expect(publication.link).toHaveBeenCalledTimes(2));
  expect(vi.mocked(publication.link).mock.calls[1]).toEqual(
    vi.mocked(publication.link).mock.calls[0]
  );
});

it('allows revoking existing links during a release hold without creating or distributing any', async () => {
  const record = {
    id: 'old',
    code: 'abc123',
    opens: 2,
    created_at: '2026-01-01T00:00:00Z',
    revoked_at: null,
    url: 'https://example.com/v/abc123',
  };
  const page = { items: [record], limit: 10, total: 1, next_cursor: null, has_more: false };
  vi.mocked(publication.list)
    .mockResolvedValueOnce(page)
    .mockResolvedValue({ ...page, items: [{ ...record, revoked_at: record.created_at }] });
  render(<RecipientLinks tour="held" property={7} revokeOnly />);
  fireEvent.click(screen.getByText('Manage previous recipient links'));
  const revoke = await screen.findByRole('button', { name: 'Revoke' });
  expect(screen.queryByText('Create a link')).toBeNull();
  expect(screen.queryByText('Feature on property')).toBeNull();
  expect(screen.queryByRole('link')).toBeNull();
  fireEvent.click(revoke);
  await screen.findByText('Revoked');
  expect(publication.revoke).toHaveBeenCalledWith('held', 'old');
});
