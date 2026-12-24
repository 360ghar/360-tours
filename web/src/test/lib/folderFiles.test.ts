import { expect, it } from 'vitest';
import {
  filesFromList,
  filesFromDataTransfer,
  sortPickedFiles,
  isSkippedPath,
  sceneTitleFromPath,
} from '@/lib/folderFiles';
const image = (name: string) => new File(['image'], name, { type: 'image/jpeg' });
function leaf(name: string) {
  return {
    name,
    isFile: true,
    isDirectory: false,
    file: (done: (file: File) => void) => done(image(name)),
  };
}
function folder(name: string, batches: unknown[][]) {
  return {
    name,
    isFile: false,
    isDirectory: true,
    createReader: () => ({
      readEntries: (done: (entries: unknown[]) => void) => done(batches.shift() ?? []),
    }),
  };
}

it('collects every batch including nested paths, then sorts naturally without changing the original list', async () => {
  const root = folder('floor 1', [
    [leaf('room10.jpg')],
    [folder('upstairs', [[leaf('room.jpg')]]), leaf('room2.jpg')],
  ]);
  const dt = { items: [{ webkitGetAsEntry: () => root }] } as unknown as DataTransfer;
  const files = await filesFromDataTransfer(dt);
  expect(files).toHaveLength(3);
  expect(sortPickedFiles(files).map(f => f.relativePath)).toEqual([
    'floor 1/room2.jpg',
    'floor 1/room10.jpg',
    'floor 1/upstairs/room.jpg',
  ]);
  expect(files[0].relativePath).toBe('floor 1/room10.jpg');
});
it('reads a dropped file synchronously when entry access is unavailable', async () => {
  const file = image('kitchen.jpg');
  Object.defineProperty(file, 'webkitRelativePath', { value: 'flat/kitchen.jpg' });
  const dt = { items: [], files: [file] } as unknown as DataTransfer;
  expect(await filesFromDataTransfer(dt)).toEqual(filesFromList([file]));
  expect(filesFromList([file])[0].relativePath).toBe('flat/kitchen.jpg');
});
it('skips hidden paths and uses readable, bounded titles', () => {
  for (const path of ['.DS_Store', 'floor/.directory/a.jpg', '__MACOSX/x.jpg', 'floor/.thumb.jpg'])
    expect(isSkippedPath(path)).toBe(true);
  expect(isSkippedPath('floor/kitchen.png')).toBe(false);
  expect(sceneTitleFromPath('floor/Room.1.jpg', 12)).toBe('Room.1');
  expect(sceneTitleFromPath('floor/Room.1.jpg', 4)).toBe('Room');
});
