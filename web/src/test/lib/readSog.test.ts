import { expect, it, vi } from 'vitest';
import { readFileSync } from 'node:fs';
import { readSog } from '@/lib/readSog';
const archive = readFileSync('e2e/fixtures/synthetic.sog');
const end = 41 + archive.readUInt32LE(18);
function stream(bytes: Uint8Array, length = bytes.length) {
  return new Response(
    new ReadableStream({
      start(controller) {
        for (const chunk of [bytes.subarray(0, 22), bytes.subarray(22, end), bytes.subarray(end)])
          controller.enqueue(chunk);
        controller.close();
      },
    }),
    { headers: { 'Content-Length': String(length) } }
  );
}
it.each([archive.length, 0])(
  'extracts a preview before completing a split SOG with length %i',
  async length => {
    const preview = vi.fn();
    const bytes = await readSog(stream(archive, length), new AbortController().signal, preview);
    expect(preview).toHaveBeenCalledOnce();
    expect(Buffer.from(preview.mock.calls[0][0]).equals(archive.subarray(41, end))).toBe(true);
    expect(Buffer.from(bytes).equals(archive)).toBe(true);
  }
);
it('leaves legacy standalone SOGs alone', async () => {
  const standalone = archive.subarray(41, end);
  const preview = vi.fn();
  const bytes = await readSog(stream(standalone), new AbortController().signal, preview);
  expect(Buffer.from(bytes).equals(standalone)).toBe(true);
  expect(preview).not.toHaveBeenCalled();
});
it('rejects truncation, oversized headers and unexpected nested archive paths', async () => {
  const modified = Buffer.from(archive);
  modified[71] = 47;
  for (const response of [
    stream(modified),
    stream(archive, archive.length + 2),
    stream(archive, 100000000),
  ]) {
    await expect(readSog(response, new AbortController().signal, vi.fn())).rejects.toThrow();
  }
});
it('prevents a late full model after cancellation', async () => {
  const cancel = new AbortController();
  await expect(readSog(stream(archive), cancel.signal, () => cancel.abort())).rejects.toThrow();
});
