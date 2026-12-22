import { expect, it, describe, vi } from 'vitest';
import {
  checkPanoFile,
  classifyPanorama,
  findXmp,
  parseGPano,
  readImageSize,
  panoContentType,
  INSTA360_EXPORT_MESSAGE,
  PANO_PROBE_BYTES,
  PANO_PROBE_MAX_BYTES,
} from '@/lib/panoIntake';

const ascii = (s: string) => Array.from(new TextEncoder().encode(s));
function jpeg(w: number, h: number, xmp = '', marker = 0xc0) {
  const segment = ascii(xmp);
  const length = segment.length + 2;
  return new Uint8Array([
    255,
    216,
    255,
    225,
    length >> 8,
    length & 255,
    ...segment,
    255,
    marker,
    0,
    11,
    8,
    h >> 8,
    h & 255,
    w >> 8,
    w & 255,
    1,
    1,
    0,
    0,
    255,
    218,
  ]);
}
const picture = (bytes: Uint8Array, name = 'room.jpg') => new File([Uint8Array.from(bytes)], name);
function packet(element = false) {
  const fields = {
    FullPanoWidthPixels: 8000,
    FullPanoHeightPixels: 4000,
    CroppedAreaImageWidthPixels: 3000,
    CroppedAreaImageHeightPixels: 2000,
    CroppedAreaLeftPixels: 7400,
    CroppedAreaTopPixels: 0,
    PoseHeadingDegrees: 20.5,
  };
  const text = Object.entries(fields)
    .map(([key, value]) =>
      element ? `<GPano:${key}>${value}</GPano:${key}>` : `GPano:${key}="${value}"`
    )
    .join(' ');
  return `<x:xmpmeta xmlns:x="adobe:ns:meta/" xmlns:GPano="http://ns.google.com/photos/1.0/panorama/">${element ? text : '<entry ' + text + '/>'}</x:xmpmeta>`;
}

