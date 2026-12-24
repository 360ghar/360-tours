import { DraftingCompass, Images, MapPinned, Smartphone, Video } from 'lucide-react';

const sources = [
  {
    icon: Smartphone,
    label: 'Phone camera',
    detail: 'Use the 360 Tours app to take a guided series of photos in each room.',
  },
  {
    icon: Images,
    label: '360° photos',
    detail: 'Upload existing panoramas. Link them yourself or review AI suggestions for hotspots.',
  },
  {
    icon: Video,
    label: 'Walkthrough video',
    detail:
      'Upload a phone or 360° video. The available views depend on what your camera captured.',
  },
  {
    icon: DraftingCompass,
    label: 'Floor plan',
    detail:
      'Review rooms from a floor drawing or RoomPlan file. Estimated views carry an artist’s impression label.',
  },
  {
    icon: MapPinned,
    label: 'Map and building',
    detail:
      'Check the map pin and building outline to show an estimated exterior and its surroundings.',
  },
];

export function FeaturesGrid() {
  return (
    <section
      id="features"
      aria-labelledby="sources-title"
      className="grid scroll-mt-20 gap-8 py-12 md:grid-cols-[0.75fr_1.25fr] lg:py-20"
    >
      <h2
        id="sources-title"
        className="max-w-[9em] text-balance font-display text-3xl font-semibold tracking-[-0.01em] [word-spacing:0.04em] sm:text-4xl lg:text-5xl"
      >
        Five ways to start a tour
      </h2>
      <ul className="divide-y divide-[var(--color-border)]">
        {sources.map(({ icon: Icon, label, detail }) => (
          <li key={label} className="flex gap-4 py-5 first:pt-0 last:pb-0">
            <Icon size={23} className="mt-0.5 shrink-0" aria-hidden="true" />
            <div>
              <h3 className="text-lg font-bold">{label}</h3>
              <p className="mt-1 max-w-[35rem] leading-relaxed text-[var(--landing-text-body)]">
                {detail}
              </p>
            </div>
          </li>
        ))}
      </ul>
    </section>
  );
}
