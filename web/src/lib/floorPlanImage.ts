import { readBlobBytes, readImageSize, type ImageSize } from './panoIntake';

const invalidImage = 'Choose a valid, still JPEG, PNG or WebP floor plan up to 16 MiB.';

function checkSize({ width, height }: ImageSize) {
  if (!(width > 0 && height > 0)) throw Error(invalidImage);
  if (Math.max(width, height) > 12_000 || width * height > 32_000_000) {
    throw Error('Use a floor plan up to 12,000 pixels per side and 32 million pixels overall.');
  }
}

// readImageSize recognizes only JPEG, PNG and WebP. Check the declared MIME
// against the recognized format and reject animation before decoding frame 1.
function stillImage(bytes: Uint8Array, mime: string) {
  if (bytes[0] === 0xff) return mime === 'image/jpeg';
  if (bytes[0] === 0x52) {
    // WebP animation is bit 1 of the VP8X feature flags.
    return mime === 'image/webp' && !(bytes[15] === 0x58 && bytes[20] & 2);
  }
  if (mime !== 'image/png') return false;
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  for (let i = 8; i + 12 <= bytes.length; i += 12 + view.getUint32(i)) {
    const type = view.getUint32(i + 4);
    if (type === 0x6163544c) return false; // APNG acTL always precedes IDAT.
    if (type === 0x49444154) return true;
  }
  return false;
}

async function decodeImage(file: File, signal: AbortSignal): Promise<ImageSize> {
  if (typeof createImageBitmap === 'function') {
    const bitmap = await createImageBitmap(file);
    try {
      return { width: bitmap.width, height: bitmap.height };
    } finally {
      bitmap.close();
    }
  }

  const image = new Image();
  const url = URL.createObjectURL(file);
  let cancel: () => void;
  try {
    await new Promise<void>((resolve, reject) => {
      cancel = () => reject(Error(invalidImage));
      image.onload = () => resolve();
      image.onerror = cancel;
      signal.addEventListener('abort', cancel, { once: true });
      image.src = url;
    });
    return { width: image.naturalWidth, height: image.naturalHeight };
  } finally {
    signal.removeEventListener('abort', cancel!);
    image.onload = image.onerror = null;
    image.removeAttribute('src');
    URL.revokeObjectURL(url);
  }
}

/** Check the bounded file before requesting a ticket. The server verifies it again on save. */
export async function checkFloorPlanImage(file: File, signal: AbortSignal) {
  if (
    !['image/jpeg', 'image/png', 'image/webp'].includes(file.type) ||
    !file.size ||
    file.size > 16 * 1024 ** 2
  )
    throw Error(invalidImage);
  const bytes = new Uint8Array(await readBlobBytes(file));
  if (signal.aborted) return;
  const size = readImageSize(bytes);
  if (!size || !stillImage(bytes, file.type)) throw Error(invalidImage);
  // Reject oversized headers before asking the browser to allocate the raster.
  checkSize(size);
  const decoded = await decodeImage(file, signal).catch(() => {
    throw Error(invalidImage);
  });
  checkSize(decoded);
}
