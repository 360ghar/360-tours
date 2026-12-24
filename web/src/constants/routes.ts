// Routes
export const ROUTES = {
  HOME: '/',
  LOGIN: '/login',
  REGISTER: '/register',
  FORGOT_PASSWORD: '/forgot-password',
  AUTH_CALLBACK: '/auth/callback',
  DASHBOARD: '/dashboard',
  TOURS: '/tours',
  TOUR_CREATE: '/tours/create',
  /** "Capture with the app": QR code and link to the 360 Tours phone app (`?property_id=<id>`). */
  TOUR_CAPTURE: '/tours/capture',
  /** Legacy link of the removed web capture. The router redirects it to TOUR_CAPTURE. */
  TOUR_CAPTURE_SESSION: '/tours/capture/:sessionId',
  TOUR_EDIT: '/tours/:id/edit',
  TOUR_VIEW: '/tours/:id',
  TOUR_ANALYTICS: '/tours/:id/analytics',
  MEDIA: '/media',
  ANALYTICS: '/analytics',
  PROFILE: '/profile',
  SETTINGS: '/settings',
  SHOWCASE: '/showcase/:propertyId',
  PUBLIC_TOUR: '/view/:id',
  EMBED_TOUR: '/embed/:id',
  LOCAL_TOUR: '/local/:propertyId',
} as const;
