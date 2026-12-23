import { parseApiError } from '@/api/errors';
import { tourUploadsApi } from '@/api/tourUploads';
import {
  accountGeneration,
  readAccountItem,
  removeAccountItem,
  writeAccountItem,
} from './accountStorage';
import { readBlobBytes } from './panoIntake';
import type { TourUploadKind, TourUploadTicket, TourUploadResult } from '@/types';

export interface PutRequest {
  url: string;
  headers: Record<string, string>;
  body: Blob;
  signal?: AbortSignal;
  onProgress?: (loadedBytes: number) => void;
}
export interface PutResponse {
  status: number;
  etag: string | null;
}
export type PutTransport = (req: PutRequest) => Promise<PutResponse>;
export type TourUploadErrorCode =
  'NETWORK' | 'HTTP' | 'EXPIRED' | 'ETAG_MISSING' | 'ABORTED' | 'API';
export class TourUploadError extends Error {
  readonly code: TourUploadErrorCode;
  readonly status?: number;
  readonly apiCode?: string;
  constructor(code: TourUploadErrorCode, message: string, status?: number, apiCode?: string) {
    super(message);
    this.code = code;
    this.status = status;
    this.apiCode = apiCode;
  }
}
const aborted = () => new TourUploadError('ABORTED', 'The upload stopped.');
function active(signal?: AbortSignal) {
  if (signal?.aborted) throw aborted();
}
const httpFailure = (status: number) =>
  new TourUploadError('HTTP', `Storage returned HTTP ${status}. Retry the upload.`, status);
const invalidTicket = () =>
  new TourUploadError('API', 'Photo storage returned an invalid upload ticket.');

/** Do not route this through the API client. That would attach the session token. */
export const xhrPutTransport: PutTransport = ({ url, headers, body, signal, onProgress }) =>
  new Promise((resolve, reject) => {
    active(signal);
    const endpoint = new URL(url, location.href);
    if (
      endpoint.username ||
      endpoint.password ||
      (endpoint.protocol !== 'https:' &&
        !['localhost', '127.0.0.1', '[::1]'].includes(endpoint.hostname))
    )
      throw invalidTicket();
    const xhr = new XMLHttpRequest();
    const stop = () => xhr.abort();
    const clean = () => signal?.removeEventListener('abort', stop);
    xhr.open('PUT', endpoint.href);
    xhr.withCredentials = false;
    xhr.timeout = 15 * 60 * 1000;
    for (const [key, value] of Object.entries(headers)) {
      if (key.toLowerCase() !== 'content-type') throw invalidTicket();
      xhr.setRequestHeader(key, value);
    }
    xhr.upload.onprogress = e => onProgress?.(e.loaded);
    xhr.onload = () => {
      clean();
      if (xhr.status < 200 || xhr.status >= 300) reject(httpFailure(xhr.status));
      else resolve({ status: xhr.status, etag: xhr.getResponseHeader('ETag') });
    };
    xhr.ontimeout = xhr.onerror = () => {
      clean();
      reject(
        new TourUploadError(
          'NETWORK',
          'Could not reach photo storage. Check your connection and retry.'
        )
      );
    };
    xhr.onabort = () => {
      clean();
      reject(aborted());
    };
    signal?.addEventListener('abort', stop, { once: true });
    try {
      xhr.send(body);
    } catch (error) {
      clean();
      reject(error);
    }
  });

