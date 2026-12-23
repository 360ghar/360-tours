// New exports are stored ZIPs. The first member, when present, is a complete
// smaller SOG. No archive paths are resolved and no entry is decompressed.
const previewName = 'preview.sog';
const files = [
  'means_l.webp',
  'means_u.webp',
  'quats.webp',
  'scales.webp',
  'sh0.webp',
  'meta.json',
];
const firstHeader = 30 + previewName.length;
const maxPreview = 2 * 1024 * 1024;
const maxBody = 64 * 1024 * 1024;
const decoder = new TextDecoder('utf-8', { fatal: true });

function check(valid: boolean): asserts valid {
  if (!valid) throw new Error('Invalid SOG archive');
}

// Only our canonical ZIP_STORED profile can supply an early preview. Legacy
// archives may use data descriptors, so leave those to Spark's normal parser.
function prefix(bytes: Uint8Array): number {
  if (bytes.byteLength < firstHeader) return 0;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (
    view.getUint32(0, true) !== 0x04034b50 ||
    view.getUint16(26, true) !== previewName.length ||
    decoder.decode(bytes.subarray(30, firstHeader)) !== previewName
  )
    return 0;
  const size = view.getUint32(18, true);
  check(
    view.getUint32(6, true) === 0 &&
      view.getUint16(28, true) === 0 &&
      size === view.getUint32(22, true) &&
      size > 0 &&
      size <= maxPreview
  );
  return firstHeader + size;
}

function validate(bytes: Uint8Array, full: boolean) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const u16 = (at: number) => view.getUint16(at, true);
  const u32 = (at: number) => view.getUint32(at, true);
  const names = full ? [previewName, ...files] : files;
  const end = bytes.length - 22;
  check(
    end >= 0 &&
      u32(end) === 0x06054b50 &&
      u32(end + 4) === 0 &&
      u16(end + 20) === 0 &&
      u16(end + 8) === names.length &&
      u16(end + 10) === names.length
  );
  let directory = u32(end + 16);
  check(directory + u32(end + 12) === end);
  let local = 0;
  for (const name of names) {
    const size = u32(local + 18);
    const data = local + 30 + name.length;
    check(
      u32(local) === 0x04034b50 &&
        u32(local + 6) === 0 &&
        u32(local + 22) === size &&
        u16(local + 26) === name.length &&
        u16(local + 28) === 0 &&
        decoder.decode(bytes.subarray(local + 30, data)) === name &&
        size > 0 &&
        data + size <= directory
    );
    check(
      u32(directory) === 0x02014b50 &&
        u32(directory + 8) === 0 &&
        u32(directory + 16) === u32(local + 14) &&
        u32(directory + 20) === size &&
        u32(directory + 24) === size &&
        u16(directory + 28) === name.length &&
        u32(directory + 30) === 0 &&
        u32(directory + 42) === local &&
        decoder.decode(bytes.subarray(directory + 46, directory + 46 + name.length)) === name
    );
    if (name === 'meta.json') {
      check(size <= 65536);
      const meta = JSON.parse(decoder.decode(bytes.subarray(data, data + size)));
      check(
        meta?.version === 2 &&
          Number.isInteger(meta.count) &&
          meta.count > 0 &&
          meta.count <= (full ? 500000 : 62500)
      );
      const references = [meta.means, meta.quats, meta.scales, meta.sh0].flatMap(
        field => field.files
      );
      check(!meta.shN && JSON.stringify(references) === JSON.stringify(files.slice(0, 5)));
    } else if (name !== previewName) {
      // Lossless WebP with bounded texture dimensions, no nested ZIP payloads.
      check(
        size >= 25 &&
          u32(data) === 0x46464952 &&
          u32(data + 4) === size - 8 &&
          u32(data + 8) === 0x50424557 &&
          u32(data + 12) === 0x4c385056 &&
          bytes[data + 20] === 47
      );
      const dimensions = u32(data + 21);
      check(
        ((dimensions & 16383) + 1) * (((dimensions >>> 14) & 16383) + 1) <=
          (full ? 1048576 : 131072)
      );
    }
    local = data + size;
    directory += 46 + name.length;
  }
  check(local === u32(end + 16) && directory === end);
}

export async function readSog(
  response: Response,
  signal: AbortSignal,
  onPreview: (bytes: ArrayBuffer) => void
): Promise<ArrayBuffer> {
  signal.throwIfAborted();
  check(response.ok);
  const size = Number(response.headers.get('content-length'));
  check(Number.isSafeInteger(size) && size >= 0 && size <= maxBody);
  check(!!response.body);
  // A proxy may omit Content-Length or report compressed bytes. Grow only
  // when necessary in that case, with the same ceiling on decoded data.
  const expected = response.headers.has('content-encoding') ? 0 : size;
  let bytes = new Uint8Array(expected || 65536);
  const reader = response.body.getReader();
  let used = 0,
    end = -1;
  try {
    while (true) {
      const { done, value } = await reader.read();
      signal.throwIfAborted();
      if (done) break;
      const needed = used + value.length;
      check(needed <= (expected || maxBody));
      if (needed > bytes.length) {
        const larger = new Uint8Array(Math.min(maxBody, Math.max(needed, bytes.length * 2)));
        larger.set(bytes);
        bytes = larger;
      }
      bytes.set(value, used);
      used += value.length;
      if (end === -1 && used >= firstHeader) end = prefix(bytes);
      if (end > 0 && used >= end) {
        const preview = bytes.slice(firstHeader, end);
        validate(preview, false);
        if (!expected || used < expected) onPreview(preview.buffer);
        end = -2;
      }
    }
    check(used > 0 && (!expected || used === expected) && end <= 0);
    if (used !== bytes.length) bytes = bytes.slice(0, used);
    if (end === -2) validate(bytes, true);
    return bytes.buffer;
  } catch (error) {
    void reader.cancel().catch(() => undefined);
    throw error;
  } finally {
    reader.releaseLock();
  }
}
