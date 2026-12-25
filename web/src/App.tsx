import { RouterProvider } from 'react-router-dom';
import { QueryProvider } from '@/lib/queryClient';
import { router } from '@/lib/router';
import { Toaster } from '@/components/ui/Toaster';
import { ConfirmDialog } from '@/components/ui/ConfirmDialog';
import { ErrorBoundary } from '@/components/features/ErrorBoundary';
import { GlobalErrorHandler, OfflineIndicator } from '@/components/common';
import { useEffect } from 'react';
import { useAuthStore } from '@/stores';
import { useUIStore } from '@/stores';
import { applyTheme } from '@/stores/uiStore';
import { onAuthExpired } from '@/api';

function ThemeInitializer() {
  const { theme } = useUIStore();

  useEffect(() => {
    applyTheme(theme);
  }, [theme]);

  return null;
}

function AuthInitializer() {
  const checkAuth = useAuthStore(s => s.checkAuth);

  useEffect(() => {
    checkAuth();
  }, [checkAuth]);

  // Only clear the store. ProtectedRoute then opens the login page and keeps the
  // way back. A public tour stays open, and a sign-in page can show its error.
  useEffect(() => onAuthExpired(() => useAuthStore.getState().clearAuth()), []);

  // The router mounts immediately, even while checkAuth is still in flight.
  // Public routes (/view/:id, /embed/:id, the landing page) have
  // no dependency on the session and must never wait on it — a slow or failing
  // /users/me used to blank the embedded viewer for the whole retry window.
  // Routes that DO depend on auth gate themselves: ProtectedRoute renders a
  // PageLoader while `isLoading`, and RootRedirect does the same for `/`.
  return <RouterProvider router={router} />;
}

export default function App() {
  return (
    <ErrorBoundary>
      <QueryProvider>
        <ThemeInitializer />
        <GlobalErrorHandler />
        <AuthInitializer />
        <Toaster />
        <ConfirmDialog />
        <OfflineIndicator />
      </QueryProvider>
    </ErrorBoundary>
  );
}
