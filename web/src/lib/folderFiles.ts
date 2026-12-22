export interface PickedFile {
  file: File;
  relativePath: string;
}

export function filesFromList(list: FileList | File[]): PickedFile[] {
  return Array.from(list, file => ({ file, relativePath: file.webkitRelativePath || file.name }));
}

async function collectEntry(entry: FileSystemEntry, parent: string): Promise<PickedFile[]> {
  const relativePath = parent + entry.name;
  if (entry.isFile) {
    const file = await new Promise<File>((resolve, reject) =>
      (entry as FileSystemFileEntry).file(resolve, reject)
    );
    return [{ file, relativePath }];
  }
  if (!entry.isDirectory) return [];
  const reader = (entry as FileSystemDirectoryEntry).createReader();
  const files: PickedFile[] = [];
  // Chromium can return just the first 100 entries. Only an empty read ends a directory.
  for (;;) {
    const batch = await new Promise<FileSystemEntry[]>((resolve, reject) =>
      reader.readEntries(resolve, reject)
    );
    if (!batch.length) return files;
    for (const child of batch) files.push(...(await collectEntry(child, relativePath + '/')));
  }
}

export async function filesFromDataTransfer(dt: DataTransfer): Promise<PickedFile[]> {
  // The browser revokes access to DataTransfer at the end of the drop event.
  const entries = Array.from(
    dt.items ?? [],
    item => item.webkitGetAsEntry?.() ?? item.getAsFile?.()
  );
  if (!entries.some(Boolean)) return filesFromList(dt.files);
  const files: PickedFile[] = [];
  for (const entry of entries) {
    if (!entry) continue;
    if ('isFile' in entry) files.push(...(await collectEntry(entry, '')));
    else files.push(...filesFromList([entry]));
  }
  return files;
}

export function isSkippedPath(relativePath: string): boolean {
  return relativePath.split('/').some(part => part.startsWith('.') || part === '__MACOSX');
}
export function sortPickedFiles(files: PickedFile[]): PickedFile[] {
  const collator = new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' });
  return [...files].sort((a, b) => collator.compare(a.relativePath, b.relativePath));
}
export function sceneTitleFromPath(relativePath: string, maxLength: number): string {
  const base = relativePath.split('/').at(-1) ?? '';
  return Array.from(base.replace(/\.[^/.]+$/, '').trim())
    .slice(0, maxLength)
    .join('');
}
