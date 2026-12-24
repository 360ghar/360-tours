import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { act, fireEvent, render, screen, waitFor } from '../test-utils';
import { makeProperty, makeUser } from '../fixtures';
import { WorldBuilder } from '@/components/features/WorldBuilder';
import { apiClient } from '@/api/client';
import { uploadTourFile } from '@/lib/r2Upload';
import { purgeAccountStorage, readAccountItem, writeAccountItem } from '@/lib/accountStorage';
import { useAuthStore } from '@/stores';

vi.mock('@/lib/r2Upload', () => ({
  uploadTourFile: vi.fn(),
  accountResumeStore: () => ({ clear: vi.fn() }),
}));
vi.mock('@/components/features/ai/AIJobStatus', () => ({
  AIJobStatus: ({
    onCancel,
    onError,
  }: {
    onCancel: () => void;
    onError: (job: { status: string }) => void;
  }) => (
    <>
      <p>Queued</p>
      <button onClick={onCancel}>Cancel job</button>
      <button onClick={() => onError({ status: 'failed' })}>Fail job</button>
    </>
  ),
}));

const project = {
  id: 3,
  slug: 'garden-heights',
  project_name: 'Garden Heights',
  district: 'Test district',
  rera_number: 'TEST/3',
};
const page = (...items: unknown[]) => ({ data: { items, has_more: false } });
const show = (id?: number) =>
  render(<WorldBuilder mode="map" tour="abc" propertyId={id} onDone={vi.fn()} />);
const change = (name: string | RegExp, value: string) =>
  fireEvent.change(screen.getByLabelText(name), { target: { value } });
const click = (name: string) => fireEvent.click(screen.getByRole('button', { name }));
const consent = () => screen.getByRole('checkbox', { name: /permission/i });
function enterDetails() {
  change('Latitude', '0');
  change('Longitude', '77');
  change('Floors', '6');
  change('Unit floor (ground = 1)', '3');
}
function submit() {
  click('Review building');
  fireEvent.click(consent());
  click('Start build');
}

beforeEach(() => {
  purgeAccountStorage();
  useAuthStore.setState({ user: makeUser() });
  vi.spyOn(apiClient, 'get').mockRejectedValue(Error('Unexpected GET'));
  vi.spyOn(apiClient, 'post').mockResolvedValue({ data: { job_id: 'job', world_id: 'w' } });
});
afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

it('uses the exact linked property only on request and never guesses unit numbering', async () => {
  vi.mocked(apiClient.get).mockResolvedValueOnce(
    page(
      makeProperty({ id: 4, latitude: 9, longitude: 99, total_floors: 12 }),
      makeProperty({ id: 7, latitude: 0, longitude: 77, total_floors: 6, floor_number: 0 })
    )
  );
  show(7);
  expect(await screen.findByText(/Listing floor number 0/)).toBeVisible();
  expect(apiClient.get).toHaveBeenCalledWith('/properties/me', expect.anything());
  expect(screen.getByLabelText('Latitude')).toHaveValue(null);
  click('Use pin (0, 77)');
  click('Use 6 floors');
  expect(screen.getByLabelText(/Unit floor/)).toHaveValue(null);
  change(/Unit floor/, '1');
  click('Review building');
  expect(screen.getByText(/explicitly choose/)).toBeVisible();
  expect(consent()).toBeDisabled();
  fireEvent.click(screen.getByLabelText('Use OpenStreetMap'));
  click('Review building');
  expect(screen.getByText(/Highlight index 0/)).toBeVisible();
  fireEvent.click(consent());
  change('Floors', '9');
  expect(consent()).not.toBeChecked();
  expect(screen.getByRole('button', { name: 'Start build' })).toBeDisabled();
  expect(apiClient.post).not.toHaveBeenCalled();
  submit();
  await screen.findByText('Queued');
  expect(apiClient.post).toHaveBeenCalledTimes(1);
  expect(apiClient.post).toHaveBeenCalledWith(
    '/tours/abc/builds',
    { kind: 'massing', floors: 9, unit_floor: 0, lat: 0, lng: 77 },
    expect.anything()
  );
});

