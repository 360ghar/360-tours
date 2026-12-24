import { lazy } from 'react';

// Keep WebGL, scene construction and controls out of the initial panorama bundle.
export const Walkthrough = lazy(() =>
  import('./walkthrough/PlanWalkthrough').then(module => ({ default: module.PlanWalkthrough }))
);
