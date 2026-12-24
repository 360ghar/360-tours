import { useAuthStore } from '@/stores';
import { makeUser } from '@/test/fixtures';
import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { render, waitFor, fireEvent, screen } from '../test-utils';

// Mock the API barrel so no upload/scene-creation network calls can fire.
vi.mock('@/api', () => ({
  toursApi: {
    createScene: vi.fn().mockResolvedValue({}),
  },
  uploadApi: {
    uploadFile: vi.fn().mockResolvedValue({
      public_url: 'https://example.com/uploaded.jpg',
    }),
  },
}));

import { BulkUploader } from '@/components/features/BulkUploader';
import { toursApi, uploadApi } from '@/api';

const createImageFile = (name: string) =>
  new File(['fake-image-bytes'], name, { type: 'image/jpeg' });

const createOversizedImageFile = (name: string) =>
  ({
    name,
    type: 'image/jpeg',
    size: 200 * 1024 * 1024 + 1,
  }) as File;

describe('BulkUploader preview URL cleanup', () => {
  const originalCreateObjectURL = URL.createObjectURL;
  const originalRevokeObjectURL = URL.revokeObjectURL;

  let createObjectURLSpy: ReturnType<typeof vi.fn>;
  let revokeObjectURLSpy: ReturnType<typeof vi.fn>;

  beforeEach(() => {
    useAuthStore.setState({ user: makeUser() });
    let counter = 0;
    createObjectURLSpy = vi.fn(() => `blob:mock-preview-${++counter}`);
    revokeObjectURLSpy = vi.fn();
    URL.createObjectURL = createObjectURLSpy as typeof URL.createObjectURL;
    URL.revokeObjectURL = revokeObjectURLSpy as typeof URL.revokeObjectURL;
  });

  afterEach(() => {
    URL.createObjectURL = originalCreateObjectURL;
    URL.revokeObjectURL = originalRevokeObjectURL;
  });

  it('does not expose unprocessed images through preview URLs', async () => {
    const { unmount } = render(<BulkUploader tourId="tour-1" open onOpenChange={vi.fn()} />);

    // The dialog renders a hidden multi-file input (portaled to document.body).
    const fileInput = document.querySelector<HTMLInputElement>('input[type="file"]');
    expect(fileInput).not.toBeNull();

    const fileA = createImageFile('panorama-a.jpg');
    const fileB = createImageFile('panorama-b.jpg');

    fireEvent.change(fileInput!, { target: { files: [fileA, fileB] } });

    await waitFor(() => {
      expect(screen.getByText(/2 files selected/)).toBeInTheDocument();
    });

    expect(createObjectURLSpy).not.toHaveBeenCalled();
    unmount();
    expect(revokeObjectURLSpy).not.toHaveBeenCalled();
  });

  it('does not offer retry for validation failures', async () => {
    render(<BulkUploader tourId="tour-1" open onOpenChange={vi.fn()} />);

    const fileInput = document.querySelector<HTMLInputElement>('input[type="file"]');
    expect(fileInput).not.toBeNull();

    fireEvent.change(fileInput!, { target: { files: [createOversizedImageFile('huge.jpg')] } });

    await waitFor(() => {
      expect(screen.getByText(/1 file selected/)).toBeInTheDocument();
    });

    fireEvent.click(screen.getByRole('checkbox'));
    fireEvent.click(screen.getByRole('button', { name: 'Upload 1 file' }));
    expect(await screen.findByText(/File size exceeds/i)).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /retry failed/i })).not.toBeInTheDocument();
  });

  it('does not create scenes for invalid files', async () => {
    render(<BulkUploader tourId="tour-1" open onOpenChange={vi.fn()} />);

    const fileInput = document.querySelector<HTMLInputElement>('input[type="file"]');
    fireEvent.change(fileInput!, {
      target: { files: [new File(['x'], 'notes.txt', { type: 'text/plain' })] },
    });

    await waitFor(() => {
      expect(screen.getByText(/1 file skipped/i)).toBeInTheDocument();
    });

    expect(toursApi.createScene).not.toHaveBeenCalled();
    expect(uploadApi.uploadFile).not.toHaveBeenCalled();
  });
});

it('requires fresh consent for a changed folder selection', () => {
  useAuthStore.setState({ user: makeUser() });
  render(<BulkUploader tourId="tour" open onOpenChange={vi.fn()} />);
  const input = document.querySelector('input[webkitdirectory]')!;
  fireEvent.change(input, { target: { files: [createImageFile('room.jpg')] } });
  fireEvent.click(screen.getByRole('checkbox'));
  expect(screen.getByRole('button', { name: 'Upload 1 file' })).toBeEnabled();
  fireEvent.change(input, { target: { files: [createImageFile('hall.jpg')] } });
  expect(screen.getByRole('button', { name: 'Upload 2 files' })).toBeDisabled();
});