it('requires an explicit RERA selection, shows zoning as context and submits only manually reviewed dimensions', async () => {
  vi.mocked(apiClient.get)
    .mockResolvedValueOnce(page(project))
    .mockResolvedValueOnce({
      data: { ...project, profile: { latitude: 12, longitude: 79, floors: 16, towers: 3 } },
    })
    .mockResolvedValueOnce(page({ sector: 'Sector 5', slug: 's5', max_height_m: 75 }));
  show();
  fireEvent.click(screen.getByText(/Look up RERA/));
  change('Project or developer', 'garden');
  expect(apiClient.get).not.toHaveBeenCalled();
  click('Search RERA');
  await screen.findByText(/Garden Heights/);
  expect(apiClient.get).toHaveBeenCalledTimes(1);
  expect(apiClient.get).toHaveBeenCalledWith(
    '/data-hub/projects',
    expect.objectContaining({ params: { q: 'garden', limit: 12 } })
  );
  change('Choose a RERA registration', project.slug);
  await screen.findByText(/Towers 3/);
  expect(apiClient.get).toHaveBeenCalledWith(
    '/data-hub/projects/garden-heights',
    expect.anything()
  );
  expect(screen.getByLabelText('Floors')).toHaveValue(null);
  click('Use pin (12, 79)');
  click('Use 16 floors');
  change('Sector', 'Sector 5');
  click('Search zoning');
  await screen.findByText(/Sector 5 · s5/);
  change('Choose a zoning record', 's5');
  expect(screen.getByText(/Maximum zoning height 75 m/)).toBeVisible();
  expect(screen.getByLabelText('Floors')).toHaveValue(16);
  change(/Unit floor/, '2');
  change(/one x,z pair/, '0,0\n1,0\n1,2');
  submit();
  await screen.findByText('Queued');
  expect(apiClient.post).toHaveBeenCalledWith(
    '/tours/abc/builds',
    {
      kind: 'massing',
      lat: 12,
      lng: 79,
      floors: 16,
      unit_floor: 1,
      footprint: [
        [0, 0],
        [1, 0],
        [1, 2],
      ],
    },
    expect.anything()
  );
});

it('keeps manual entry available for disabled lookups, incomplete records and mismatched filings', async () => {
  vi.mocked(apiClient.get)
    .mockResolvedValueOnce(page(makeProperty({ id: 7, owner_id: 2 })))
    .mockRejectedValueOnce(Error('HRERA_DISABLED'))
    .mockResolvedValueOnce(page())
    .mockResolvedValueOnce(page(project))
    .mockResolvedValueOnce({ data: { ...project, profile: { towers: 1, latitude: 45 } } })
    .mockResolvedValueOnce(page(project))
    .mockResolvedValueOnce({ data: { ...project, rera_number: 'OTHER', profile: { floors: 88 } } })
    .mockResolvedValueOnce(page({ ...project, slug: '../other' }));
  show(7);
  await screen.findByText(/Linked property unavailable/);
  fireEvent.click(screen.getByText(/Look up RERA/));
  change('Project or developer', 'x');
  click('Search RERA');
  await screen.findByText(/Records unavailable/);
  click('Search RERA');
  await screen.findByText(/No results/);
  click('Search RERA');
  await screen.findByText(/Garden Heights/);
  change('Choose a RERA registration', project.slug);
  await screen.findByText('Pin unavailable');
  expect(screen.getByText('Floor count unavailable')).toBeVisible();
  change('Project or developer', 'y');
  click('Search RERA');
  await screen.findByText(/Garden Heights/);
  change('Choose a RERA registration', project.slug);
  await screen.findByText(/Could not confirm this filing/);
  change('Project or developer', 'z');
  click('Search RERA');
  await screen.findByText(/Records unavailable/);
  expect(screen.queryByText('Use 88 floors')).not.toBeInTheDocument();
  enterDetails();
  expect(screen.getByLabelText('Floors')).toHaveValue(6);
  expect(apiClient.post).not.toHaveBeenCalled();
});

