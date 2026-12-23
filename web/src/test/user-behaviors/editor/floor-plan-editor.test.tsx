import { act, cleanup } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen, waitFor } from '../../test-utils';
import { accountSignal, purgeAccountStorage } from '@/lib/accountStorage';
import { useUIStore } from '@/stores';
import { FloorPlanEditor } from '@/components/features/FloorPlanEditor';
import { makeFloorPlan, makeScene } from '@/test/fixtures';
import type { FloorPlan, Scene } from '@/types';

const uploadFileMock = vi.hoisted(() => vi.fn());
const confirmMock = vi.hoisted(() => vi.fn());

vi.mock('@/lib/r2Upload', () => ({
  uploadTourFile: (...args: unknown[]) => uploadFileMock(...args),
}));

// The real confirm() opens the app-wide dialog; here it answers directly.
vi.mock('@/stores', async importActual => {
  const actual = await importActual<typeof import('@/stores')>();
  return { ...actual, confirm: (...args: unknown[]) => confirmMock(...args) };
});

const floorPlans: FloorPlan[] = [
  makeFloorPlan({ id: 'floor-1', name: 'Ground Floor', image_url: '', floor_number: 1 }),
];

const scenes: Scene[] = [
  makeScene({
    id: 'scene-1',
    title: 'Living Room',
    image_url: 'https://example.com/living.jpg',
  }),
];

// Mutate only the header for dimension tests. JSDOM has no image decoder.
function png(width = 1, height = 1, type = 'image/png', animated = false) {
  const bytes = Uint8Array.from(
    atob(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='
    ),
    c => c.charCodeAt(0)
  );
  const view = new DataView(bytes.buffer);
  view.setUint32(16, width);
  view.setUint32(20, height);
  if (animated) view.setUint32(37, 0x6163544c); // acTL
  return new File([bytes], 'floor.png', { type });
}

function editor() {
  return render(
    <FloorPlanEditor
      tourId="tour-1"
      open
      onOpenChange={vi.fn()}
      floorPlans={floorPlans}
      scenes={scenes}
      onSave={vi.fn()}
    />
  );
}

function selectFile(file: File) {
  const input = document.querySelector<HTMLInputElement>('input[type="file"]')!;
  fireEvent.change(input, { target: { files: [file] } });
}

function pending<T>() {
  let resolve!: (value: T) => void;
  const promise = new Promise<T>(done => {
    resolve = done;
  });
  return { promise, resolve };
}

const close = vi.fn();