describe('panorama intake', () => {
  it.each([
    [2, 1, 'full'],
    [198, 100, 'full'],
    [202, 100, 'full'],
    [3, 1, 'partial'],
    [4, 3, 'rejected'],
  ] as const)('classifies JPEG %ix%i as %s', async (w, h, status) => {
    const check = await checkPanoFile(picture(jpeg(w, h)));
    expect(check.status).toBe(status);
    if (status === 'partial') expect(check).toMatchObject({ source: 'aspect' });
    if (status === 'rejected') expect(check).toMatchObject({ code: 'NOT_A_PANORAMA' });
  });
  it.each([false, true])(
    'accepts valid GPano crops across the seam (elements %s)',
    async element => {
      const xml = packet(element);
      const bytes = jpeg(1500, 1000, xml, 0xc2);
      expect(findXmp(bytes)).toBe(xml);
      expect(parseGPano(xml)).toMatchObject({
        fullPanoWidthPixels: 8000,
        croppedAreaTopPixels: 0,
        poseHeadingDegrees: 20.5,
      });
      expect(await checkPanoFile(picture(bytes))).toEqual({ status: 'partial', source: 'gpano' });
    }
  );
  it('applies crop bounds to a 2:1 image, checks full bounds, projection and sizes', async () => {
    const xml = packet().replace('3000', '4000');
    const full = xml
      .replace(
        '4000" GPano:CroppedAreaImageHeightPixels="2000',
        '7980" GPano:CroppedAreaImageHeightPixels="3990'
      )
      .replace('7400', '0');
    expect(await checkPanoFile(picture(jpeg(2000, 1000, xml)))).toMatchObject({
      status: 'partial',
    });
    expect(await checkPanoFile(picture(jpeg(2000, 1000, full)))).toEqual({ status: 'full' });
    for (const bad of [
      xml.replace('7400', '9000'),
      xml.replace('2000', '0'),
      xml.replace('2000', '3000'),
      xml.replace('<entry', '<entry GPano:ProjectionType="rectilinear"'),
    ]) {
      expect(await checkPanoFile(picture(jpeg(2000, 1000, bad)))).toMatchObject({
        code: 'NOT_A_PANORAMA',
      });
    }
    expect(findXmp(asciiBytes('<x:xmpmeta>'))).toBeNull();
    expect(parseGPano('<x/>')).toBeNull();
    expect(parseGPano('<!DOCTYPE x><x/>')).toBeNull();
  });
  it('reads PNG, WebP variants and JPEG frame headers without decoding pixels', () => {
    const png = new Uint8Array([
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      0,
      0,
      0,
      13,
      ...ascii('IHDR'),
      0,
      0,
      4,
      0,
      0,
      0,
      2,
      0,
    ]);
    expect(readImageSize(png)).toEqual({ width: 1024, height: 512 });
    const webp = (chunk: string, payload: number[]) =>
      new Uint8Array([
        ...ascii('RIFF'),
        22,
        0,
        0,
        0,
        ...ascii('WEBP' + chunk),
        10,
        0,
        0,
        0,
        ...payload,
      ]);
    for (const bytes of [
      webp('VP8 ', [0, 0, 0, 157, 1, 42, 16, 0, 8, 0]),
      webp('VP8L', [47, 15, 192, 1, 0]),
      webp('VP8X', [0, 0, 0, 0, 15, 0, 0, 7, 0, 0]),
      jpeg(16, 8, '', 0xc9),
    ]) {
      expect(readImageSize(bytes)).toEqual({ width: 16, height: 8 });
    }
    for (const truncated of [
      png.slice(0, 23),
      new Uint8Array([255, 216, 255, 225, 0, 0]),
      jpeg(2, 1).slice(0, 11),
      jpeg(2, 1, '', 0xda),
      webp('VP8X', [1]),
    ]) {
      expect(readImageSize(truncated)).toBeNull();
    }
  });
  it('uses bounded reads for unknown HEIC and large metadata blocks', async () => {
    const heic = picture(asciiBytes('....ftypheic'), 'room.HEIC');
    expect(await checkPanoFile(heic)).toEqual({ status: 'unknown' });
    expect(panoContentType(heic)).toBe('image/heic');
    expect(panoContentType({ name: 'room.HEIF', type: 'application/octet-stream' })).toBe(
      'image/heif'
    );
    const large = new File([new Uint8Array(PANO_PROBE_MAX_BYTES + 400)], 'large.jpg');
    const slice = vi.spyOn(large, 'slice');
    expect(await checkPanoFile(large)).toEqual({ status: 'unknown' });
    expect(slice.mock.calls).toEqual([
      [0, PANO_PROBE_BYTES],
      [0, PANO_PROBE_MAX_BYTES],
    ]);
  });
  it('rejects raw, unsupported, empty and over-limit files before reading', async () => {
    for (const [name, size, code] of [
      ['a.insp', 0, 'INSTA360_EXPORT_REQUIRED'],
      ['b.INSV ', 5, 'INSTA360_EXPORT_REQUIRED'],
      ['x.svg', 2, 'UNSUPPORTED_TYPE'],
      ['x.jpg', 0, 'EMPTY_FILE'],
      ['x.png', 201 * 1024 * 1024, 'TOO_LARGE'],
    ] as const) {
      const file = new File([], name);
      Object.defineProperty(file, 'size', { value: size });
      const read = vi.spyOn(file, 'slice');
      const result = await checkPanoFile(file);
      expect(result).toMatchObject({ status: 'rejected', code });
      if (code === 'INSTA360_EXPORT_REQUIRED')
        expect(result).toMatchObject({ message: INSTA360_EXPORT_MESSAGE });
      expect(read).not.toHaveBeenCalled();
    }
    expect(
      classifyPanorama({
        filename: 'big.jpg',
        size: 50,
        contentType: 'image/jpeg',
        width: 16386,
        height: 8193,
        gpano: null,
      })
    ).toMatchObject({ status: 'rejected' });
  });
});
function asciiBytes(s: string) {
  return Uint8Array.from(ascii(s));
}