it('traces in image coordinates with a user-placed pin, supports undo and redraw, and never uploads a raster', async () => {
  const revoke = vi.fn();
  vi.stubGlobal(
    'URL',
    class extends URL {
      static createObjectURL = () => 'blob:local';
      static revokeObjectURL = revoke;
    }
  );
  vi.stubGlobal(
    'Image',
    class {
      naturalWidth = 400;
      naturalHeight = 200;
      onload?: () => void;
      set src(_url: string) {
        queueMicrotask(() => this.onload?.());
      }
    }
  );
  show();
  enterDetails();
  fireEvent.click(screen.getByLabelText('Draw or trace'));
  const choose = (file: File) =>
    fireEvent.change(screen.getByLabelText(/Local site plan/), { target: { files: [file] } });
  choose(new File(['<svg/>'], 'fake.png', { type: 'image/png' }));
  await screen.findByText(/could not be read/);
  expect(consent()).toBeDisabled();
  choose(
    new File([new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10])], 'site.png', { type: 'image/png' })
  );
  const canvas = await screen.findByRole('img', { name: 'North-up building drawing' });
  vi.spyOn(canvas, 'getBoundingClientRect').mockReturnValue(new DOMRect(0, 0, 200, 100));
  const point = (clientX: number, clientY: number) => fireEvent.click(canvas, { clientX, clientY });
  point(50, 25);
  point(0, 0);
  click('Redraw');
  expect(canvas.querySelectorAll('circle')).toHaveLength(0);
  point(50, 25);
  point(0, 0);
  point(100, 0);
  point(100, 50);
  point(0, 50);
  click('Review building');
  expect(consent()).toBeDisabled();
  change('Full width in metres', '40');
  click('Review building');
  expect(screen.getByText(/4 corners · 200.00 m²/)).toBeVisible();
  fireEvent.click(consent());
  click('Undo last point');
  expect(consent()).toBeDisabled();
  expect(screen.queryByText(/Review before building/)).not.toBeInTheDocument();
  point(0, 50);
  submit();
  await screen.findByText('Queued');
  expect(apiClient.get).not.toHaveBeenCalled();
  expect(apiClient.post).toHaveBeenCalledTimes(1);
  expect(apiClient.post).toHaveBeenCalledWith(
    '/tours/abc/builds',
    {
      kind: 'massing',
      lat: 0,
      lng: 77,
      floors: 6,
      unit_floor: 2,
      footprint: [
        [-10, -5],
        [10, -5],
        [10, 5],
        [-10, 5],
      ],
    },
    expect.anything()
  );
  expect(uploadTourFile).not.toHaveBeenCalled();
  expect(revoke).toHaveBeenCalledWith('blob:local');
});

it('drops an approved build and stale lookup when the signed-in owner changes', async () => {
  let resolve!: (payload: unknown) => void;
  vi.mocked(apiClient.get).mockImplementationOnce(
    () =>
      new Promise(done => {
        resolve = done;
      })
  );
  show();
  fireEvent.click(screen.getByText(/Look up RERA/));
  change('Project or developer', 'garden');
  click('Search RERA');
  await screen.findByText(/Searching records/);
  enterDetails();
  fireEvent.click(screen.getByLabelText('Use OpenStreetMap'));
  click('Review building');
  fireEvent.click(consent());
  expect(consent()).toBeChecked();
  act(() => {
    purgeAccountStorage();
    useAuthStore.setState({ user: makeUser({ id: 2 }) });
  });
  await act(async () => resolve(page(project)));
  await waitFor(() => expect(screen.getByLabelText('Latitude')).toHaveValue(null));
  expect(consent()).toBeDisabled();
  expect(screen.queryByText(/Garden Heights/)).not.toBeInTheDocument();
  expect(apiClient.post).not.toHaveBeenCalled();
});

it('keeps a keyboard-drawn grid local and blocks a changed payload even if input events were missed', async () => {
  show();
  enterDetails();
  fireEvent.click(screen.getByLabelText('Draw or trace'));
  const drawing = screen.getByLabelText('North-up building drawing');
  for (const key of ['Enter', 'ArrowLeft', 'Enter', 'ArrowUp', 'Enter', 'ArrowRight', 'Enter']) {
    fireEvent.keyDown(drawing, { key });
  }
  expect(apiClient.post).not.toHaveBeenCalled();
  change('Full width in metres', '100');
  click('Review building');
  expect(screen.getByText(/North-up trace · Full width 100 m/)).toBeVisible();
  fireEvent.click(consent());
  const unit = screen.getByLabelText(/Unit floor/) as HTMLInputElement;
  unit.value = '4';
  click('Start build');
  await screen.findByText(/building details changed/);
  expect(consent()).toBeDisabled();
  expect(apiClient.post).not.toHaveBeenCalled();
});

