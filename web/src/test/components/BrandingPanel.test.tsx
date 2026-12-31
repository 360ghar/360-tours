import { beforeEach, describe, expect, it, vi } from 'vitest';
import userEvent from '@testing-library/user-event';
import { fireEvent, render, screen } from '../test-utils';
import { BrandingPanel } from '@/components/features/BrandingPanel';

const uploadFile = vi.hoisted(() => vi.fn());
vi.mock('@/api', () => ({ uploadApi: { uploadFile } }));

async function openLogoTab() {
  render(<BrandingPanel open settings={null} onOpenChange={vi.fn()} onSave={vi.fn()} />);
  await userEvent.click(screen.getByRole('tab', { name: /logo/i }));
  return screen.getByLabelText<HTMLInputElement>('Upload branding logo');
}

describe('BrandingPanel logo', () => {
  beforeEach(() => {
    uploadFile.mockReset();
    URL.createObjectURL = vi.fn(() => 'blob:preview');
    URL.revokeObjectURL = vi.fn();
  });

  it('does not offer or send SVG, which the server refuses', async () => {
    const input = await openLogoTab();
    expect(input.accept).toBe('image/png,image/jpeg,image/webp');
    expect(screen.queryByText(/svg/i)).not.toBeInTheDocument();

    fireEvent.change(input, {
      target: { files: [new File(['<svg/>'], 'logo.svg', { type: 'image/svg+xml' })] },
    });

    expect(await screen.findByRole('alert')).toHaveTextContent('Upload a PNG, JPG, or WebP logo.');
    expect(uploadFile).not.toHaveBeenCalled();
  });

  it("shows the server's reason when an upload fails", async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    uploadFile.mockRejectedValue(
      Object.assign(new Error('Storage quota reached.'), {
        response: {
          status: 400,
          data: { error: { code: 'BAD_REQUEST', message: 'Storage quota reached.', details: null } },
        },
      })
    );
    const input = await openLogoTab();
    fireEvent.change(input, {
      target: { files: [new File(['x'], 'logo.png', { type: 'image/png' })] },
    });

    expect(await screen.findByRole('alert')).toHaveTextContent('Storage quota reached.');
  });
});
