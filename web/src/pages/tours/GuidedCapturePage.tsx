import { useEffect, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { AlertTriangle, ArrowLeft, Smartphone } from 'lucide-react';
import { Button, Card } from '@/components/ui';
import { ROUTES } from '@/constants';
import {
  PROPERTY_ID_PARAM,
  buildCreateTourAppLink,
  parsePropertyId,
  readToursStoreLinks,
} from '@/utils/appLinks';
import { generateQRCodeDataURL } from '@/utils/qrCode';

/** Width of the QR image in CSS pixels. */
const QR_SIZE_PX = 240;

/** The QR result belongs to the link it was made for, so a stale result never shows. */
type QrState = { link: string; dataUrl: string } | { link: string; failed: true };

/**
 * "Capture with the app": the web hands capture over to the 360 Tours phone app.
 *
 * The page shows a QR code and a link to the app's create flow (a universal
 * link, see `utils/appLinks`). A valid `?property_id=<id>` goes into the link,
 * so the app opens with that property selected. Store buttons show only when
 * their URL is configured. The page uses no camera, no API and no storage.
 */
export function GuidedCapturePage() {
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const propertyId = parsePropertyId(searchParams.get(PROPERTY_ID_PARAM));
  const link = buildCreateTourAppLink(propertyId);
  const stores = readToursStoreLinks();
  const hasStoreLinks = Boolean(stores.appStore || stores.playStore);

  const [qr, setQr] = useState<QrState | null>(null);

  useEffect(() => {
    let cancelled = false;
    generateQRCodeDataURL(link, { width: QR_SIZE_PX, margin: 1 })
      .then(dataUrl => {
        if (!cancelled) setQr({ link, dataUrl });
      })
      .catch(() => {
        if (!cancelled) setQr({ link, failed: true });
      });
    return () => {
      cancelled = true;
    };
  }, [link]);

  const activeQr = qr?.link === link ? qr : null;

  const handleBack = () => {
    navigate(
      propertyId === null
        ? ROUTES.TOUR_CREATE
        : `${ROUTES.TOUR_CREATE}?${PROPERTY_ID_PARAM}=${propertyId}`
    );
  };

  return (
    <div className="animate-fade-in mx-auto max-w-3xl space-y-6">
      <div className="flex items-center gap-4">
        <Button variant="ghost" size="icon" aria-label="Back" onClick={handleBack}>
          <ArrowLeft className="h-5 w-5" />
        </Button>
        <div>
          <h1 className="text-2xl font-bold text-[var(--color-text-primary)]">
            Capture with the app
          </h1>
          <p className="text-sm text-[var(--color-text-muted)]">
            Capture the rooms with your phone, then edit the tour here.
          </p>
        </div>
      </div>

      <Card className="grid gap-8 p-6 sm:grid-cols-[auto_1fr] sm:items-start">
        <div className="order-last flex justify-center sm:order-first">
          <div className="flex h-[264px] w-[264px] items-center justify-center rounded-xl border border-[var(--color-border)] bg-white p-3 shadow-sm">
            {activeQr && 'dataUrl' in activeQr ? (
              <img
                src={activeQr.dataUrl}
                alt="QR code that opens the 360 Tours app"
                width={QR_SIZE_PX}
                height={QR_SIZE_PX}
                className="h-full w-full"
              />
            ) : activeQr ? (
              <div
                role="alert"
                className="flex flex-col items-center gap-2 p-2 text-center text-sm text-[var(--color-error-700)]"
              >
                <AlertTriangle className="h-5 w-5" />
                <span>
                  The QR code could not be made. Open the link below on your phone instead.
                </span>
              </div>
            ) : (
              <div role="status" aria-label="Making the QR code">
                <div className="h-8 w-8 animate-spin rounded-full border-4 border-[var(--color-primary-500)] border-t-transparent" />
              </div>
            )}
          </div>
        </div>

        <div className="space-y-5">
          <p className="text-[var(--color-text-secondary)]">
            Tours are captured with the 360 Tours phone app. The app guides you around each room and
            takes the photos for you.
          </p>

          <ol className="list-decimal space-y-1 pl-5 text-sm text-[var(--color-text-secondary)]">
            <li>Scan this code with your phone camera.</li>
            <li>The 360 Tours app opens at its capture screen.</li>
            <li>Follow the steps in the app for each room.</li>
          </ol>

          {propertyId !== null && (
            <p className="rounded-lg bg-[var(--color-primary-50)] px-3 py-2 text-sm font-medium text-[var(--color-text-primary)]">
              The app opens with property #{propertyId} selected.
            </p>
          )}

          <div className="space-y-2">
            <p className="text-xs text-[var(--color-text-muted)]">
              On your phone already? Open the link:
            </p>
            <code className="block break-all rounded-md border border-[var(--color-border)] bg-[var(--color-surface)] px-3 py-2 font-mono text-xs text-[var(--color-text-primary)]">
              {link}
            </code>
            <Button asChild className="w-full sm:w-auto">
              <a href={link}>
                <Smartphone />
                Open in the 360 Tours app
              </a>
            </Button>
          </div>

          {hasStoreLinks && (
            <div className="space-y-2 border-t border-[var(--color-border)] pt-4">
              <p className="text-xs text-[var(--color-text-muted)]">No app yet? Get it here:</p>
              <div className="flex flex-wrap gap-2">
                {stores.appStore && (
                  <Button asChild variant="outline" size="sm">
                    <a href={stores.appStore} target="_blank" rel="noopener noreferrer">
                      Download on the App Store
                    </a>
                  </Button>
                )}
                {stores.playStore && (
                  <Button asChild variant="outline" size="sm">
                    <a href={stores.playStore} target="_blank" rel="noopener noreferrer">
                      Get it on Google Play
                    </a>
                  </Button>
                )}
              </div>
            </div>
          )}
        </div>
      </Card>
    </div>
  );
}
