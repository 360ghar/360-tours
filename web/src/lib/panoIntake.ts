// Check a bounded header in the browser. The worker verifies the decoded original.
export const PANO_ORIGINAL_MAX_BYTES = 200 * 1024 * 1024;
export const PANO_PROBE_BYTES = 262_144;
export const PANO_PROBE_MAX_BYTES = 2 * 1024 * 1024;
export const PANO_ASPECT_TOLERANCE = 0.02;
export const INSTA360_EXPORT_MESSAGE = 'Export as 360 photo from the Insta360 app first';
export const NOT_A_PANORAMA_MESSAGE =
  'This is not a 360 photo. Use a 2:1 equirectangular image or a panorama with 360 photo data.';
export const PANO_CONTENT_TYPES: Record<string, string> = {
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.heic': 'image/heic',
  '.heif': 'image/heif',
};
const allowedTypes = new Set(Object.values(PANO_CONTENT_TYPES));
export interface ImageSize {
  width: number;
  height: number;
}
export interface GPanoInfo {
  projectionType?: string;
  fullPanoWidthPixels?: number;
  fullPanoHeightPixels?: number;
  croppedAreaImageWidthPixels?: number;
  croppedAreaImageHeightPixels?: number;
  croppedAreaLeftPixels?: number;
  croppedAreaTopPixels?: number;
  poseHeadingDegrees?: number;
}
export type PanoRejectCode =
  | 'INSTA360_EXPORT_REQUIRED'
  | 'NOT_A_PANORAMA'
  | 'UNSUPPORTED_TYPE'
  | 'TOO_LARGE'
  | 'EMPTY_FILE'
  | 'PANORAMA_TOO_LARGE';
export type PanoCheck =
  | { status: 'full' }
  | { status: 'partial'; source: 'gpano' | 'aspect' }
  | { status: 'unknown' }
  | { status: 'rejected'; code: PanoRejectCode; message: string };

export function panoContentType(file: Pick<File, 'name' | 'type'>): string | null {
  const type = file.type.toLowerCase();
  if (allowedTypes.has(type)) return type;
  const name = file.name.trimEnd().toLowerCase();
  return PANO_CONTENT_TYPES[name.slice(name.lastIndexOf('.'))] ?? null;
}

export function findXmp(bytes: Uint8Array): string | null {
  const text = new TextDecoder('latin1').decode(bytes);
  for (const tag of ['x:xmpmeta', 'xmpmeta', 'rdf:RDF']) {
    const start = text.indexOf('<' + tag);
    if (start < 0) continue;
    const close = '</' + tag + '>';
    const end = text.indexOf(close, start);
    if (end >= 0) return text.slice(start, end + close.length);
  }
  return null;
}

const cropKeys = [
  'fullPanoWidthPixels',
  'fullPanoHeightPixels',
  'croppedAreaImageWidthPixels',
  'croppedAreaImageHeightPixels',
  'croppedAreaLeftPixels',
  'croppedAreaTopPixels',
] as const;
const gpanoNamespace = 'http://ns.google.com/photos/1.0/panorama/';

export function parseGPano(xmp: string): GPanoInfo | null {
  if (!xmp || xmp.length > PANO_PROBE_MAX_BYTES || xmp.includes('<!') || xmp.includes('\0'))
    return null;
  // Read data only. Never attach elements from the file to the page.
  const xml = new DOMParser().parseFromString(xmp, 'application/xml');
  if (xml.querySelector('parsererror')) return null;
  const values = new Map<string, string>();
  for (const element of xml.getElementsByTagName('*')) {
    if (element.namespaceURI === gpanoNamespace)
      values.set(element.localName, element.textContent?.trim() ?? '');
    for (const attr of element.attributes) {
      if (attr.namespaceURI === gpanoNamespace) values.set(attr.localName, attr.value.trim());
    }
  }
  if (!values.size) return null;
  const info: GPanoInfo = {};
  const type = values.get('ProjectionType');
  if (type) info.projectionType = type.toLowerCase();
  const heading = Number(values.get('PoseHeadingDegrees'));
  if (heading >= 0 && heading <= 360) info.poseHeadingDegrees = heading % 360;
  for (const key of cropKeys) {
    const value = values.get(key[0].toUpperCase() + key.slice(1));
    if (value !== undefined) info[key] = /^\d{1,8}$/.test(value) ? Number(value) : NaN;
  }
  return info;
}

function jpegSize(data: DataView): ImageSize | null {
  let offset = 2;
  while (offset + 3 < data.byteLength) {
    if (data.getUint8(offset) !== 0xff) return null;
    while (offset < data.byteLength && data.getUint8(offset) === 0xff) offset++;
    if (offset + 2 >= data.byteLength) return null;
    const marker = data.getUint8(offset++);
    if (marker === 0xda || marker === 0xd9) return null;
    if (marker === 1 || (marker >= 0xd0 && marker <= 0xd8)) continue;
    const length = data.getUint16(offset);
    if (length < 2) return null;
    if (marker >= 0xc0 && marker <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(marker)) {
      if (length < 7 || offset + 7 > data.byteLength) return null;
      return { width: data.getUint16(offset + 5), height: data.getUint16(offset + 3) };
    }
    offset += length;
  }
  return null;
}

