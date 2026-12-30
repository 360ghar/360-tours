// Query Keys for TanStack Query
export const QUERY_KEYS = {
  USER: 'user',
  TOURS: 'tours',
  TOUR: 'tour',
  TOUR_LOCATION: 'tour-location',
  PLAN_MODEL: 'plan-model',
  TOUR_WORLDS: 'tour-worlds',
  SCENES: 'scenes',
  HOTSPOTS: 'hotspots',
  FLOOR_PLANS: 'floor-plans',
  ANALYTICS: 'analytics',
  DASHBOARD_STATS: 'dashboard-stats',
  DASHBOARD_REALTIME: 'dashboard-realtime',
  MEDIA_FILES: 'media-files',
  AI_JOBS: 'ai-jobs',
  MY_PROPERTIES: 'my-properties',
  // Anonymous viewer queries. The string values are load-bearing: they are the
  // cache keys the public/embed viewers already share.
  PUBLIC_TOUR: 'public-tour',
} as const;

// Local Storage Keys
export const STORAGE_KEYS = {
  AUTH_TOKENS: '*********************',
  THEME: '360viewer_theme',
  /** Set while a code has opened a session whose new password is not saved. */
  PASSWORD_PENDING: '360viewer_password_pending',
  // sessionStorage (not localStorage): cleared when the tab closes.
  OAUTH_NEXT: '********************',
} as const;
