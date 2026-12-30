import { useEffect } from 'react';
import { Outlet, Link, useLocation } from 'react-router-dom';
import { ROUTES } from '@/constants';
import { authReturnPath } from '@/lib/authReturn';
import { supabaseAuth } from '@/lib/supabaseAuth';

export function AuthLayout() {
  const location = useLocation();
  const from = authReturnPath(location);
  const isLogin = location.pathname === ROUTES.LOGIN;

  // Leaving a page between its code and the new password ends the session of the code.
  useEffect(() => () => void supabaseAuth.endPasswordPending(), [location.pathname]);

  return (
    <div className="flex min-h-screen">
      {/* Left Side - Form */}
      <div className="flex flex-1 flex-col justify-center px-4 py-12 sm:px-6 lg:flex-none lg:px-20 xl:px-24">
        <div className="mx-auto w-full max-w-sm lg:w-96">
          {/* Logo */}
          <div className="mb-8">
            <Link to="/" className="flex items-center gap-3" aria-label="360 Tours home">
              <div className="flex h-10 w-10 items-center justify-center rounded-lg bg-[var(--landing-accent)]">
                <img src="/logo-mark-white.png" alt="" className="h-6 w-6" draggable={false} />
              </div>
              <span className="font-display text-xl font-semibold [word-spacing:0.04em] text-[var(--color-text-primary)]">
                360 Tours
              </span>
            </Link>
          </div>

          {/* Form Content */}
          <Outlet />

          {/* Footer Links */}
          <div className="mt-8 text-center text-sm text-[var(--color-text-muted)]">
            {isLogin ? (
              <>
                Don't have an account?{' '}
                <Link
                  to={ROUTES.REGISTER}
                  state={{ from }}
                  className="font-medium text-[var(--color-primary-600)] hover:text-[var(--color-primary-700)]"
                >
                  Sign up
                </Link>
              </>
            ) : (
              <>
                Already have an account?{' '}
                <Link
                  to={ROUTES.LOGIN}
                  state={{ from }}
                  className="font-medium text-[var(--color-primary-600)] hover:text-[var(--color-primary-700)]"
                >
                  Sign in
                </Link>
              </>
            )}
          </div>
        </div>
      </div>

      <aside className="relative hidden w-0 flex-1 overflow-hidden bg-[#241e16] lg:flex lg:items-end">
        <img
          src="/demo/living-room-panorama.webp"
          alt=""
          className="absolute inset-0 size-full object-cover"
        />
        <div className="relative w-full bg-gradient-to-t from-black/90 via-black/65 to-transparent px-12 pt-32 pb-16 text-white">
          <h2 className="font-display text-4xl font-semibold [word-spacing:0.04em]">
            Bring buyers inside.
          </h2>
          <p className="mt-3 max-w-md text-lg leading-relaxed">
            Build a private draft, review the rooms and share your tour when it’s ready.
          </p>
        </div>
      </aside>
    </div>
  );
}
