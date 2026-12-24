import axios, { type InternalAxiosRequestConfig } from 'axios';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { apiClient } from '@/api/client';
import { toursApi } from '@/api/tours';

const auth = vi.hoisted(() => ({
  getSession: vi.fn(() => ({ user: { id: 'original' } })),
  getTokens: vi.fn<() => { access_token: string } | null>(() => ({ access_token: 'token' })),
  getAccessToken: vi.fn<() => Promise<string | null>>(),
  signOut: vi.fn(async () => {}),
}));
vi.mock('@/lib/supabaseAuth', () => ({ supabaseAuth: auth }));

const defaultAdapter = apiClient.defaults.adapter;
beforeEach(() => {
  vi.useFakeTimers();
  // Enable the production network / 5xx retry branch for these adapter tests.
  vi.stubEnv('TEST', undefined);
  vi.clearAllMocks();
  auth.getSession.mockReturnValue({ user: { id: 'original' } });
  auth.getAccessToken.mockResolvedValue('refreshed');
});

afterEach(() => {
  apiClient.defaults.adapter = defaultAdapter;
  vi.unstubAllEnvs();
  vi.restoreAllMocks();
  vi.useRealTimers();
});

function failure(config: InternalAxiosRequestConfig, status: number) {
  if (!status) return new axios.AxiosError('Offline', 'ERR_NETWORK', config);
  return new axios.AxiosError('HTTP error', String(status), config, undefined, {
    config,
    status,
    statusText: 'Error',
    headers: {},
    data: {},
  });
}

function read(signal: AbortSignal) {
  const settled = vi.fn();
  void toursApi.getFloorPlans('tour', signal).then(settled, settled);
  return settled;
}

async function expectCancelled(settled: ReturnType<typeof vi.fn>) {
  await vi.advanceTimersByTimeAsync(0);
  expect(settled).toHaveBeenCalledExactlyOnceWith(expect.any(axios.CanceledError));
  expect(vi.getTimerCount()).toBe(0);
  expect(auth.signOut).not.toHaveBeenCalled();
}

it('immediately rejects an adapter cancellation without scheduling a GET retry', async () => {
  const adapter = vi.fn(async (config: InternalAxiosRequestConfig) => {
    throw new axios.CanceledError('Cancelled by adapter', config);
  });
  apiClient.defaults.adapter = adapter;
  await expectCancelled(read(new AbortController().signal));
  await vi.advanceTimersByTimeAsync(10000);
  expect(adapter).toHaveBeenCalledOnce();
  expect(auth.getTokens).toHaveBeenCalledOnce();
});

it('ignores a 401 whose config was aborted before the response handler ran', async () => {
  apiClient.defaults.adapter = async config => {
    throw failure({ ...config, signal: AbortSignal.abort() }, 401);
  };
  await expectCancelled(read(new AbortController().signal));
  expect(auth.getAccessToken).not.toHaveBeenCalled();
});

it.each([0, 503, 429])(
  'cancels backoff (%s) immediately and removes its listener',
  async status => {
    const owner = new AbortController();
    const adapter = vi.fn(async (config: InternalAxiosRequestConfig) => {
      throw failure(config, status);
    });
    apiClient.defaults.adapter = adapter;
    const remove = vi.spyOn(owner.signal, 'removeEventListener');
    const settled = read(owner.signal);
    await vi.advanceTimersByTimeAsync(1);
    expect(vi.getTimerCount()).toBe(1);
    owner.abort();
    await expectCancelled(settled);
    expect(remove).toHaveBeenCalledWith('abort', expect.any(Function));
    await vi.advanceTimersByTimeAsync(10000);
    expect(adapter).toHaveBeenCalledOnce();
    expect(auth.getTokens).toHaveBeenCalledOnce();
  }
);

it.each([0, 503, 429, 401])(
  'preserves genuine GET retries (%s) and releases listeners',
  async status => {
    const owner = new AbortController();
    const adapter = vi.fn(async (config: InternalAxiosRequestConfig) => {
      if (adapter.mock.calls.length === 1) throw failure(config, status);
      return {
        config,
        status: 200,
        statusText: 'OK',
        headers: {},
        data: { items: [], has_more: false, next_cursor: null },
      };
    });
    apiClient.defaults.adapter = adapter;
    const remove = vi.spyOn(owner.signal, 'removeEventListener');
    const settled = read(owner.signal);
    await vi.advanceTimersByTimeAsync(1001);
    expect(settled).toHaveBeenCalledExactlyOnceWith([]);
    expect(adapter).toHaveBeenCalledTimes(2);
    expect(remove).toHaveBeenCalledWith('abort', expect.any(Function));
    expect(auth.signOut).not.toHaveBeenCalled();
  }
);

