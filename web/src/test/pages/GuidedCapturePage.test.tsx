import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MemoryRouter, Route, Routes, useLocation } from 'react-router-dom';
import { GuidedCapturePage } from '@/pages/tours/GuidedCapturePage';
import { generateQRCodeDataURL } from '@/utils/qrCode';

vi.mock('@/utils/qrCode', () => ({
  generateQRCodeDataURL: vi.fn(),
}));

const QR_DATA_URL = 'data:image/png;base64,QRCODE';
const NEW_LINK = 'https://api.360ghar.com/tours/create/new';
const APP_STORE_URL = 'https://apps.apple.com/app/id123456789';
const PLAY_STORE_URL = 'https://play.google.com/store/apps/details?id=com.example.tours';

/** Shows the current location so a test can see where the Back button went. */
function LocationProbe() {
  const location = useLocation();
  return <p data-testid="location">{`${location.pathname}${location.search}`}</p>;
}

function renderAt(path: string) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <Routes>
        <Route path="/tours/capture" element={<GuidedCapturePage />} />
        <Route path="/tours/create" element={<LocationProbe />} />
      </Routes>
    </MemoryRouter>
  );
}

const openLink = () => screen.getByRole('link', { name: 'Open in the 360 Tours app' });

let getUserMedia: ReturnType<typeof vi.fn>;
const mediaDevicesDescriptor = Object.getOwnPropertyDescriptor(navigator, 'mediaDevices');

