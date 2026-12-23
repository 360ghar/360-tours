import { it, expect, vi } from 'vitest';
import { render, screen } from '../test-utils';
import { makeScene } from '../fixtures';
import { ScenePanel } from '@/components/features/ScenePanel';

it('labels estimated positions only', () => {
  const scenes = [true, false].map((estimated, i) =>
    makeScene({ id: String(i), position_m: { x: 0, y: 0, z: 0, estimated } })
  );
  render(
    <ScenePanel tourId="tour-1" scenes={scenes} currentSceneId={null} onSceneSelect={vi.fn()} />
  );
  expect(screen.getByLabelText('Position estimated')).toHaveTextContent('Estimated');
});
