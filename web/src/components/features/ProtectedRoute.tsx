import { ReactNode } from 'react';
import { Navigate, useLocation } from 'react-router-dom';
import { useAuthStore } from '@/stores';
import { ROUTES } from '@/constants';
import { PageLoader } from '@/components/ui';
import { AiRetryError } from './ai/AiRetryError';

interface ProtectedRouteProps {
  children: ReactNode;
  requiredRole?: 'user' | 'agent' | 'admin';
}

export function ProtectedRoute({ children, requiredRole }: ProtectedRouteProps) {
  const location = useLocation();
  const { isAuthenticated, isLoading, user, tokens, checkAuth } = useAuthStore();

  // Show loading while checking auth
  if (isLoading) {
    return <PageLoader message="Checking authentication..." />;
  }

  // If an authenticated session is still hydrating its user profile, wait.
  if (tokens && isAuthenticated && !user) {
    return <PageLoader message="Loading user..." />;
  }

  // The session is kept but the server could not load its account: try again here.
  if (tokens && !isAuthenticated) {
    return (
      <main className="flex min-h-screen items-center justify-center p-4">
        <AiRetryError
          error="We couldn't load your account. You are still signed in. Please try again."
          onRetry={() => void checkAuth()}
        />
      </main>
    );
  }

  // Not authenticated - redirect to login
  if (!isAuthenticated) {
    return <Navigate to={ROUTES.LOGIN} state={{ from: location }} replace />;
  }

  // Check role if required
  if (requiredRole && user?.role !== requiredRole && user?.role !== 'admin') {
    return <Navigate to={ROUTES.DASHBOARD} replace />;
  }

  return <>{children}</>;
}