describe('GuidedCapturePage (Capture with the app)', () => {
  beforeEach(() => {
    // Vitest loads the local web/.env: an empty string means "not set" here.
    vi.stubEnv('VITE_TOURS_APP_STORE_URL', '');
    vi.stubEnv('VITE_TOURS_PLAY_STORE_URL', '');
    vi.mocked(generateQRCodeDataURL).mockReset().mockResolvedValue(QR_DATA_URL);
    // jsdom has no camera API: install a spy so a camera call would show.
    getUserMedia = vi.fn();
    Object.defineProperty(navigator, 'mediaDevices', {
      configurable: true,
      value: { getUserMedia },
    });
  });

  afterEach(() => {
    vi.unstubAllEnvs();
    if (mediaDevicesDescriptor) {
      Object.defineProperty(navigator, 'mediaDevices', mediaDevicesDescriptor);
    } else {
      delete (navigator as { mediaDevices?: unknown }).mediaDevices;
    }
  });

  it('shows the heading, the QR code and the app link for a new property', async () => {
    renderAt('/tours/capture');

    expect(screen.getByRole('heading', { level: 1, name: 'Capture with the app' })).toBeVisible();
    expect(screen.getByText('Scan this code with your phone camera.')).toBeInTheDocument();

    const qr = await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });
    expect(qr).toHaveAttribute('src', QR_DATA_URL);
    expect(generateQRCodeDataURL).toHaveBeenCalledWith(NEW_LINK, { width: 240, margin: 1 });

    expect(openLink()).toHaveAttribute('href', NEW_LINK);
    expect(screen.getByText(NEW_LINK, { selector: 'code' })).toBeInTheDocument();
    expect(screen.queryByText(/property #/)).not.toBeInTheDocument();
  });

  it('carries a valid property id into the link and the QR code', async () => {
    const link = 'https://api.360ghar.com/tours/create/42';
    renderAt('/tours/capture?property_id=42');

    expect(
      await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' })
    ).toHaveAttribute('src', QR_DATA_URL);
    expect(generateQRCodeDataURL).toHaveBeenCalledWith(link, { width: 240, margin: 1 });
    expect(openLink()).toHaveAttribute('href', link);
    expect(screen.getByText(link, { selector: 'code' })).toBeInTheDocument();
    expect(screen.getByText('The app opens with property #42 selected.')).toBeInTheDocument();
  });

  it.each(['abc', 'new', '0', '-1', '4.2', '42abc'])(
    'uses the new-property link for property_id=%s',
    async raw => {
      renderAt(`/tours/capture?property_id=${encodeURIComponent(raw)}`);

      await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });
      expect(generateQRCodeDataURL).toHaveBeenCalledWith(NEW_LINK, { width: 240, margin: 1 });
      expect(generateQRCodeDataURL).toHaveBeenCalledTimes(1);
      expect(openLink()).toHaveAttribute('href', NEW_LINK);
      expect(screen.queryByText(/property #/)).not.toBeInTheDocument();
    }
  );

  it('shows both store links when both URLs are set', async () => {
    vi.stubEnv('VITE_TOURS_APP_STORE_URL', APP_STORE_URL);
    vi.stubEnv('VITE_TOURS_PLAY_STORE_URL', PLAY_STORE_URL);
    renderAt('/tours/capture');

    const appStore = screen.getByRole('link', { name: 'Download on the App Store' });
    expect(appStore).toHaveAttribute('href', APP_STORE_URL);
    expect(appStore).toHaveAttribute('target', '_blank');
    expect(appStore).toHaveAttribute('rel', 'noopener noreferrer');

    const playStore = screen.getByRole('link', { name: 'Get it on Google Play' });
    expect(playStore).toHaveAttribute('href', PLAY_STORE_URL);
    expect(playStore).toHaveAttribute('target', '_blank');
    expect(playStore).toHaveAttribute('rel', 'noopener noreferrer');

    await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });
  });

  it('hides the store links when the URLs are empty', async () => {
    renderAt('/tours/capture');

    await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });
    expect(screen.queryByRole('link', { name: 'Download on the App Store' })).toBeNull();
    expect(screen.queryByRole('link', { name: 'Get it on Google Play' })).toBeNull();
  });

  it('hides a store link whose URL is not https, and keeps the other one', async () => {
    vi.stubEnv('VITE_TOURS_APP_STORE_URL', APP_STORE_URL);
    vi.stubEnv('VITE_TOURS_PLAY_STORE_URL', 'http://play.google.com/store/apps/details?id=x');
    renderAt('/tours/capture');

    await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });
    expect(screen.getByRole('link', { name: 'Download on the App Store' })).toHaveAttribute(
      'href',
      APP_STORE_URL
    );
    expect(screen.queryByRole('link', { name: 'Get it on Google Play' })).toBeNull();
  });

  it('shows an error when the QR code fails, and keeps the link', async () => {
    vi.mocked(generateQRCodeDataURL).mockRejectedValue(new Error('canvas unavailable'));
    renderAt('/tours/capture?property_id=42');

    expect(await screen.findByRole('alert')).toHaveTextContent(
      'The QR code could not be made. Open the link below on your phone instead.'
    );
    expect(screen.queryByRole('img', { name: 'QR code that opens the 360 Tours app' })).toBeNull();
    expect(openLink()).toHaveAttribute('href', 'https://api.360ghar.com/tours/create/42');
    expect(
      screen.getByText('https://api.360ghar.com/tours/create/42', { selector: 'code' })
    ).toBeInTheDocument();
  });

  it('never opens the camera and names no capture mode', async () => {
    renderAt('/tours/capture?property_id=42');

    await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });
    expect(getUserMedia).not.toHaveBeenCalled();
    expect(document.body.textContent).not.toMatch(/ARKit|ultra-wide|mode [AB]\b/i);
  });

  it('goes back to the create page', async () => {
    renderAt('/tours/capture');
    await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });

    await userEvent.click(screen.getByRole('button', { name: 'Back' }));

    await waitFor(() =>
      expect(screen.getByTestId('location')).toHaveTextContent(/^\/tours\/create$/)
    );
  });

  it('goes back to the create page with the same property id', async () => {
    renderAt('/tours/capture?property_id=42');
    await screen.findByRole('img', { name: 'QR code that opens the 360 Tours app' });

    await userEvent.click(screen.getByRole('button', { name: 'Back' }));

    await waitFor(() =>
      expect(screen.getByTestId('location')).toHaveTextContent(/^\/tours\/create\?property_id=42$/)
    );
  });
});
