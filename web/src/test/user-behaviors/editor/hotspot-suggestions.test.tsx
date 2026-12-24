import { describe, expect, it, vi, beforeEach } from 'vitest';
import userEvent from '@testing-library/user-event';
import { render, screen } from '../../test-utils';
import { HotspotSuggestions } from '@/components/features/ai/HotspotSuggestions';
import { makeScene } from '@/test/fixtures';

const aiApiMock = vi.hoisted(() => ({
  suggestHotspots: vi.fn(),
  getJobStatus: vi.fn(),
  cancelJob: vi.fn(),
}));

// Keep the real result readers and error helpers; replace only the network client.
vi.mock('@/api', async importActual => {
  const actual = await importActual<typeof import('@/api')>();
  return { ...actual, aiApi: aiApiMock };
});

vi.mock('@/hooks', async importActual => {
  const actual = await importActual<typeof import('@/hooks')>();
  return {
    ...actual,
    useAIJobWebSocket: () => ({
      state: 'disconnected',
      isConnected: false,
    }),
  };
});

const scene = makeScene({ id: 'scene-1', title: 'Living Room' });

describe('AI hotspot suggestions behavior', () => {
  beforeEach(() => {
    aiApiMock.suggestHotspots.mockReset();
    aiApiMock.getJobStatus.mockReset();
    aiApiMock.cancelJob.mockReset();
  });

  it('selects a suggestion by keyboard and by a click on its card, under one name', async () => {
    aiApiMock.suggestHotspots.mockResolvedValue({ job: { id: 'job-1' } });
    aiApiMock.getJobStatus.mockResolvedValue({
      job: {
        id: 'job-1',
        job_type: 'suggest_hotspots',
        status: 'completed',
        progress: 100,
        tour_id: 'tour-1',
        scene_id: null,
        error_message: null,
        started_at: '2024-01-01T00:00:00Z',
        completed_at: '2024-01-01T00:00:05Z',
        actual_duration: 5,
        created_at: '2024-01-01T00:00:00Z',
        updated_at: '2024-01-01T00:00:05Z',
      },
      result: {
        hotspots: [
          {
            id: 'hotspot-1',
            scene_id: 'scene-1',
            type: 'info',
            position: { yaw: 10, pitch: 0 },
            suggested_title: 'Fireplace',
            reasoning: 'Visible on the left wall.',
            confidence: 0.9,
          },
        ],
      },
    });

    render(
      <HotspotSuggestions
        open
        onOpenChange={vi.fn()}
        sceneId="scene-1"
        scene={scene}
        allScenes={[scene]}
        onApply={vi.fn()}
      />
    );

    await userEvent.click(screen.getByRole('button', { name: /analyze scene/i }));

    const checkbox = await screen.findByRole('checkbox', { name: 'Select Fireplace' });
    expect(checkbox).toBeChecked();

    checkbox.focus();
    await userEvent.keyboard(' ');
    expect(checkbox).not.toBeChecked();
    expect(checkbox).toHaveAccessibleName('Select Fireplace');
    await userEvent.keyboard('{Enter}');
    expect(checkbox).toBeChecked();

    await userEvent.click(checkbox);
    expect(checkbox).not.toBeChecked();
    await userEvent.click(screen.getByText('Visible on the left wall.'));
    expect(checkbox).toBeChecked();
    expect(screen.getByRole('button', { name: /add 1 hotspot$/i })).toBeEnabled();
  });
});