export interface SavedUpload {
  fingerprint: string;
  tourId: string;
  key: string;
  kind: TourUploadKind;
  contentType: string;
  size: number;
  multipartId?: string;
  partSize?: number;
  stage: 'sending' | 'completing' | 'uploaded' | 'attaching';
  doneParts: Array<{ part_number: number; etag: string; sha256: string }>;
}
export interface ResumeStore {
  load(fp: string): SavedUpload | null;
  save(s: SavedUpload): void;
  clear(fp: string): void;
}
export function memoryResumeStore(): ResumeStore {
  const saved = new Map<string, SavedUpload>();
  return {
    load: fp => saved.get(fp) ?? null,
    save: s => saved.set(s.fingerprint, s),
    clear: fp => saved.delete(fp),
  };
}
export function accountResumeStore(userId: number | null | undefined): ResumeStore {
  const fallback = memoryResumeStore();
  const generation = accountGeneration();
  return {
    load(fp) {
      if (generation !== accountGeneration()) return null;
      const value = readAccountItem('panoUploads', userId, fp);
      if (!value) return fallback.load(fp);
      try {
        const saved = JSON.parse(value) as SavedUpload;
        if (
          saved.fingerprint === fp &&
          typeof saved.key === 'string' &&
          ['sending', 'completing', 'uploaded', 'attaching'].includes(saved.stage) &&
          Array.isArray(saved.doneParts) &&
          saved.doneParts.every(
            part =>
              typeof part.etag === 'string' &&
              typeof part.sha256 === 'string' &&
              Number.isSafeInteger(part.part_number)
          )
        )
          return saved;
      } catch {
        /* A damaged entry is not a valid receipt. */
      }
      return null;
    },
    save(s) {
      if (generation !== accountGeneration()) return;
      const serialized = JSON.stringify(s);
      writeAccountItem('panoUploads', userId, serialized, s.fingerprint);
      // A quota error can leave an older, abortable receipt on disk. Never
      // attach if a reload could still treat the same object as disposable.
      const persisted = readAccountItem('panoUploads', userId, s.fingerprint);
      if (persisted !== null && persisted !== serialized) {
        throw new TourUploadError(
          'API',
          'Could not save upload progress. Free browser storage and retry.'
        );
      }
      fallback.save(s);
    },
    clear(fp) {
      if (generation !== accountGeneration()) return;
      fallback.clear(fp);
      removeAccountItem('panoUploads', userId, fp);
    },
  };
}
export function fileFingerprint(
  tourId: string,
  file: File,
  relativePath = file.webkitRelativePath || file.name
): string {
  return JSON.stringify([tourId, relativePath, file.name, file.size, file.lastModified]);
}

export interface UploadTourFileOptions {
  kind: TourUploadKind;
  contentType: string;
  signal?: AbortSignal;
  onProgress?: (fraction: number) => void;
  transport?: PutTransport;
  resume?: ResumeStore;
  now?: () => number;
  sleep?: (ms: number) => Promise<void>;
  relativePath?: string;
  /** Keep the receipt through the batch request, including an ambiguous network failure. */
  retainForScene?: boolean;
}

async function digest(blob: Blob): Promise<string> {
  const bytes = await readBlobBytes(blob);
  const hash = await crypto.subtle.digest('SHA-256', new Uint8Array(bytes));
  return Array.from(new Uint8Array(hash), b => b.toString(16).padStart(2, '0')).join('');
}
function partBody(file: File, partSize: number, n: number) {
  return file.slice((n - 1) * partSize, Math.min(n * partSize, file.size));
}
async function matches(
  saved: SavedUpload,
  file: File,
  opts: UploadTourFileOptions
): Promise<boolean> {
  if (
    saved.kind !== opts.kind ||
    saved.contentType !== opts.contentType ||
    saved.size !== file.size
  )
    return false;
  const size = saved.partSize ?? file.size;
  if (!Number.isSafeInteger(size) || size < 1 || !!saved.multipartId !== !!saved.partSize)
    return false;
  const expected = Math.ceil(file.size / size);
  if (
    saved.doneParts.length > expected ||
    (saved.stage !== 'sending' && saved.doneParts.length !== expected)
  )
    return false;
  for (const [i, part] of saved.doneParts.entries()) {
    active(opts.signal);
    if (part.part_number !== i + 1 || part.sha256 !== (await digest(partBody(file, size, i + 1))))
      return false;
  }
  return true;
}

