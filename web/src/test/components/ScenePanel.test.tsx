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

it('reports failed panoramas and warns if privacy detection did not run', async () => {
  const scenes = [
    makeScene({ id: 'a', image_url: '', processing_error: 'NOT_A_PANORAMA: invalid' }),
    makeScene({ id: 'b', capture_meta: { preprocess: { privacy: { detector: 'none' } } } }),
  ];
  const retry = vi
    .fn()
    .mockRejectedValue({ response: { data: { error: { code: 'SCENE_HAS_NO_ORIGINAL' } } } });
  render(
    <ScenePanel
      tourId="tour-1"
      scenes={scenes}
      currentSceneId={null}
      onSceneSelect={vi.fn()}
      processing={{
        hasUnready: true,
        isChecking: false,
        isError: false,
        stateOf: id => (id === 'a' ? 'failed' : 'ready'),
        retry,
      }}
    />
  );
  expect(screen.getByText(/Privacy detection did not run/)).toBeInTheDocument();
  expect(screen.getByText(/GPano/)).toBeInTheDocument();
  screen.getByText('Retry processing').click();
  expect(await screen.findByText(/has no original photo/)).toBeInTheDocument();
});
