import { afterEach, expect, it, vi } from 'vitest';
import { useState } from 'react';
import { render, screen, fireEvent, cleanup } from '@testing-library/react';
import {
  PlanWalkthrough,
  type Furniture,
  type WalkPlan,
} from '@/components/features/walkthrough/PlanWalkthrough';
import { createEngine } from '@/components/features/walkthrough/engine';

vi.mock('@/components/features/walkthrough/engine', () => ({ createEngine: vi.fn() }));

const plan: WalkPlan = {
  rooms: [
    {
      id: 'a',
      name: 'Sitting room',
      polygon: [
        [0, 0],
        [4, 0],
        [4, 4],
        [0, 4],
      ],
    },
    {
      id: 'b',
      name: 'Bedroom',
      polygon: [
        [4, 0],
        [8, 0],
        [8, 4],
        [4, 4],
      ],
    },
  ],
  walls: [{ id: 'divider', a: [4, 0], b: [4, 4], thickness_m: 0.13 }],
  openings: [{ id: 'door', wall_id: 'divider', kind: 'door', offset_m: 1.35, width_m: 1.3 }],
};
const button = (name: string) => screen.getByRole('button', { name });
function install() {
  const engine = {
    sync: vi.fn(),
    setEditing: vi.fn(),
    enter: vi.fn(),
    hold: vi.fn(),
    toggle: vi.fn(),
    cancelDrag: vi.fn(() => false),
    dispose: vi.fn(),
  };
  vi.mocked(createEngine).mockImplementation((_root, _plan, actions) => {
    engine.enter.mockImplementation((r: { id: string }) => actions.room(r.id));
    return engine;
  });
  return engine;
}
afterEach(() => {
  cleanup();
  vi.resetAllMocks();
});
it('selects rooms from the map by mouse and keyboard, rotates the live marker, and preserves state on rerender', () => {
  const engine = install();
  const view = render(<PlanWalkthrough plan={plan} />);
  expect(screen.queryByRole('button', { name: 'Furnish' })).toBeNull();
  fireEvent.click(button('Floor plan'));
  fireEvent.click(button('Go to Bedroom'));
  expect(engine.enter).toHaveBeenCalledWith(plan.rooms![1]);
  expect(button('Go to Bedroom')).toHaveAttribute('aria-pressed', 'true');
  fireEvent.keyDown(button('Go to Sitting room'), { key: 'Enter' });
  expect(engine.enter).toHaveBeenLastCalledWith(plan.rooms![0]);
  const actions = vi.mocked(createEngine).mock.calls[0][2];
  actions.paint({ x: 2, z: 3 }, Math.PI / 2, [Math.PI]);
  expect(screen.getByTestId('walk-position').getAttribute('transform')).toContain(
    'translate(2 -3) rotate(90)'
  );
  view.rerender(<PlanWalkthrough plan={structuredClone(plan)} />);
  expect(createEngine).toHaveBeenCalledTimes(1);
  expect(button('Floor plan')).toHaveAttribute('aria-expanded', 'true');
  fireEvent.keyDown(window, { key: 'Escape' });
  expect(button('Floor plan')).toHaveAttribute('aria-expanded', 'false');
  view.unmount();
  expect(engine.dispose).toHaveBeenCalledOnce();
});
it('emits complete controlled furniture lists and preserves all other items', () => {
  install();
  const saved = vi.fn();
  function Owner() {
    const [items, setItems] = useState<Furniture[]>([]);
    return (
      <PlanWalkthrough
        plan={plan}
        furniture={items}
        editable
        onFurnitureChange={next => {
          saved(next);
          setItems(next);
        }}
      />
    );
  }
  render(<Owner />);
  fireEvent.click(button('Furnish'));
  fireEvent.change(screen.getByLabelText('Add furniture'), { target: { value: 'chair' } });
  fireEvent.click(button('Rotate left 15 degrees'));
  const rotated = (saved.mock.calls[1][0] as Furniture[])[0];
  expect(rotated).toMatchObject({ room_id: 'a', kind: 'chair', yaw_deg: 345 });
  fireEvent.change(screen.getByLabelText('Add furniture'), { target: { value: 'chair' } });
  expect(saved.mock.calls[2][0]).toHaveLength(2);
  fireEvent.click(button('Remove furniture'));
  expect(saved.mock.calls[3][0]).toEqual([rotated]);
  fireEvent.keyDown(window, { key: 'Escape' });
  expect(button('Furnish')).toBeVisible();
});
it('retains room navigation and a readable floor plan if WebGL is unavailable', async () => {
  vi.mocked(createEngine).mockImplementation(() => {
    throw Error('no WebGL');
  });
  render(<PlanWalkthrough plan={plan} />);
  expect(await screen.findByText('3D unavailable · 2D plan')).toBeVisible();
  fireEvent.change(screen.getByLabelText('Go to room'), { target: { value: 'b' } });
  expect(screen.getByRole('img', { name: 'Room plan' }).querySelector('polygon')).toHaveAttribute(
    'points',
    '4,0 8,0 8,-4 4,-4'
  );
  expect(screen.queryByRole('button', { name: 'Move forward' })).toBeNull();
});
