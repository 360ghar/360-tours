import { useEffect, useRef, useState } from 'react';
import { Outlet, Link, useLocation } from 'react-router-dom';
import { Moon, Sun, Monitor, Menu, X, ChevronDown, Layers3 } from 'lucide-react';
import {
  landingModes,
  useLandingActions,
  useLandingMode,
} from '@/components/landing/useLandingMode';
import { ROUTES } from '@/constants';
import { BEST_PAGES } from '@/content/bestPages';
import { useUIStore } from '@/stores';

const sections = [
  ['#tours', 'Explore tours'],
  ['#how-it-works', 'How it works'],
  ['#features', 'Ways to create'],
  ['#pricing', 'Pricing'],
] as const;

function Logo({ to }: { to: string }) {
  return (
    <Link to={to} className="inline-flex min-h-11 items-center gap-2.5" aria-label="360 Tours home">
      <span className="grid size-9 place-items-center rounded-lg bg-[var(--landing-accent)]">
        <img src="/logo-mark-white.png" alt="" width={24} height={24} />
      </span>
      <span className="font-display text-xl font-semibold [word-spacing:0.04em]">360 Tours</span>
    </Link>
  );
}

export function PublicLayout() {
  const { theme, toggleTheme } = useUIStore();
  const { pathname } = useLocation();
  const { mode, select } = useLandingMode();
  const { signedIn, create } = useLandingActions();
  const home = pathname === '/';
  const homeUrl = signedIn ? `/?view=${mode}` : '/';
  const [menuOpen, setMenuOpen] = useState(false);
  const menuButton = useRef<HTMLButtonElement>(null);

  useEffect(() => {
    if (!menuOpen) return;

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setMenuOpen(false);
        menuButton.current?.focus();
      }
    };

    document.addEventListener('keydown', handleKeyDown);
    return () => document.removeEventListener('keydown', handleKeyDown);
  }, [menuOpen]);

  const navigation = sections.map(([href, label]) => (
    <a
      key={href}
      href={home ? href : `${homeUrl}${href}`}
      className="flex min-h-11 items-center hover:underline underline-offset-4"
      onClick={() => setMenuOpen(false)}
    >
      {label}
    </a>
  ));
  const authLinks = (
    <>
      <Link
        to={signedIn ? ROUTES.DASHBOARD : ROUTES.LOGIN}
        onClick={() => setMenuOpen(false)}
        className="inline-flex min-h-11 items-center hover:underline underline-offset-4"
      >
        {signedIn ? 'Dashboard' : 'Sign in'}
      </Link>
      <Link
        {...create}
        onClick={() => setMenuOpen(false)}
        className="tour-start inline-flex min-h-11 items-center rounded-lg bg-[var(--landing-text-hero)] px-5 font-bold text-[var(--landing-bg)] hover:opacity-85"
      >
        {signedIn ? 'Create a tour' : 'Get started'}
      </Link>
    </>
  );

  return (
    <div
      className={
        (home ? 'tour-home view-' + mode + ' ' : '') +
        'flex min-h-screen flex-col bg-[var(--landing-bg)] text-[var(--landing-text-hero)]'
      }
    >
      <header className="sticky top-0 z-[var(--z-sticky)] bg-[var(--landing-bg)] text-sm font-medium">
        <div className="mx-auto flex h-16 max-w-[1440px] items-center justify-between px-5 sm:px-8 lg:h-20 lg:px-12">
          <Logo to={homeUrl} />
          <nav aria-label="Main" className="hidden items-center gap-8 lg:flex">
            {navigation}
          </nav>
          <div className="flex items-center lg:gap-4">
            {home && (
              <label className="home-view">
                <Layers3 size={16} aria-hidden />
                <span>{landingModes[mode]}</span>
                <ChevronDown size={14} aria-hidden />
                <select
                  aria-label="Homepage view"
                  value={mode}
                  onChange={event => {
                    setMenuOpen(false);
                    select(event.target.value);
                  }}
                >
                  {Object.entries(landingModes).map(([value, label]) => (
                    <option key={value} value={value}>
                      {label}
                    </option>
                  ))}
                </select>
              </label>
            )}
            <button
              onClick={toggleTheme}
              className="grid size-11 cursor-pointer place-items-center rounded-lg hover:bg-[var(--landing-accent-subtle)]"
              aria-label={`Switch theme. Current theme: ${theme}`}
            >
              {theme === 'dark' ? (
                <Sun size={19} />
              ) : theme === 'light' ? (
                <Moon size={19} />
              ) : (
                <Monitor size={19} />
              )}
            </button>
            <div className="hidden items-center gap-6 lg:flex">{authLinks}</div>
            <button
              ref={menuButton}
              onClick={() => setMenuOpen(!menuOpen)}
              className="grid size-11 cursor-pointer place-items-center rounded-lg hover:bg-[var(--landing-accent-subtle)] lg:hidden"
              aria-label={menuOpen ? 'Close menu' : 'Open menu'}
              aria-expanded={menuOpen}
              aria-controls="public-mobile-menu"
            >
              {menuOpen ? <X size={22} /> : <Menu size={22} />}
            </button>
          </div>
        </div>
        <nav
          aria-label="Mobile"
          id="public-mobile-menu"
          hidden={!menuOpen}
          className="absolute inset-x-0 top-full max-h-[calc(100dvh-4rem)] overflow-auto border-y border-[var(--color-border)] bg-[var(--landing-bg)] px-5 py-3 shadow-lg lg:hidden"
        >
          {navigation}
          <div className="mt-2 flex items-center gap-6 border-t border-[var(--color-border)] pt-3">
            {authLinks}
          </div>
        </nav>
      </header>

      <main className="flex-1">
        <Outlet />
      </main>

      <footer className="bg-[var(--landing-bg-dark)] text-sm text-white">
        <div className="mx-auto grid max-w-[1440px] grid-cols-2 gap-8 px-5 py-12 sm:px-8 md:grid-cols-[1.1fr_0.8fr_1.4fr_0.8fr] lg:px-12">
          <div className="col-span-2 md:col-span-1">
            <Logo to={homeUrl} />
            <p className="mt-3 text-white/75">
              © {new Date().getFullYear()}{' '}
              <a className="hover:underline" href="https://360ghar.com">
                360Ghar
              </a>
            </p>
          </div>
          <div>
            <h2 className="py-3 font-bold">Product</h2>
            <div className="text-white/75">{navigation}</div>
          </div>
          <div className="col-span-2 row-start-3 md:col-span-1 md:row-auto">
            <h2 className="py-3 font-bold">Guides</h2>
            {BEST_PAGES.map(page => (
              <Link
                key={page.slug}
                to={`/${page.slug}`}
                className="flex min-h-11 items-center text-white/75 hover:underline"
              >
                {page.term}
              </Link>
            ))}
          </div>
          <div>
            <h2 className="py-3 font-bold">Legal</h2>
            <a
              href="https://360ghar.com/policies/privacy-policy"
              target="_blank"
              rel="noopener noreferrer"
              className="flex min-h-11 items-center text-white/75 hover:underline"
            >
              Privacy policy
            </a>
            <a
              href="https://360ghar.com/policies/terms-of-service"
              target="_blank"
              rel="noopener noreferrer"
              className="flex min-h-11 items-center text-white/75 hover:underline"
            >
              Terms of service
            </a>
          </div>
        </div>
      </footer>
    </div>
  );
}