export function readImageSize(bytes: Uint8Array): ImageSize | null {
  const data = new DataView(bytes.buffer, bytes.byteOffset, bytes.length);
  if (bytes[0] === 0xff && bytes[1] === 0xd8) return jpegSize(data);
  if (bytes.length < 24) return null;
  if (
    data.getUint32(0) === 0x89504e47 &&
    data.getUint32(4) === 0x0d0a1a0a &&
    data.getUint32(12) === 0x49484452
  ) {
    return { width: data.getUint32(16), height: data.getUint32(20) };
  }
  if (data.getUint32(0) !== 0x52494646 || data.getUint32(8) !== 0x57454250) return null;
  const chunk = String.fromCharCode(...bytes.subarray(12, 16));
  if (chunk === 'VP8L' && bytes.length >= 25 && bytes[20] === 0x2f) {
    const bits = data.getUint32(21, true);
    return { width: 1 + (bits & 0x3fff), height: 1 + ((bits >>> 14) & 0x3fff) };
  }
  if (bytes.length < 30) return null;
  if (chunk === 'VP8X') {
    const dimension = (i: number) => 1 + data.getUint16(i, true) + (bytes[i + 2] << 16);
    return { width: dimension(24), height: dimension(27) };
  }
  if (chunk === 'VP8 ' && bytes[23] === 157 && bytes[24] === 1 && bytes[25] === 42) {
    return { width: data.getUint16(26, true) & 0x3fff, height: data.getUint16(28, true) & 0x3fff };
  }
  return null;
}

function reject(code: PanoRejectCode, message: string): PanoCheck {
  return { status: 'rejected', code, message };
}

interface HeaderInput {
  filename: string;
  size: number;
  contentType: string | null;
  width: number | null;
  height: number | null;
  gpano: GPanoInfo | null;
}

export function classifyPanorama({
  filename,
  size,
  contentType,
  width: w,
  height: h,
  gpano,
}: HeaderInput): PanoCheck {
  if (/\.ins[pv]$/i.test(filename.trimEnd()))
    return reject('INSTA360_EXPORT_REQUIRED', INSTA360_EXPORT_MESSAGE);
  if (!contentType || !allowedTypes.has(contentType))
    return reject(
      'UNSUPPORTED_TYPE',
      'Invalid file type. Choose a JPEG, PNG, WebP, HEIC or HEIF photo.'
    );
  if (!size) return reject('EMPTY_FILE', 'This file is empty. Choose another photo.');
  if (size > PANO_ORIGINAL_MAX_BYTES) return reject('TOO_LARGE', 'File size exceeds 200 MiB.');
  const invalid = () => reject('NOT_A_PANORAMA', NOT_A_PANORAMA_MESSAGE);
  if (gpano?.projectionType && gpano.projectionType !== 'equirectangular') return invalid();
  if (w == null || h == null) return { status: 'unknown' };
  if (w <= 0 || h <= 0) return invalid();
  const tooLarge = () =>
    reject('PANORAMA_TOO_LARGE', 'Use a panorama of up to 16,384 × 8,192 pixels.');
  if (w * h > 16384 * 8192) return tooLarge();
  if (gpano && cropKeys.some(k => gpano[k] !== undefined)) {
    const [fw, fh, cw, ch, left, top] = cropKeys.map(k => gpano[k] ?? NaN);
    const sizeMatches = Math.abs(w * ch - h * cw) <= 0.01 * Math.max(w * ch, h * cw);
    // A crop may cross the yaw seam. Its left edge must start inside the sphere.
    if (!(
      Math.min(fw, fh, cw, ch) > 0 &&
      Math.abs(fw - 2 * fh) <= PANO_ASPECT_TOLERANCE * fh &&
      cw <= fw &&
      ch <= fh &&
      left >= 0 &&
      left < fw &&
      top >= 0 &&
      top <= fh - ch &&
      sizeMatches
    ))
      return invalid();
    if (cw < 0.99 * fw || ch < 0.99 * fh) return { status: 'partial', source: 'gpano' };
  } else if (w > (2 + PANO_ASPECT_TOLERANCE) * h) {
    return { status: 'partial', source: 'aspect' };
  }
  if (Math.abs(w - 2 * h) > PANO_ASPECT_TOLERANCE * h) return invalid();
  return w > 16384 ? tooLarge() : { status: 'full' };
}

export function readBlobBytes(blob: Blob): Promise<ArrayBuffer> {
  if (blob.arrayBuffer) return blob.arrayBuffer();
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result as ArrayBuffer);
    reader.onerror = () => reject(reader.error);
    reader.readAsArrayBuffer(blob);
  });
}

export async function checkPanoFile(file: File): Promise<PanoCheck> {
  const info = { filename: file.name, size: file.size, contentType: panoContentType(file) };
  const preflight = classifyPanorama({ ...info, width: null, height: null, gpano: null });
  if (preflight.status === 'rejected') return preflight;
  let bytes = new Uint8Array(await readBlobBytes(file.slice(0, PANO_PROBE_BYTES)));
  let size = readImageSize(bytes);
  if (!size && file.size > PANO_PROBE_BYTES) {
    bytes = new Uint8Array(await readBlobBytes(file.slice(0, PANO_PROBE_MAX_BYTES)));
    size = readImageSize(bytes);
  }
  const packet = findXmp(bytes);
  return classifyPanorama({
    ...info,
    width: size?.width ?? null,
    height: size?.height ?? null,
    gpano: packet ? parseGPano(packet) : null,
  });
}
