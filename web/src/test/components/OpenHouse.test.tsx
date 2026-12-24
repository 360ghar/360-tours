import { fireEvent, render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { afterEach, expect, it, vi } from 'vitest';
import { OpenHouse } from '@/components/landing/OpenHouse';
import { DEMO_PANORAMA_URL } from '@/components/landing/Demo360Viewer';
import { getShowcaseProperty, type ShowcaseProperty } from '@/lib/showcase';
import { listingResponse } from '@/test/fixtures/showcase';

const page = (home: ShowcaseProperty | null | undefined) => (
  <MemoryRouter>
    <OpenHouse home={home} />
  </MemoryRouter>
);

async function listing() {
  vi.stubGlobal('matchMedia', () => ({ matches: true }));
  vi.stubGlobal('fetch', async (url: string) => listingResponse(url));
  const property = await getShowcaseProperty(114);
  if (!property) throw new Error('Expected the public listing fixture');
  return property;
}

afterEach(() => {
  vi.unstubAllGlobals();
});

it.each([null, undefined])('offers a clearly labelled sample on failed lookup (%s)', home => {
  render(page(home));
  expect(screen.getByRole('heading', { level: 1 })).toHaveTextContent('A home in motion.');
  expect(screen.getByRole('status')).toHaveTextContent('This open house is unavailable');
  expect(screen.getByRole('link', { name: 'Explore tours' })).toHaveAttribute('href', '#tours');
  const sample = screen.getByRole('img', { name: 'Sample living room' });
  expect(sample).toHaveAttribute('src', DEMO_PANORAMA_URL);
  expect(screen.getByRole('button', { name: 'Explore the sample room' })).toBeVisible();
  fireEvent.error(sample);
  expect(screen.getByText('Sample room preview unavailable')).toBeVisible();
  expect(screen.queryByRole('img')).toBeNull();
  expect(screen.getByRole('link')).toHaveAttribute('href', '#tours');
});

it('removes every chapter and listing link on withdrawal and recovers on relisting', async () => {
  const property = await listing();
  const { container, rerender } = render(page(property));
  fireEvent.click(screen.getByRole('button', { name: 'Bedroom' }));
  expect(screen.getByRole('img')).toHaveAttribute('src', '/showcase/114/bedroom.webp');
  rerender(page(null));
  expect(screen.queryByText(/Godrej Air/)).toBeNull();
  expect(screen.queryByRole('group', { name: 'Choose a room' })).toBeNull();
  expect(container.querySelectorAll('img')).toHaveLength(1);
  expect(screen.getByRole('img')).toHaveAttribute('src', DEMO_PANORAMA_URL);
  expect(screen.getByRole('link')).toHaveAttribute('href', '#tours');
  rerender(page(property));
  expect(screen.getByRole('img')).toHaveAttribute('src', '/showcase/114/cover.webp');
  expect(screen.getByRole('link', { name: 'Look around' })).toHaveAttribute(
    'href',
    '/showcase/114?room=living'
  );
});

it.each([
  ['Living room', 'Look around', 'living'],
  ['Bedroom', 'Explore the bedroom', 'primary'],
  ['Floor plan', 'View floor plan', 'plan'],
])(
  'limits a failed %s preview to that chapter and keeps its destination',
  async (name, action, room) => {
    const { container } = render(page(await listing()));
    fireEvent.click(screen.getByRole('button', { name }));
    const image = screen.getByRole('img');
    const url = image.getAttribute('src');
    fireEvent.error(image);
    expect(screen.getByRole('status')).toHaveTextContent(name + ' preview unavailable');
    expect(screen.getByRole('link', { name: action })).toHaveAttribute(
      'href',
      '/showcase/114?room=' + room
    );
    expect(screen.queryByRole('img')).toBeNull();
    expect(
      Array.from(container.querySelectorAll('img'), img => img.getAttribute('src'))
    ).not.toContain(url);
    fireEvent.click(
      screen.getByRole('button', { name: room === 'living' ? 'Bedroom' : 'Living room' })
    );
    expect(screen.queryByRole('status')).toBeNull();
    expect(screen.getByRole('img')).toBeVisible();
  }
);

it('keeps the current chapter visible when an inactive thumbnail fails', async () => {
  render(page(await listing()));
  const bedroom = screen.getByRole('button', { name: 'Bedroom' });
  fireEvent.error(bedroom.querySelector('img')!);
  expect(screen.queryByRole('status')).toBeNull();
  expect(screen.getByRole('img')).toHaveAccessibleName('Illustrated living room');
  fireEvent.click(bedroom);
  expect(screen.getByRole('status')).toHaveTextContent('Bedroom preview unavailable');
});