describe('Floor plan editor behavior', () => {
  beforeEach(() => {
    uploadFileMock.mockReset();
    close.mockReset();
    vi.stubGlobal('createImageBitmap', vi.fn().mockResolvedValue({ width: 1, height: 1, close }));
    vi.stubGlobal(
      'URL',
      Object.assign(class extends URL {}, {
        createObjectURL: vi.fn(() => 'blob:floor-preview'),
        revokeObjectURL: vi.fn(),
      })
    );
    confirmMock.mockReset();
    confirmMock.mockResolvedValue(true);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
  });

  afterEach(() => {
    cleanup();
    vi.restoreAllMocks();
    vi.unstubAllGlobals();
  });

  it('does not persist a temporary blob URL when floor-plan image upload fails', async () => {
    uploadFileMock.mockRejectedValue(new Error('Upload unavailable'));
    const onSave = vi.fn();

    render(
      <FloorPlanEditor
        tourId="tour-1"
        open
        onOpenChange={vi.fn()}
        floorPlans={floorPlans}
        scenes={scenes}
        onSave={onSave}
      />
    );

    const fileInput = document.querySelector<HTMLInputElement>('input[type="file"]');
    expect(fileInput).not.toBeNull();

    fireEvent.change(fileInput!, {
      target: {
        files: [png()],
      },
    });

    expect(await screen.findByText('Upload unavailable')).toBeInTheDocument();

    // A plan with no uploaded image cannot be saved: the server rejects an empty
    // image_url, and a temporary blob URL is never sent in its place.
    const saveButton = screen.getByRole('button', { name: /save floor plans/i });
    expect(saveButton).toBeDisabled();
    expect(screen.getByText(/Upload an image for Ground Floor before saving/)).toBeInTheDocument();

    fireEvent.click(saveButton);
    expect(onSave).not.toHaveBeenCalled();
  });

  it('saves the uploaded image URL and the markers it holds', async () => {
    uploadFileMock.mockResolvedValue({ key: 'private/tour-1/floor.png' });
    const onSave = vi.fn().mockResolvedValue(undefined);

    render(
      <FloorPlanEditor
        tourId="tour-1"
        open
        onOpenChange={vi.fn()}
        floorPlans={floorPlans}
        scenes={scenes}
        onSave={onSave}
      />
    );

    const fileInput = document.querySelector<HTMLInputElement>('input[type="file"]');
    fireEvent.change(fileInput!, {
      target: { files: [png()] },
    });

    const saveButton = screen.getByRole('button', { name: /save floor plans/i });
    await waitFor(() => expect(saveButton).toBeEnabled());
    expect(uploadFileMock).toHaveBeenCalledWith(
      'tour-1',
      expect.any(File),
      expect.objectContaining({
        kind: 'floor_plan',
        contentType: 'image/png',
        signal: expect.any(AbortSignal),
      })
    );
    expect(screen.getByAltText('Ground Floor')).toHaveAttribute('src', 'blob:floor-preview');

    fireEvent.click(saveButton);

    await waitFor(() => expect(onSave).toHaveBeenCalledTimes(1));
    const saved = onSave.mock.calls[0][0] as Array<{ id: string; image_url: string }>;
    expect(saved[0]).toMatchObject({
      id: 'floor-1',
      image_url: 'r2://private/tour-1/floor.png',
    });
  });

  it.each([
    ['empty', new File([], 'empty.png', { type: 'image/png' })],
    ['PDF', new File(['%PDF'], 'plan.pdf', { type: 'application/pdf' })],
    ['wrong MIME', png(1, 1, 'image/jpeg')],
    ['APNG', png(1, 1, 'image/png', true)],
    [
      'animated WebP',
      new File(['RIFF....WEBPVP8X....\x02.........'], 'plan.webp', { type: 'image/webp' }),
    ],
    ['invalid header', new File(['broken'], 'plan.png', { type: 'image/png' })],
    ['width', png(12001, 1)],
    ['height', png(1, 12001)],
    ['pixel count', png(8000, 4001)],
    ['byte size', Object.defineProperty(png(), 'size', { value: 16 * 1024 ** 2 + 1 })],
  ] as const)('rejects %s before allocating a bitmap or requesting a ticket', async (_, file) => {
    editor();
    selectFile(file);
    expect(await screen.findByText(/Choose a valid, still|12,000 pixels/)).toBeVisible();
    expect(createImageBitmap).not.toHaveBeenCalled();
    expect(uploadFileMock).not.toHaveBeenCalled();
  });

  it.each([
    [12000, 1],
    [1, 12000],
    [8000, 4000],
  ])('accepts the inclusive %i by %i boundary', async (width, height) => {
    vi.mocked(createImageBitmap).mockResolvedValue({ width, height, close });
    uploadFileMock.mockResolvedValue({ key: 'plan' });
    editor();
    const file = png(width, height);
    selectFile(file);
    await screen.findByAltText('Ground Floor');
    expect(close).toHaveBeenCalledOnce();
    expect(uploadFileMock).toHaveBeenCalledOnce();
  });

  it('releases an oversized decoded bitmap, then accepts a valid retry', async () => {
    vi.mocked(createImageBitmap).mockResolvedValueOnce({ width: 8001, height: 4000, close });
    uploadFileMock.mockResolvedValue({ key: 'plan' });
    editor();
    selectFile(png());
    expect(await screen.findByText(/32 million/)).toBeVisible();
    expect(close).toHaveBeenCalledOnce();
    expect(uploadFileMock).not.toHaveBeenCalled();
    selectFile(png());
    await screen.findByAltText('Ground Floor');
    expect(close).toHaveBeenCalledTimes(2);
    expect(uploadFileMock).toHaveBeenCalledOnce();
  });

  it('keeps a confirmed preview through a corrupt replacement and releases it on sign-out', async () => {
    uploadFileMock.mockResolvedValue({ key: 'plan' });
    editor();
    selectFile(png());
    const preview = await screen.findByAltText('Ground Floor');
    vi.mocked(createImageBitmap).mockRejectedValueOnce(Error('Decode failed'));
    selectFile(png());
    expect(await screen.findByRole('alert')).toHaveTextContent('valid');
    expect(uploadFileMock).toHaveBeenCalledOnce();
    expect(preview).toHaveAttribute('src', 'blob:floor-preview');
    act(() => purgeAccountStorage());
    expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:floor-preview');
    expect(preview).not.toBeInTheDocument();
  });

  it('clears the draft and aborts a replacement on every account switch without remounting', async () => {
    editor();
    act(() => purgeAccountStorage());
    const add = screen.getByRole('button', { name: 'Add floor plan' });
    fireEvent.click(add);
    uploadFileMock.mockResolvedValueOnce({ key: 'second-owner' });
    selectFile(png());
    const preview = await screen.findByAltText('Floor 1');
    fireEvent.click(screen.getByRole('button', { name: 'Place marker for Living Room' }));
    expect(screen.getByLabelText('Cancel marker placement')).toBeVisible();

    const previous = pending<{ key: string }>();
    uploadFileMock.mockReturnValueOnce(previous.promise);
    selectFile(png());
    await waitFor(() => expect(uploadFileMock).toHaveBeenCalledTimes(2));
    const replacement = uploadFileMock.mock.calls[1][2];
    act(() => purgeAccountStorage());
    expect(replacement.signal.aborted).toBe(true);
    expect(preview).not.toBeInTheDocument();
    expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:floor-preview');
    expect(screen.queryByDisplayValue('Floor 1')).toBeNull();

    fireEvent.click(add);
    const next = pending<{ key: string }>();
    uploadFileMock.mockReturnValueOnce(next.promise);
    selectFile(png());
    await waitFor(() => expect(uploadFileMock).toHaveBeenCalledTimes(3));
    await act(async () => previous.resolve({ key: 'obsolete' }));
    expect(document.querySelector('input[type="file"]')).toBeDisabled();
    expect(URL.createObjectURL).toHaveBeenCalledOnce();
    await act(async () => next.resolve({ key: 'third-owner' }));
    const current = await screen.findByAltText('Floor 1');
    expect(screen.queryByLabelText('Cancel marker placement')).toBeNull();
    expect(current).toBeVisible();
    expect(URL.createObjectURL).toHaveBeenCalledTimes(2);
    act(() => purgeAccountStorage());
    expect(current).not.toBeInTheDocument();
    expect(URL.revokeObjectURL).toHaveBeenCalledTimes(2);
  });

  it('ignores a previous account’s delete confirmation instead of restoring its other plans', async () => {
    editor();
    fireEvent.click(screen.getByRole('button', { name: 'Add floor plan' }));
    const deletion = pending<boolean>();
    confirmMock.mockReturnValueOnce(deletion.promise);
    fireEvent.click(screen.getByRole('button', { name: 'Delete Floor 2' }));
    act(() => purgeAccountStorage());
    await act(async () => deletion.resolve(true));
    expect(screen.queryByDisplayValue('Ground Floor')).toBeNull();
    expect(screen.getByText(/no floor plans yet/i)).toBeVisible();
  });

  it.each(['floor change', 'unmount', 'account change'])(
    'discards a late decode after %s',
    async event => {
      let resolve!: (value: ImageBitmap) => void;
      vi.mocked(createImageBitmap).mockReturnValueOnce(
        new Promise(done => {
          resolve = done;
        })
      );
      const view = editor();
      selectFile(png());
      await waitFor(() => expect(createImageBitmap).toHaveBeenCalledOnce());
      if (event === 'unmount') view.unmount();
      else if (event === 'account change') act(() => purgeAccountStorage());
      else fireEvent.click(screen.getByRole('button', { name: 'Add floor plan' }));
      await act(async () => resolve({ width: 1, height: 1, close }));
      expect(close).toHaveBeenCalledOnce();
      expect(uploadFileMock).not.toHaveBeenCalled();
    }
  );

  it('discards a late upload after moving to another floor', async () => {
    let resolve!: (receipt: { key: string }) => void;
    uploadFileMock.mockReturnValueOnce(
      new Promise(done => {
        resolve = done;
      })
    );
    editor();
    selectFile(png());
    await waitFor(() => expect(uploadFileMock).toHaveBeenCalledOnce());
    fireEvent.click(screen.getByRole('button', { name: 'Add floor plan' }));
    expect(uploadFileMock.mock.calls[0][2].signal.aborted).toBe(true);
    await act(async () => resolve({ key: 'obsolete' }));
    fireEvent.click(screen.getByRole('button', { name: 'Select Ground Floor' }));
    expect(screen.queryByAltText('Ground Floor')).toBeNull();
    expect(URL.createObjectURL).not.toHaveBeenCalled();
  });

  it('releases the temporary image URL if fallback decoding is cancelled', async () => {
    vi.stubGlobal('createImageBitmap', undefined);
    const view = editor();
    selectFile(png());
    await waitFor(() => expect(URL.createObjectURL).toHaveBeenCalledOnce());
    view.unmount();
    await waitFor(() => expect(URL.revokeObjectURL).toHaveBeenCalledWith('blob:floor-preview'));
    expect(uploadFileMock).not.toHaveBeenCalled();
  });

  it('keeps a failed save open and lets the active owner retry', async () => {
    const onSave = vi
      .fn()
      .mockRejectedValueOnce(new Error('Unavailable'))
      .mockResolvedValue(undefined);
    const onOpenChange = vi.fn();
    useUIStore.getState().clearToasts();
    render(
      <FloorPlanEditor
        tourId="tour-1"
        open
        onOpenChange={onOpenChange}
        floorPlans={[makeFloorPlan()]}
        scenes={scenes}
        onSave={onSave}
      />
    );

    const save = screen.getByRole('button', { name: 'Save Floor Plans' });
    fireEvent.click(save);
    await waitFor(() =>
      expect(useUIStore.getState().toasts.at(-1)?.title).toBe('Failed to save floor plans')
    );
    expect(onOpenChange).not.toHaveBeenCalled();
    expect(save).toBeEnabled();
    fireEvent.click(save);
    await waitFor(() => expect(onOpenChange).toHaveBeenCalledWith(false));
    expect(onSave).toHaveBeenLastCalledWith(expect.any(Array), accountSignal());
  });

  it('hides the generate action when the caller does not offer one', () => {
    render(
      <FloorPlanEditor
        tourId="tour-1"
        open
        onOpenChange={vi.fn()}
        floorPlans={floorPlans}
        scenes={scenes}
        onSave={vi.fn()}
      />
    );

    expect(screen.queryByTestId('generate-floor-plan')).not.toBeInTheDocument();
  });

  it('draws a plan from the tour, and asks first when unsaved edits would be lost', async () => {
    const onGenerate = vi.fn().mockResolvedValue(undefined);

    render(
      <FloorPlanEditor
        tourId="tour-1"
        open
        onOpenChange={vi.fn()}
        floorPlans={floorPlans}
        scenes={scenes}
        onSave={vi.fn()}
        onGenerate={onGenerate}
      />
    );

    // Nothing has been edited, so the first click goes straight through.
    fireEvent.click(screen.getByTestId('generate-floor-plan'));
    await waitFor(() => expect(onGenerate).toHaveBeenCalledTimes(1));
    expect(confirmMock).not.toHaveBeenCalled();

    // A floor added here exists only in the dialog, so it needs a warning.
    fireEvent.click(screen.getByRole('button', { name: /add floor plan/i }));
    confirmMock.mockResolvedValue(false);
    fireEvent.click(screen.getByTestId('generate-floor-plan'));
    await waitFor(() => expect(confirmMock).toHaveBeenCalledTimes(1));
    expect(onGenerate).toHaveBeenCalledTimes(1);

    confirmMock.mockResolvedValue(true);
    fireEvent.click(screen.getByTestId('generate-floor-plan'));
    await waitFor(() => expect(onGenerate).toHaveBeenCalledTimes(2));
  });
});
