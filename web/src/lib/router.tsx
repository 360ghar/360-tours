/* eslint-disable react-refresh/only-export-components */
import { lazy, Suspense, Component } from 'react';
import type { ReactNode } from 'react';
import { createBrowserRouter, Navigate, redirect, useSearchParams } from 'react-router-dom';
import { ROUTES } from '@/constants';
import { Button, PageLoader } from '@/components/ui';
import { useAuthStore } from '@/stores/authStore';

// Layouts (eagerly loaded — needed immediately)
import { DashboardLayout } from '@/components/layout/DashboardLayout';
import { AuthLayout } from '@/components/layout/AuthLayout';
import { PublicLayout } from '@/components/layout/PublicLayout';
import { landingModeFrom } from '@/components/landing/useLandingMode';

// Auth guard component
import { ProtectedRoute } from '@/components/features/ProtectedRoute';

// Landing page (eagerly loaded — first paint)
import { HomePage } from '@/pages/HomePage';
import { BestPage } from '@/pages/BestPage';
import { BEST_PAGES } from '@/content/bestPages';

// Auth Pages (eagerly loaded — common entry point)
import { LoginPage } from '@/pages/auth/LoginPage';
import { RegisterPage } from '@/pages/auth/RegisterPage';
import { ForgotPasswordPage } from '@/pages/auth/ForgotPasswordPage';
import { AuthCallbackPage } from '@/pages/auth/AuthCallbackPage';

// Lazy-loaded pages
const ShowcasePage = lazy(() => import('@/pages/ShowcasePage'));
const DashboardPage = lazy(() =>
  import('@/pages/dashboard/DashboardPage').then(m => ({ default: m.DashboardPage }))
);
const ToursPage = lazy(() =>
  import('@/pages/tours/ToursPage').then(m => ({ default: m.ToursPage }))
);
const TourCreatePage = lazy(() =>
  import('@/pages/tours/TourCreatePage').then(m => ({ default: m.TourCreatePage }))
);
const GuidedCapturePage = lazy(() =>
  import('@/pages/tours/GuidedCapturePage').then(m => ({ default: m.GuidedCapturePage }))
);
const TourEditPage = lazy(() =>
  import('@/pages/tours/TourEditPage').then(m => ({ default: m.TourEditPage }))
);
const TourViewPage = lazy(() =>
  import('@/pages/tours/TourViewPage').then(m => ({ default: m.TourViewPage }))
);
const TourAnalyticsPage = lazy(() =>
  import('@/pages/tours/TourAnalyticsPage').then(m => ({ default: m.TourAnalyticsPage }))
);
const MediaLibraryPage = lazy(() =>
  import('@/pages/media/MediaLibraryPage').then(m => ({ default: m.MediaLibraryPage }))
);
const AnalyticsPage = lazy(() =>
  import('@/pages/analytics/AnalyticsPage').then(m => ({ default: m.AnalyticsPage }))
);
const ProfilePage = lazy(() =>
  import('@/pages/settings/ProfilePage').then(m => ({ default: m.ProfilePage }))
);
const SettingsPage = lazy(() =>
  import('@/pages/settings/SettingsPage').then(m => ({ default: m.SettingsPage }))
);
const PublicTourPage = lazy(() =>
  import('@/pages/PublicTourPage').then(m => ({ default: m.PublicTourPage }))
);
const EmbedTourPage = lazy(() =>
  import('@/pages/EmbedTourPage').then(m => ({ default: m.EmbedTourPage }))
);
const LocalTourPage = lazy(() =>
  import('@/pages/LocalTourPage').then(m => ({ default: m.LocalTourPage }))
);

// 404 page (eagerly loaded — users hitting unknown routes shouldn't see a spinner)
import { NotFoundPage } from '@/pages/NotFoundPage';

class ChunkErrorBoundary extends Component<{ children: ReactNode }, { hasError: boolean }> {
  state = { hasError: false };
  static getDerivedStateFromError() {
    return { hasError: true };
  }
  render() {
    if (this.state.hasError) {
      return (
        <div
          role="alert"
          className="flex min-h-[60vh] flex-col items-center justify-center gap-4 p-8 text-center"
        >
          <p className="text-[var(--color-text-muted)]">
            Failed to load this page. Reload to get the latest app files.
          </p>
          <Button onClick={() => window.location.reload()}>Reload</Button>
        </div>
      );
    }
    return this.props.children;
  }
}

const GuideRoute = lazy(() => import('@/pages/GuidePage').then(m => ({ default: m.GuideRoute })));
const guideSlugs = [
  'guides',
  'features',
  'pricing',
  'about',
  'examples',
  'virtual-tour-creator',
  '360-photo-viewer',
  'panorama-formats',
  'interactive-hotspots',
  'ai-virtual-tour-creator',
  'embed-virtual-tour',
  'developer-guides',
  'virtual-tour-qr-code',
  'real-estate-virtual-tours',
  'virtual-tour-software-for-photographers',
  'hotel-virtual-tours',
  'venue-virtual-tours',
  'education-virtual-tours',
  'architecture-virtual-tours',
  'virtual-gallery-tours',
  'compare',
];
function LazyPage({ children }: { children: ReactNode }) {
  return (
    <Suspense fallback={<PageLoader />}>
      <ChunkErrorBoundary>{children}</ChunkErrorBoundary>
    </Suspense>
  );
}

