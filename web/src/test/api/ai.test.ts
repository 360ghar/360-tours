import { beforeEach, describe, expect, it, vi } from 'vitest';

const postMock = vi.hoisted(() => vi.fn());
const getMock = vi.hoisted(() => vi.fn());

vi.mock('@/api/client', () => ({
  apiClient: {
    post: postMock,
    get: getMock,
  },
}));

import { requestSpatialGeneration, getJobs } from '@/api/ai';

describe('AI API', () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it('requests AI spatial navigation with optional capture metrics', async () => {
    postMock.mockResolvedValue({
      data: { job: { id: 'spatial-job-1', job_type: 'spatial_connect' } },
    });

    const result = await requestSpatialGeneration('tour-9', [
      {
        scene_id: 'scene-1',
        coverage_percent: 96.5,
        low_quality: { total: 24, low_quality: 2 },
        skipped: { total: 24, skipped: 1 },
      },
    ]);

    const [path, body] = postMock.mock.calls[0] as [string, unknown];
    expect(path).toBe('/ai/tours/tour-9/connect-spatial');
    expect(body).toBeUndefined();
    expect(result.job.job_type).toBe('spatial_connect');
  });

  it('requests AI spatial navigation without a payload body', async () => {
    postMock.mockResolvedValue({ data: { job: { id: 'spatial-job-2' } } });

    await requestSpatialGeneration('tour-9');

    const [, body] = postMock.mock.calls[0] as [string, unknown];
    expect(body).toBeUndefined();
  });

  it('lists AI jobs filtered by tour', async () => {
    getMock.mockResolvedValue({
      data: { items: [{ id: 'job-1', tour_id: 'tour-9' }], next_cursor: null },
    });

    await getJobs({ tour_id: 'tour-9', limit: 10 });

    const [path, config] = getMock.mock.calls[0] as [string, { params: Record<string, unknown> }];
    expect(path).toBe('/ai/jobs');
    expect(config.params.tour_id).toBe('tour-9');
    expect(config.params.limit).toBe(10);
  });
});