async function api<T>(request: () => Promise<T>, signal?: AbortSignal): Promise<T> {
  active(signal);
  try {
    const data = await request();
    active(signal);
    return data;
  } catch (error) {
    active(signal);
    if (error instanceof TourUploadError) throw error;
    const { code, message } = parseApiError(error);
    throw new TourUploadError(
      'API',
      message || 'The server could not confirm this upload. Retry the file.',
      undefined,
      code ?? undefined
    );
  }
}
async function send(req: PutRequest, opts: UploadTourFileOptions) {
  const transport = opts.transport ?? xhrPutTransport;
  const sleep = opts.sleep ?? (ms => new Promise<void>(resolve => setTimeout(resolve, ms)));
  for (let attempt = 0; ; attempt++) {
    active(req.signal);
    try {
      const response = await transport(req);
      active(req.signal);
      if (response.status < 200 || response.status >= 300) throw httpFailure(response.status);
      return response;
    } catch (error) {
      active(req.signal);
      if (
        !(error instanceof TourUploadError) ||
        attempt >= 2 ||
        (error.code !== 'NETWORK' && ![408, 429, 500, 502, 503, 504].includes(error.status ?? 0))
      )
        throw error;
      await sleep(1000 * 2 ** attempt);
    }
  }
}

function assertTicket(ticket: TourUploadTicket, file: File, kind: TourUploadKind) {
  if (!ticket.key || ticket.kind !== kind || !Number.isFinite(Date.parse(ticket.expires_at)))
    throw invalidTicket();
  if (!ticket.multipart) {
    if (!ticket.url) throw invalidTicket();
    return;
  }
  const size = ticket.part_size;
  if (
    !ticket.multipart_upload_id ||
    !size ||
    !Number.isSafeInteger(size) ||
    size <= 0 ||
    !ticket.parts ||
    ticket.parts.length !== Math.ceil(file.size / size) ||
    ticket.parts.some((part, i) => part.part_number !== i + 1 || !part.url)
  )
    throw invalidTicket();
}

async function discard(saved: SavedUpload, store: ResumeStore, signal?: AbortSignal) {
  active(signal);
  // A lost batch response can mean a scene already uses this key.
  if (saved.stage === 'attaching') return;
  try {
    await tourUploadsApi.abort(
      saved.tourId,
      { key: saved.key, multipart_upload_id: saved.multipartId },
      signal
    );
  } catch {
    /* A storage outage must not block removing a local selection. */
  }
  active(signal);
  if (store.load(saved.fingerprint)?.key === saved.key) store.clear(saved.fingerprint);
}

export async function abortTourUpload(
  tourId: string,
  file: File,
  resume: ResumeStore = memoryResumeStore(),
  relativePath?: string,
  signal?: AbortSignal
) {
  const saved = resume.load(fileFingerprint(tourId, file, relativePath));
  if (saved?.tourId === tourId) await discard(saved, resume, signal);
}

async function sendParts(
  file: File,
  ticket: TourUploadTicket,
  state: SavedUpload,
  store: ResumeStore,
  opts: UploadTourFileOptions
) {
  const size = state.partSize ?? file.size;
  const count = Math.ceil(file.size / size);
  const progress = (bytes: number) => opts.onProgress?.(Math.min(1, bytes / file.size));
  for (let i = state.doneParts.length; i < count; i++) {
    const body = ticket.multipart ? partBody(file, size, i + 1) : file;
    const sha256 = await digest(body);
    active(opts.signal);
    const response = await send(
      {
        url: ticket.multipart ? ticket.parts![i].url : ticket.url!,
        headers: ticket.multipart ? {} : (ticket.headers ?? {}),
        body,
        signal: opts.signal,
        onProgress: loaded => progress(i * size + loaded),
      },
      opts
    );
    active(opts.signal);
    if (ticket.multipart && !response.etag)
      throw new TourUploadError(
        'ETAG_MISSING',
        'Storage did not return an ETag. Check the bucket CORS settings.'
      );
    state.doneParts.push({ part_number: i + 1, etag: response.etag ?? '', sha256 });
    if (i + 1 === count) state.stage = 'completing';
    store.save(state);
    progress((i + 1) * size);
  }
}