/** Keep explicit homepage links public. Bare / remains the signed-in dashboard shortcut. */
function RootRedirect({ children }: { children: ReactNode }) {
  const isAuthenticated = useAuthStore(s => s.isAuthenticated);
  const isLoading = useAuthStore(s => s.isLoading);
  const [params] = useSearchParams();
  if (landingModeFrom(params.get('view'))) return <>{children}</>;
  // Only the default entry point needs a session decision before rendering.
  if (isLoading) return <PageLoader message="Loading..." />;
  if (isAuthenticated) return <Navigate to={ROUTES.DASHBOARD} replace />;
  return <>{children}</>;
}

export const router = createBrowserRouter([
  // Public routes
  {
    path: '/',
    element: (
      <RootRedirect>
        <PublicLayout />
      </RootRedirect>
    ),
    children: [{ index: true, element: <HomePage /> }],
  },

  {
    element: <PublicLayout />,
    children: guideSlugs.map(slug => ({
      path: '/' + slug,
      element: (
        <LazyPage>
          <GuideRoute key={slug} slug={slug} />
        </LazyPage>
      ),
    })),
  },

  // "Best X" comparison pages (public, static HTML at build time)
  {
    element: <PublicLayout />,
    children: BEST_PAGES.map(page => ({
      path: `/${page.slug}`,
      element: <BestPage page={page} />,
    })),
  },

  // Auth routes
  {
    path: '/',
    element: <AuthLayout />,
    children: [
      { path: ROUTES.LOGIN, element: <LoginPage /> },
      { path: ROUTES.REGISTER, element: <RegisterPage /> },
      { path: ROUTES.FORGOT_PASSWORD, element: <ForgotPasswordPage /> },
    ],
  },

  // Protected dashboard routes
  {
    path: '/',
    element: (
      <ProtectedRoute>
        <DashboardLayout />
      </ProtectedRoute>
    ),
    children: [
      {
        path: ROUTES.DASHBOARD,
        element: (
          <LazyPage>
            <DashboardPage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.TOURS,
        element: (
          <LazyPage>
            <ToursPage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.TOUR_CREATE,
        element: (
          <LazyPage>
            <TourCreatePage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.TOUR_CAPTURE,
        element: (
          <LazyPage>
            <GuidedCapturePage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.TOUR_EDIT,
        element: (
          <LazyPage>
            <TourEditPage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.TOUR_VIEW,
        element: (
          <LazyPage>
            <TourViewPage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.TOUR_ANALYTICS,
        element: (
          <LazyPage>
            <TourAnalyticsPage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.MEDIA,
        element: (
          <LazyPage>
            <MediaLibraryPage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.ANALYTICS,
        element: (
          <LazyPage>
            <AnalyticsPage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.PROFILE,
        element: (
          <LazyPage>
            <ProfilePage />
          </LazyPage>
        ),
      },
      {
        path: ROUTES.SETTINGS,
        element: (
          <LazyPage>
            <SettingsPage />
          </LazyPage>
        ),
      },
    ],
  },
  {
    path: ROUTES.AUTH_CALLBACK,
    element: <AuthCallbackPage />,
  },

  // Public tour viewing (no auth required)
  {
    path: ROUTES.SHOWCASE,
    element: (
      <LazyPage>
        <ShowcasePage />
      </LazyPage>
    ),
  },
  {
    path: ROUTES.PUBLIC_TOUR,
    element: (
      <LazyPage>
        <PublicTourPage />
      </LazyPage>
    ),
  },

  // Legacy 3D link (the 3D viewer was removed): send old shared URLs to the 360 viewer.
  {
    path: '/view3d/:id',
    loader: ({ params }) => redirect(`/view/${encodeURIComponent(params.id ?? '')}`),
  },

  // Legacy capture session link (web capture was removed; the phone app captures now).
  {
    path: ROUTES.TOUR_CAPTURE_SESSION,
    loader: () => redirect(ROUTES.TOUR_CAPTURE),
  },

  // Embedded tour (no chrome, just viewer)
  {
    path: ROUTES.EMBED_TOUR,
    element: (
      <LazyPage>
        <EmbedTourPage />
      </LazyPage>
    ),
  },

  // Local spatial-tour harness (DEV ONLY) — renders properties/<id>/tour.json.
  // The Vite dev plugin that serves /seed_properties/* is not in production
  // builds (import.meta.env.DEV is also true under vitest), so in prod this
  // route is replaced by the 404 page.
  {
    path: ROUTES.LOCAL_TOUR,
    element: import.meta.env.DEV ? (
      <LazyPage>
        <LocalTourPage />
      </LazyPage>
    ) : (
      <NotFoundPage />
    ),
  },

  // 404 fallback (eagerly loaded — no spinner on unknown routes)
  {
    path: '*',
    element: <NotFoundPage />,
  },
]);
