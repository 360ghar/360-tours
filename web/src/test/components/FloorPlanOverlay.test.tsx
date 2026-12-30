import { expect, it } from 'vitest';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { FloorPlanOverlay } from '@/components/features/FloorPlanOverlay';
import { makeFloorPlan } from '../fixtures';

const plan = makeFloorPlan({ name: '14th floor, Tower B' });

it('starts as one button when asked, and opens and closes from there', async () => {
  render(
    <FloorPlanOverlay
      floorPlans={[plan]}
      currentSceneId=""
      scenes={[]}
      onSceneChange={() => undefined}
      startMinimized
    />
  );
  expect(screen.queryByText(plan.name)).toBeNull();
  await userEvent.click(screen.getByRole('button', { name: 'Show floor plan' }));
  expect(screen.getByText(plan.name)).toBeInTheDocument();
  await userEvent.click(screen.getByRole('button', { name: 'Minimize floor plan' }));
  expect(screen.queryByText(plan.name)).toBeNull();
});