export async function uploadTourFile(
  tourId: string,
  file: File,
  opts: UploadTourFileOptions
): Promise<TourUploadResult> {
  const { signal, kind, contentType, now = Date.now } = opts;
  const store = opts.resume ?? memoryResumeStore();
  const fingerprint = fileFingerprint(tourId, file, opts.relativePath);
  const request = { kind, filename: file.name, content_type: contentType, size_bytes: file.size };
  active(signal);
  let state = store.load(fingerprint);
  if (state && (state.tourId !== tourId || !(await matches(state, file, opts)))) {
    if (state.tourId === tourId) await discard(state, store, signal);
    state = null;
  }
  active(signal);
  if (state && (state.stage === 'uploaded' || state.stage === 'attaching')) {
    opts.onProgress?.(1);
    return { key: state.key, kind, size_bytes: file.size, content_type: contentType };
  }
  let ticket: TourUploadTicket | undefined;
  let renewed = false;
  let repeated = false;
  for (;;) {
    active(signal);
    if (!state || (state.stage === 'sending' && !state.multipartId && !ticket)) {
      ticket = await api(() => tourUploadsApi.createTicket(tourId, request, signal), signal);
      assertTicket(ticket, file, kind);
      state = {
        fingerprint,
        tourId,
        key: ticket.key,
        kind,
        size: file.size,
        contentType,
        stage: 'sending',
        doneParts: [],
        ...(ticket.multipart
          ? { multipartId: ticket.multipart_upload_id!, partSize: ticket.part_size! }
          : {}),
      };
      store.save(state);
    }
    const saved = state;
    if (saved.stage === 'sending') {
      if (!ticket && saved.multipartId) {
        ticket = await api(
          () =>
            tourUploadsApi.refresh(
              tourId,
              {
                key: saved.key,
                multipart_upload_id: saved.multipartId!,
                content_type: contentType,
                size_bytes: file.size,
              },
              signal
            ),
          signal
        );
        assertTicket(ticket, file, kind);
        if (
          !ticket.multipart ||
          ticket.key !== saved.key ||
          ticket.multipart_upload_id !== saved.multipartId ||
          ticket.part_size !== saved.partSize
        )
          throw invalidTicket();
      }
      if (!ticket) throw invalidTicket();
      try {
        if (Date.parse(ticket.expires_at) <= now())
          throw new TourUploadError('EXPIRED', 'The upload link expired. Retry the file.');
        await sendParts(file, ticket, saved, store, opts);
      } catch (error) {
        if (
          renewed ||
          !(error instanceof TourUploadError) ||
          !(
            error.code === 'EXPIRED' ||
            (error.status === 403 && Date.parse(ticket.expires_at) <= now())
          )
        )
          throw error;
        renewed = true;
        ticket = undefined;
        continue;
      }
    }
    try {
      const body = saved.multipartId
        ? {
            key: saved.key,
            multipart_upload_id: saved.multipartId,
            parts: saved.doneParts.map(({ part_number, etag }) => ({ part_number, etag })),
          }
        : { key: saved.key };
      const result = await api(() => tourUploadsApi.complete(tourId, body, signal), signal);
      if (result.key !== saved.key || result.kind !== kind || result.size_bytes !== file.size)
        throw invalidTicket();
      if (opts.retainForScene) store.save({ ...saved, stage: 'uploaded' });
      else store.clear(fingerprint);
      opts.onProgress?.(1);
      return result;
    } catch (error) {
      if (
        repeated ||
        saved.multipartId ||
        !(error instanceof TourUploadError) ||
        error.apiCode !== 'UPLOAD_NOT_IN_STORAGE'
      )
        throw error;
      repeated = true;
      saved.stage = 'sending';
      saved.doneParts = [];
      store.save(saved);
    }
  }
}
