import { accountSignal, readAccountItem, writeAccountItem } from './accountStorage';
import type { components } from './api/schema.gen';

type PlanRequest =
  components['schemas']['ParsePlan'] | { floor_index: number; expected_updated_at: string };
const fallback = new WeakMap<AbortSignal, Map<string, string>>();

// A retry can move between the layout builder and the position editor. Scope
// both to the same reviewed floor and version. Upload receipts already bind
// the private key to the file's type, length and SHA-256 of each part.
export function planRequestKey(user: number, tour: string, request: PlanRequest) {
  const parse = 'input_key' in request;
  const scope =
    'plan:' +
    JSON.stringify([
      tour,
      request.floor_index ?? 0,
      request.expected_updated_at ?? null,
      ...(parse
        ? ['parse', request.source ?? 'image', request.input_key, request.area_m2 ?? null]
        : ['confirm']),
    ]);
  const lifetime = accountSignal();
  const memory = fallback.get(lifetime) ?? new Map<string, string>();
  fallback.set(lifetime, memory);
  const memoryKey = user + ':' + scope;
  const existing = readAccountItem('aiPendingJob', user, scope) ?? memory.get(memoryKey);
  if (existing) return existing;
  const id = crypto.randomUUID();
  memory.set(memoryKey, id);
  writeAccountItem('aiPendingJob', user, id, scope);
  return id;
}
