import { ArrowUpRight } from 'lucide-react';
import { Link } from 'react-router-dom';
import { useLandingActions } from './useLandingMode';

export function PricingSection() {
  const { signedIn, create } = useLandingActions();
  return (
    <section
      id="pricing"
      aria-labelledby="pricing-title"
      className="grid scroll-mt-24 items-start gap-6 border-t border-[var(--color-border)] py-12 md:grid-cols-[0.75fr_1.25fr] lg:py-16"
    >
      <h2
        id="pricing-title"
        className="font-display text-3xl font-semibold tracking-[-0.01em] [word-spacing:0.04em] sm:text-4xl lg:text-5xl"
      >
        Pricing
      </h2>
      <div>
        <p className="max-w-[35rem] leading-relaxed text-[var(--landing-text-body)]">
          Anyone can explore a public tour without an account.{' '}
          {!signedIn && 'To create a tour, sign in with 360Ghar. '}
          Some processing steps use credits and require your consent before they start.
        </p>
        <Link
          {...create}
          className="tour-start mt-6 inline-flex min-h-12 items-center gap-2 rounded-lg bg-[var(--landing-accent)] px-5 font-bold text-black hover:bg-[#ff714e]"
        >
          Create a tour <ArrowUpRight size={19} aria-hidden="true" />
        </Link>
      </div>
    </section>
  );
}
