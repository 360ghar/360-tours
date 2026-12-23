import { act, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { Raycaster, Scene, Vector3, type WebGLRenderer } from 'three';
import { apartment } from '@/components/landing/spatial/miniature';
import { Spatial } from '@/components/landing/spatial/Spatial';
import { mount } from '@/components/landing/spatial/stage';

vi.mock('@/components/landing/spatial/stage', () => ({ mount: vi.fn() }));

describe('Landing page model', () => {
  it('offers controls only while the renderer can accept input', async () => {
    const controller = { top: vi.fn(), turn: vi.fn(), destroy: vi.fn() };
    vi.mocked(mount).mockReturnValue(controller);
    const { container } = render(<Spatial poster="/model.webp" />);
    await waitFor(() => expect(mount).toHaveBeenCalledOnce());
    const [, , , failed, ready] = vi.mocked(mount).mock.calls[0];
    expect(screen.queryByRole('button')).toBeNull();
    expect(container.querySelector('canvas')).toHaveAttribute('aria-busy', 'true');
    act(ready);
    fireEvent.click(screen.getByRole('button', { name: 'Turn right' }));
    expect(controller.turn).toHaveBeenCalledWith(1);
    fireEvent.click(screen.getByRole('button', { name: 'Top view' }));
    expect(controller.top).toHaveBeenCalledWith(true);
    act(failed);
    expect(controller.destroy).toHaveBeenCalledOnce();
    expect(screen.queryByRole('button')).toBeNull();
    expect(screen.getByText(/3D unavailable/)).toBeVisible();
  });

  it('leaves the actual plan opening clear and the wall beside it intact', () => {
    // W04 runs north from (8.3,3.7). Its 1.25 m opening starts at 0.725 m.
    const scene = new Scene();
    const model = apartment(scene, { shadowMap: {} } as WebGLRenderer);
    scene.updateMatrixWorld();
    function hasWall(offset: number) {
      const origin = model.children[0].localToWorld(new Vector3(8.3, 2, -3.7 - offset));
      const ray = new Raycaster(origin, new Vector3(0, -1, 0), 0, 1);
      return ray.intersectObject(model, true).length > 0;
    }
    expect(hasWall(0.45)).toBe(true);
    expect(hasWall(1.65)).toBe(false);
  });
});