it('selects a Unicode RERA slug from a mixed page and encodes only the chosen segment', async () => {
  const unicode = {
    ...project,
    id: 8,
    slug: 'आवस-tower-abc2026',
    project_name: 'आवास Tower',
    rera_number: 'ABC/2026',
  };
  vi.mocked(apiClient.get)
    .mockResolvedValueOnce(page(project, unicode))
    .mockResolvedValueOnce({ data: unicode });
  show();
  fireEvent.click(screen.getByText(/Look up RERA/));
  change('Project or developer', 'आवास');
  click('Search RERA');
  await screen.findByText(/आवास Tower/);
  change('Choose a RERA registration', unicode.slug);
  await screen.findByText(/RERA ABC\/2026/);
  expect(apiClient.get).toHaveBeenLastCalledWith(
    '/data-hub/projects/' + encodeURIComponent(unicode.slug),
    expect.anything()
  );
});

function draw() {
  enterDetails();
  fireEvent.click(screen.getByLabelText('Draw or trace'));
  const canvas = screen.getByLabelText('North-up building drawing');
  for (const key of ['Enter', 'ArrowLeft', 'Enter', 'ArrowUp', 'Enter', 'ArrowRight', 'Enter'])
    fireEvent.keyDown(canvas, { key });
  change('Full width in metres', '100');
}

it.each(['Cancel job', 'Fail job'])(
  'requires a new review after a traced job ends (%s)',
  async action => {
    show();
    draw();
    submit();
    await screen.findByText('Queued');
    click(action);
    await screen.findByText(/build did not finish/);
    expect(screen.queryByText(/Review before building/)).not.toBeInTheDocument();
    expect(screen.getByLabelText('Latitude')).toHaveValue(null);
    expect(consent()).toBeDisabled();
    expect(screen.getByRole('button', { name: 'Start build' })).toBeDisabled();
  }
);

it('restores a lost trace only on request, then reuses the identical body and key after fresh approval', async () => {
  vi.mocked(apiClient.post).mockRejectedValueOnce(Error('Network timeout'));
  const page = show();
  draw();
  submit();
  await screen.findByText(/Network timeout/);
  const receipt = readAccountItem('aiPendingJob', 1, 'build:abc')!;
  expect(Object.keys(JSON.parse(receipt)).sort()).toEqual(['hash', 'id']);
  page.unmount();
  show();
  expect(screen.getByLabelText('Latitude')).toHaveValue(null);
  click('Restore previous request');
  expect(screen.getByLabelText(/one x,z pair/)).toHaveValue('-1,0\n-1,-1\n0,-1');
  expect(consent()).toBeDisabled();
  expect(apiClient.post).toHaveBeenCalledTimes(1);
  submit();
  await screen.findByText('Queued');
  expect(vi.mocked(apiClient.post).mock.calls[1]).toEqual(vi.mocked(apiClient.post).mock.calls[0]);
});

it('forgets retry geometry on logout and can replay copied values with a receipt alone', async () => {
  vi.mocked(apiClient.post).mockRejectedValueOnce(Error('Network timeout'));
  const page = show();
  draw();
  click('Review building');
  vi.mocked(navigator.clipboard.writeText).mockRejectedValueOnce(Error('Clipboard unavailable'));
  click('Copy retry details');
  const backup = (await screen.findByLabelText('Retry details')) as HTMLTextAreaElement;
  expect(backup.value).toBe(
    'Latitude 0\nLongitude 77\nFloors 6\nUnit floor (ground = 1) 3\nEnter coordinates\n-1,0\n-1,-1\n0,-1'
  );
  click('Copy retry details');
  await screen.findByText('Retry details copied.');
  expect(navigator.clipboard.writeText).toHaveBeenLastCalledWith(backup.value);
  fireEvent.click(consent());
  click('Start build');
  await screen.findByText(/Network timeout/);
  const receipt = readAccountItem('aiPendingJob', 1, 'build:abc')!;
  page.unmount();
  purgeAccountStorage();
  writeAccountItem('aiPendingJob', 1, receipt, 'build:abc');
  show();
  expect(screen.queryByText('Restore previous request')).not.toBeInTheDocument();
  expect(screen.getByText(/After a reload/)).toBeVisible();
  enterDetails();
  change(/one x,z pair/, backup.value.split('Enter coordinates\n')[1]);
  submit();
  await screen.findByText('Queued');
  expect(vi.mocked(apiClient.post).mock.calls[1]).toEqual(vi.mocked(apiClient.post).mock.calls[0]);
});