it('stops a pending retry if the user changes during backoff', async () => {
  const adapter = vi.fn(async (config: InternalAxiosRequestConfig) => {
    throw failure(config, 429);
  });
  apiClient.defaults.adapter = adapter;
  const settled = read(new AbortController().signal);
  await vi.advanceTimersByTimeAsync(1);
  auth.getSession.mockReturnValue({ user: { id: 'next' } });
  await vi.advanceTimersByTimeAsync(1000);
  await expectCancelled(settled);
  expect(adapter).toHaveBeenCalledOnce();
  expect(auth.getTokens).toHaveBeenCalledOnce();
});

it('does not expire the session when a cancelled request receives a failed refresh', async () => {
  const owner = new AbortController();
  apiClient.defaults.adapter = async config => {
    throw failure(config, 401);
  };
  auth.getAccessToken.mockImplementationOnce(async () => {
    owner.abort();
    return null;
  });
  await expectCancelled(read(owner.signal));
  expect(auth.getAccessToken).toHaveBeenCalledOnce();
});

it('skips token lookup if a request is cancelled before its interceptor runs', async () => {
  const owner = new AbortController();
  const settled = read(owner.signal);
  owner.abort();
  await expectCancelled(settled);
  expect(auth.getTokens).not.toHaveBeenCalled();
  expect(auth.getAccessToken).not.toHaveBeenCalled();
});

it('cancels one 401 waiter immediately without cancelling the shared refresh', async () => {
  const first = new AbortController();
  const second = new AbortController();
  const removedFirst = vi.spyOn(first.signal, 'removeEventListener');
  const removedSecond = vi.spyOn(second.signal, 'removeEventListener');
  let finish!: (token: string) => void;
  auth.getAccessToken.mockReturnValueOnce(
    new Promise(resolve => {
      finish = resolve;
    })
  );
  const adapter = vi.fn(async (config: InternalAxiosRequestConfig) => {
    if (config.headers.Authorization !== 'Bearer fresh') throw failure(config, 401);
    return {
      config,
      status: 200,
      statusText: 'OK',
      headers: {},
      data: { items: [], has_more: false, next_cursor: null },
    };
  });
  apiClient.defaults.adapter = adapter;
  const cancelled = read(first.signal);
  const surviving = read(second.signal);
  try {
    await vi.advanceTimersByTimeAsync(0);
    expect(adapter).toHaveBeenCalledTimes(2);
    expect(auth.getAccessToken).toHaveBeenCalledOnce();
    first.abort();
    await expectCancelled(cancelled);
    expect(removedFirst).toHaveBeenCalledExactlyOnceWith('abort', expect.any(Function));
    expect(removedSecond).not.toHaveBeenCalled();
    expect(surviving).not.toHaveBeenCalled();
  } finally {
    auth.getTokens.mockReturnValueOnce({ access_token: 'fresh' });
    finish('fresh');
    await vi.advanceTimersByTimeAsync(0);
  }
  expect(surviving).toHaveBeenCalledExactlyOnceWith([]);
  expect(removedSecond).toHaveBeenCalledExactlyOnceWith('abort', expect.any(Function));
  expect(adapter).toHaveBeenCalledTimes(3);
  expect(adapter.mock.calls[2][0].signal).toBe(second.signal);
  expect(auth.getAccessToken).toHaveBeenCalledOnce();
  await expectCancelled(cancelled);
});

it.each(['initial lookup', '401 refresh'])(
  'stops waiting for %s and absorbs a later rejection without expiring the session',
  async phase => {
    const owner = new AbortController();
    const remove = vi.spyOn(owner.signal, 'removeEventListener');
    if (phase === 'initial lookup') auth.getTokens.mockReturnValueOnce(null);
    let fail!: (error: Error) => void;
    auth.getAccessToken.mockReturnValueOnce(
      new Promise((_, reject) => {
        fail = reject;
      })
    );
    const adapter = vi.fn(async (config: InternalAxiosRequestConfig) => {
      throw failure(config, 401);
    });
    apiClient.defaults.adapter = adapter;
    const settled = read(owner.signal);
    try {
      await vi.advanceTimersByTimeAsync(0);
      expect(auth.getAccessToken).toHaveBeenCalledOnce();
      owner.abort();
      await expectCancelled(settled);
      expect(remove).toHaveBeenCalledExactlyOnceWith('abort', expect.any(Function));
    } finally {
      fail(new Error('Late token failure'));
      await vi.advanceTimersByTimeAsync(0);
    }
    await expectCancelled(settled);
    expect(adapter).toHaveBeenCalledTimes(phase === 'initial lookup' ? 0 : 1);
  }
);

it('cleans up when the initial token lookup rejects before an abort', async () => {
  const owner = new AbortController();
  const remove = vi.spyOn(owner.signal, 'removeEventListener');
  const error = new Error('Token unavailable');
  auth.getTokens.mockReturnValueOnce(null);
  auth.getAccessToken.mockRejectedValueOnce(error);
  const settled = read(owner.signal);
  await vi.advanceTimersByTimeAsync(0);
  expect(settled).toHaveBeenCalledExactlyOnceWith(error);
  expect(remove).toHaveBeenCalledExactlyOnceWith('abort', expect.any(Function));
  expect(auth.signOut).not.toHaveBeenCalled();
});
