import { useState, useEffect, useRef } from 'react';
import type { PublicScene, PublicTour } from '@/types';
import type { ViewerPlan } from './RoomTools';
import { askGuide } from '@/lib/tourGuide';
import { API_BASE_URL } from '@/constants/config';
import { normalizeDeg } from '@/lib/planGeometry';
import { planArea } from '@/lib/tourBuild';
import type { components } from '@/lib/api/schema.gen';

// Send only the released layout. Rotate it so the service's "up" is true north.
async function vastuPlan(plan: ViewerPlan, scenes: PublicScene[], signal: AbortSignal) {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 1024;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw Error();
  const points = plan.rooms.flatMap(r => r.polygon);
  const xs = points.map(p => p[0]),
    zs = points.map(p => p[1]);
  const cx = (Math.min(...xs) + Math.max(...xs)) / 2,
    cz = (Math.min(...zs) + Math.max(...zs)) / 2;
  const scale = 460 / Math.max(1, ...points.map(([x, z]) => Math.hypot(x - cx, z - cz)));
  const a = (-(plan.north_deg ?? 0) * Math.PI) / 180;
  ctx.fillStyle = 'white';
  ctx.fillRect(0, 0, 1024, 1024);
  ctx.translate(512, 512);
  ctx.lineWidth = 3;
  ctx.font = '18px sans-serif';
  ctx.fillStyle = 'black';
  ctx.textAlign = 'center';
  for (const room of plan.rooms) {
    const poly = room.polygon.map(([x, z]) => [
      scale * ((x - cx) * Math.cos(a) + (z - cz) * Math.sin(a)),
      scale * ((x - cx) * Math.sin(a) - (z - cz) * Math.cos(a)),
    ]);
    if (!poly.length) continue;
    ctx.beginPath();
    poly.forEach(([x, y]) => ctx.lineTo(x, y));
    ctx.closePath();
    ctx.stroke();
    const label =
      scenes.find(s => s.floor_index === plan.floor_index && s.room_key === room.id)?.title ??
      room.room_type;
    if (label)
      ctx.fillText(
        label,
        poly.reduce((t, p) => t + p[0], 0) / poly.length,
        poly.reduce((t, p) => t + p[1], 0) / poly.length,
        140
      );
  }
  const body = new FormData();
  body.set(
    'image',
    await new Promise<Blob>((resolve, reject) =>
      canvas.toBlob(blob => (blob ? resolve(blob) : reject(Error())))
    ),
    'layout.png'
  );
  body.set('north_direction', plan.north_deg == null ? 'unknown' : 'up');
  const response = await fetch(API_BASE_URL + '/vastu/analyze', {
    signal,
    method: 'POST',
    body,
    redirect: 'error',
  });
  if (!response.ok) throw Error();
  const result: components['schemas']['VastuAnalyzeResponse'] = await response.json();
  return result.data.vastu_score + '/10 · ' + result.data.score_explanation;
}
export function TourGuide({
  scene,
  tour,
  variant,
  onVariant,
}: {
  scene: PublicScene;
  tour: PublicTour;
  variant: string;
  onVariant: (key: string) => void;
}) {
  const [language, setLanguage] = useState('English');
  const [answer, setAnswer] = useState('');
  const [busy, setBusy] = useState(false);
  const [area, setArea] = useState('');
  const dialog = useRef<HTMLDialogElement>(null);
  const controller = useRef<AbortController | null>(null);
  const speech = useRef<SpeechSynthesisUtterance | null>(null);
  const script = scene.scene_metadata?.narration_script;
  const plan = tour.plan_models?.find(p => p.floor_index === (scene.floor_index ?? 0));
  const heading =
    plan?.north_deg != null && scene.heading_deg != null
      ? normalizeDeg(scene.heading_deg - plan.north_deg)
      : null;
  const size = plan?.rooms.reduce((sum, r) => sum + planArea(r.polygon), 0) ?? 0;
  const variants = scene.assets?.variants ?? [];
  function stop() {
    controller.current?.abort();
    if (speech.current) window.speechSynthesis?.cancel();
    speech.current = null;
  }
  useEffect(() => stop, []);
  function speak(text: string) {
    window.speechSynthesis.cancel();
    const voice = new SpeechSynthesisUtterance(text);
    voice.lang = language === 'English' ? 'en-IN' : 'hi-IN';
    speech.current = voice;
    window.speechSynthesis.speak(voice);
  }
  async function run(question?: string) {
    stop();
    setBusy(true);
    setAnswer('');
    const task = new AbortController();
    controller.current = task;
    try {
      if (question)
        await askGuide(
          question,
          language,
          scene.title || tour.title,
          tour.property_id,
          task.signal,
          text => setAnswer(previous => previous + text)
        );
      else if (plan) {
        const text = await vastuPlan(plan, tour.scenes, task.signal);
        if (!task.signal.aborted) setAnswer(text);
      }
    } catch {
      if (!task.signal.aborted) setAnswer('Unable to complete this request. Try again later.');
    } finally {
      if (!task.signal.aborted) setBusy(false);
    }
  }
  const canSpeak = !!window.speechSynthesis && typeof SpeechSynthesisUtterance !== 'undefined';
  return (
    <>
      <button
        className="absolute right-4 top-48 z-20 rounded-full bg-slate-950/90 px-3 py-2 text-sm text-white ring-1 ring-white/40"
        onClick={() => dialog.current?.showModal()}
      >
        Guide{variants.length ? ' & styles' : ''}
      </button>
      <dialog
        ref={dialog}
        aria-label="Tour guide"
        onClose={() => {
          stop();
          setBusy(false);
        }}
        className="m-auto max-h-[85dvh] w-[min(26rem,92vw)] rounded-xl bg-white p-5 text-slate-950 backdrop:bg-black/50"
      >
        <div className="grid gap-4">
          <div className="flex justify-between">
            <h2 className="font-semibold">Tour guide</h2>
            <button onClick={() => dialog.current?.close()}>Close</button>
          </div>
          {variants.length > 0 && (
            <label>
              Room view{' '}
              <select
                className="rounded border p-2"
                value={variant}
                onChange={e => {
                  onVariant(e.target.value);
                  dialog.current?.close();
                }}
              >
                <option value="">Base view</option>
                {variants.map(v => (
                  <option value={v.key} key={v.key}>
                    {v.label} · {v.provenance.replaceAll('_', ' ')}
                  </option>
                ))}
              </select>
            </label>
          )}
          <label>
            Language{' '}
            <select
              className="rounded border p-2"
              value={language}
              onChange={e => setLanguage(e.target.value)}
            >
              {['English', 'Hindi', 'Hinglish'].map(l => (
                <option key={l}>{l}</option>
              ))}
            </select>
          </label>
          {script && (
            <section>
              <p>{script}</p>
              {canSpeak && (
                <button className="underline" onClick={() => speak(script)}>
                  Read narration aloud
                </button>
              )}
            </section>
          )}
          <form
            className="grid gap-2"
            onSubmit={e => {
              e.preventDefault();
              const q = String(new FormData(e.currentTarget).get('question')).trim();
              if (q && !busy) void run(q);
            }}
          >
            <textarea
              required
              maxLength={350}
              name="question"
              className="rounded border p-2"
              aria-label="Ask about this property"
              placeholder="Ask about this property"
            />
            <p className="text-xs">
              Your question and room title go to the AI guide. Check answers with the owner.
            </p>
            <button disabled={busy} className="rounded-lg bg-slate-900 p-2 text-white">
              Ask guide
            </button>
          </form>
          {size > 0 && (
            <section className="grid gap-2">
              <p>
                Room polygons total {size.toFixed(1)} m². This estimate excludes any unmarked
                spaces.
              </p>
              <label>
                Declared carpet area (m²){' '}
                <input
                  className="w-24 rounded border p-1"
                  value={area}
                  type="number"
                  min="0"
                  step="any"
                  onChange={e => setArea(e.target.value)}
                />
              </label>
              {Number(area) > 0 && <p>Difference {Math.abs(size - Number(area)).toFixed(1)} m²</p>}
              {heading != null && (
                <p>Room heading {Math.round(heading) % 360}° clockwise from north</p>
              )}
              <button className="text-left underline" disabled={busy} onClick={() => void run()}>
                Send public layout for Vastu analysis
              </button>
            </section>
          )}
          {busy && (
            <button
              onClick={() => {
                stop();
                setBusy(false);
              }}
            >
              Stop request
            </button>
          )}
          <p role="status">{answer}</p>
          {canSpeak && answer && !busy && (
            <button className="underline" onClick={() => speak(answer)}>
              Read answer aloud
            </button>
          )}
        </div>
      </dialog>
    </>
  );
}
