import { useRef, useState } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { useMutation } from '@tanstack/react-query';
import { useAuthStore } from '@/stores';
import { Button, Input } from '@/components/ui';
import { publication } from '@/api/tourPublication';
import { toursApi } from '@/api/tours';
import { parseApiError, errorText } from '@/api/errors';
import type { PublicTour } from '@/types';
import { recipientFor, clearRecipient } from '@/lib/recipient';
import { accountSignal } from '@/lib/accountStorage';

export function ViewerActions({ tour, sessionId }: { tour: PublicTour; sessionId?: string }) {
  const user = useAuthStore(s => s.user?.id);
  const [dismissed, setDismissed] = useState(false);
  const code = recipientFor(tour.id);
  const generation = tour.release_generation;
  const property = tour.property_id;
  function answer(allow: boolean) {
    setDismissed(true);
    clearRecipient();
    if (allow && generation && sessionId && code && document.visibilityState === 'visible') {
      const payload = {
        event_type: 'session_start' as const,
        session_id: sessionId,
        share_code: code,
        release_generation: generation,
      };
      void toursApi.trackEvent(tour.id, payload).catch(() => undefined);
    }
  }
  return (
    <>
      {property != null && (
        <Contact
          key={tour.id + ':' + user + ':' + property}
          id={tour.id}
          property={property}
          signedIn={user != null}
        />
      )}
      {!dismissed &&
        generation &&
        sessionId &&
        code &&
        navigator.doNotTrack !== '1' &&
        !(navigator as Navigator & { globalPrivacyControl?: boolean }).globalPrivacyControl && (
          <div className="absolute bottom-24 inset-x-4 mx-auto max-w-sm rounded-xl bg-slate-950 p-4 text-white z-30">
            <p>Let the sender count this link opening? Forwarded links count too.</p>
            <div className="flex gap-4 pt-2">
              <button onClick={() => answer(false)}>No thanks</button>
              <button className="underline" onClick={() => answer(true)}>
                Allow
              </button>
            </div>
          </div>
        )}
    </>
  );
}

function Contact({ id, property, signedIn }: { id: string; property: number; signedIn: boolean }) {
  const location = useLocation();
  const dialog = useRef<HTMLDialogElement>(null);
  const attempt = useRef<{ body: string; key: string } | null>(null);
  const [action, setAction] = useState('callback');
  const signal = accountSignal();
  const request = useMutation({
    mutationFn: async (data: FormData) => {
      signal.throwIfAborted();
      const field = (key: string) => String(data.get(key) ?? '').trim();
      const context = { tour_id: id, property_id: property };
      if (action === 'callback')
        return publication.lead({
          ...context,
          phone: field('phone'),
          name: field('name') || null,
          note: field('note') || null,
        });
      const date = new Date(field('from'));
      if (date.getTime() <= Date.now()) throw Error('Choose a future time.');
      if (action === 'visit')
        return publication.visit({ ...context, scheduled_date: date.toISOString() });
      const end = new Date(field('to'));
      if (end <= date) throw Error('Choose a later check-out time.');
      const booking = {
        ...context,
        check_in_date: date.toISOString(),
        check_out_date: end.toISOString(),
        guests: Number(field('guests')),
        primary_guest_phone: field('phone'),
        primary_guest_name: field('name'),
        primary_guest_email: field('email'),
      };
      // Keep a lost response retry tied to this exact request and signed-in viewer.
      const body = JSON.stringify(booking);
      if (attempt.current?.body !== body) attempt.current = { body, key: crypto.randomUUID() };
      await publication.booking(booking, attempt.current.key);
      attempt.current = null;
    },
  });
  const changed = parseApiError(request.error).code === 'TOUR_PROPERTY_CHANGED';
  return (
    <>
      <button
        className="absolute right-4 top-36 z-20 rounded-full bg-white px-3 py-2 text-sm font-semibold text-black"
        onClick={() => dialog.current?.showModal()}
      >
        Contact
      </button>
      <dialog
        ref={dialog}
        aria-label="Contact about this property"
        className="m-auto max-w-sm rounded-xl bg-[var(--color-surface)] p-5 text-[var(--color-text-primary)] backdrop:bg-black/60"
        onKeyDown={e => e.stopPropagation()}
      >
        <div className="mb-4 flex items-center justify-between gap-4">
          <h2 className="font-semibold">Contact about this property</h2>
          <button onClick={() => dialog.current?.close()}>Close</button>
        </div>
        {request.isSuccess ? (
          <p role="status">Request sent.</p>
        ) : changed ? (
          <button onClick={() => window.location.reload()}>
            This listing changed. Reload before continuing.
          </button>
        ) : (
          <form
            onSubmit={e => {
              e.preventDefault();
              if (!request.isPending) request.mutate(new FormData(e.currentTarget));
            }}
          >
            <fieldset disabled={request.isPending} className="grid gap-3">
              <select
                aria-label="Request"
                className="rounded border p-2"
                value={action}
                onChange={e => {
                  request.reset();
                  setAction(e.target.value);
                }}
              >
                <option value="callback">Request a callback</option>
                <option value="visit">Schedule a visit</option>
                <option value="stay">Request a stay</option>
              </select>
              {action !== 'callback' && !signedIn ? (
                <Link to="/login" state={{ from: location }} className="underline">
                  Sign in to continue
                </Link>
              ) : (
                <>
                  {action !== 'visit' && (
                    <>
                      <label>
                        Name
                        <Input name="name" autoComplete="name" required={action === 'stay'} />
                      </label>
                      <label>
                        Phone
                        <Input
                          name="phone"
                          type="tel"
                          required
                          autoComplete="tel"
                          placeholder="+91…"
                        />
                      </label>
                    </>
                  )}
                  {action === 'callback' ? (
                    <label>
                      Message
                      <Input name="note" />
                    </label>
                  ) : (
                    <label>
                      {action === 'stay' ? 'Check-in' : 'Visit time'} (local time)
                      <Input name="from" type="datetime-local" required />
                    </label>
                  )}
                  {action === 'stay' && (
                    <>
                      <label>
                        Check-out (local time)
                        <Input name="to" type="datetime-local" required />
                      </label>
                      <label>
                        Guests
                        <Input type="number" name="guests" min={1} required defaultValue={1} />
                      </label>
                      <label>
                        Email
                        <Input type="email" name="email" required />
                      </label>
                    </>
                  )}
                  <label className="text-sm">
                    <input required type="checkbox" /> I agree to share my details for this request.
                  </label>
                  {request.isError && (
                    <p role="alert">
                      {errorText(
                        request.error,
                        request.error instanceof Error && !('response' in request.error)
                          ? request.error.message
                          : 'Could not submit this request.'
                      )}
                    </p>
                  )}
                  <Button type="submit">Send request</Button>
                </>
              )}
            </fieldset>
          </form>
        )}
      </dialog>
    </>
  );
}
