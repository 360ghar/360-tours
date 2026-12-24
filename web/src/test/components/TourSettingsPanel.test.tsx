import { afterEach, describe, expect, it, vi } from 'vitest';
import { useState } from 'react';
import { fireEvent, render, screen, userEvent, waitFor } from '../test-utils';
import { TourSettingsPanel, type TourSettingsSave } from '@/components/features/TourSettingsPanel';
import { propertiesApi } from '@/api';
import { makeProperty, makeTour } from '@/test/fixtures';
import type { Tour } from '@/types';

const baseTour: Tour = makeTour({
  title: 'Original Tour',
  description: 'Original description',
});

function Harness({
  tour,
  onSave = vi.fn(),
}: {
  tour: Tour;
  onSave?: (save: TourSettingsSave) => void;
}) {
  const [open, setOpen] = useState(true);
  return (
    <>
      <button onClick={() => setOpen(true)}>Open Settings</button>
      <TourSettingsPanel
        open={open}
        onOpenChange={setOpen}
        tour={tour}
        scenes={[]}
        onSave={onSave}
      />
    </>
  );
}

describe('TourSettingsPanel', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  function mockProperties() {
    return vi
      .spyOn(propertiesApi, 'getMyProperties')
      .mockResolvedValue([
        makeProperty({ id: 7, title: 'Sea View Flat' }),
        makeProperty({ id: 8, title: 'Garden Villa' }),
      ]);
  }

  it('keeps the embed tab but withholds links and code until the tour is shareable', async () => {
    mockProperties();
    render(<Harness tour={baseTour} />);
    await userEvent.click(screen.getByRole('tab', { name: 'Embed' }));
    expect(screen.queryByLabelText('Copy share link')).toBeNull();
    expect(screen.queryByText('Responsive Embed')).toBeNull();
    expect(screen.getByText(/Publish the tour to share it/)).toBeVisible();
  });
  async function openPicker() {
    const picker = screen.getByRole('combobox', { name: 'Link to property' });
    await waitFor(() => expect(picker).toBeEnabled());
    await userEvent.click(picker);
  }

  it('links the tour to a picked property on save', async () => {
    mockProperties();
    const onSave = vi.fn();
    render(<Harness tour={baseTour} onSave={onSave} />);

    await openPicker();
    await userEvent.click(await screen.findByRole('option', { name: 'Garden Villa' }));
    await userEvent.click(screen.getByRole('button', { name: 'Save Changes' }));

    expect(onSave).toHaveBeenCalledWith(expect.objectContaining({ property_id: 8 }));
  });

  it('sends null when the user picks Unlinked', async () => {
    mockProperties();
    const onSave = vi.fn();
    render(<Harness tour={makeTour({ title: 'Linked', property_id: 7 })} onSave={onSave} />);

    await waitFor(() =>
      expect(screen.getByRole('combobox', { name: 'Link to property' })).toHaveTextContent(
        'Sea View Flat'
      )
    );
    await openPicker();
    await userEvent.click(await screen.findByRole('option', { name: 'Unlinked' }));
    await userEvent.click(screen.getByRole('button', { name: 'Save Changes' }));

    expect(onSave).toHaveBeenCalledWith(expect.objectContaining({ property_id: null }));
  });

  it('Cancel discards edits: reopening the dialog shows the persisted values', async () => {
    render(<Harness tour={baseTour} />);

    const titleInput = screen.getByLabelText('Title') as HTMLInputElement;
    expect(titleInput.value).toBe('Original Tour');

    // Edit the form but cancel instead of saving.
    fireEvent.change(titleInput, { target: { value: 'Edited but not saved' } });
    expect(titleInput.value).toBe('Edited but not saved');

    fireEvent.click(screen.getByRole('button', { name: 'Cancel' }));

    // Reopen the dialog — the form must be pristine again (persisted values).
    fireEvent.click(screen.getByRole('button', { name: 'Open Settings' }));

    const reopenedInput = screen.getByLabelText('Title') as HTMLInputElement;
    expect(reopenedInput.value).toBe('Original Tour');
    expect(screen.getByLabelText('Description')).toHaveValue('Original description');
  });
});
