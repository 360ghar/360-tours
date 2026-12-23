import { useLandingMode } from './useLandingMode';
import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { ArrowUpRight, ChevronRight, View } from 'lucide-react';
import { Link } from 'react-router-dom';
import drawing from '@/content/showcase/114';
import { getShowcaseProperty, showcaseUrl } from '@/lib/showcase';

const steps = [
  {
    title: 'Start with a space',
    text: 'Upload a floor plan or walkthrough video, or take a series of photos on your phone. Your first draft is private.',
    caption: 'Floor plan',
    room: 'plan',
  },
  {
    title: 'Review each room',
    text: 'Walk the layout, check the doors and adjust furniture. For photo tours, connect rooms with hotspots.',
    caption: '3D walkthrough',
    room: 'walk',
  },
  {
    title: 'Share the tour',
    text: 'Send buyers a link or embed the published tour on your website. They can look around on their phone or computer.',
    caption: 'Visitor view',
    room: 'living',
  },
];

function Study({ step }: { step: number }) {
  return (
    <div key={step} aria-hidden className={'study study-' + step}>
      {step === 0 ? (
        <svg viewBox="-1 -12 12 13" fill="none" stroke="currentColor" strokeWidth=".045">
          <g transform="scale(1 -1)">
            {drawing.rooms?.map(room => (
              <polygon key={room.id} points={room.polygon.map(p => p.join(',')).join(' ')} />
            ))}
            {drawing.rooms?.flatMap(room =>
              room.polygon.map(([x, y], i) => (
                <circle key={room.id + '-' + i} cx={x} cy={y} r=".06" fill="currentColor" />
              ))
            )}
          </g>
        </svg>
      ) : step === 1 ? (
        <img src="/showcase/114/miniature.webp" alt="" loading="lazy" />
      ) : (
        <div className="handset">
          <img src="/showcase/114/cover.webp" alt="" loading="lazy" />
          <View />
        </div>
      )}
    </div>
  );
}

export function HowItWorks() {
  const { mode } = useLandingMode();
  const [step, setStep] = useState(0);
  const { data: home } = useQuery({
    queryKey: ['landing-property', 114],
    queryFn: ({ signal }) => getShowcaseProperty(114, signal),
    gcTime: 0,
  });
  const selected = steps[step];
  return (
    <section id="how-it-works" aria-labelledby="steps-title" className="process scroll-mt-24">
      <div>
        <h2 id="steps-title" className="font-display">
          How it works
        </h2>
        <ol>
          {steps.map(({ title, text }, index) => (
            <li key={title}>
              <h3>
                {home ? (
                  <button
                    type="button"
                    onClick={() => setStep(index)}
                    aria-pressed={step === index}
                  >
                    <span aria-hidden>0{index + 1}</span>
                    {title}
                    <ChevronRight aria-hidden />
                  </button>
                ) : (
                  title
                )}
              </h3>
              {(!home || step === index) && <p>{text}</p>}
            </li>
          ))}
        </ol>
      </div>
      {home && (
        <Link
          state={{ homeView: mode }}
          className="study-link"
          to={showcaseUrl(home.id) + '?room=' + selected.room}
        >
          <Study step={step} />
          <span className="study-caption">
            <span>Godrej Air · Artist’s impression</span>
            <strong>
              {selected.caption} <ArrowUpRight size={18} aria-hidden />
            </strong>
          </span>
        </Link>
      )}
    </section>
  );
}
