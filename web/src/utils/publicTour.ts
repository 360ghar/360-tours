import type { Tour } from '@/types';

type Publication = Pick<Tour, 'status' | 'visibility' | 'moderation_status'>;

// Public payloads omit moderation entirely. The backend filters them before projection.
// Unlisted releases use is_public=false and are intended to work by direct link.
export function moderationBlock(tour?: Publication | null) {
  switch (tour?.moderation_status) {
    case 'flagged':
      return 'Under review. Sharing is unavailable until approval.';
    case 'rejected':
      return 'Publication rejected. Sharing is unavailable.';
    case undefined:
    case 'none':
    case 'approved':
      return null;
    default:
      return 'Publication status is unavailable.';
  }
}
export function isPlayablePublicTour(tour: Publication | null | undefined): boolean {
  return (
    tour?.status === 'published' &&
    (tour.visibility === 'public' || tour.visibility === 'unlisted') &&
    !moderationBlock(tour)
  );
}

// A signed-in request for someone else's tour can return the anonymous projection.
export function ownerShareBlock(tour?: Publication & Partial<Pick<Tour, 'user_id'>> & { media_release_ready?: boolean | null }) {
  if (!tour || !Number.isInteger(tour.user_id)) return 'Only the owner can manage sharing.';
  const review = moderationBlock(tour);
  if (review) return review;
  if (tour.status !== 'published') return 'Publish the tour to share it.';
  if (tour.media_release_ready === false) return 'This tour has no playable media release. Review its media and republish before sharing.';
  return isPlayablePublicTour(tour)
    ? null
    : 'Choose Unlisted or Public in settings to share this tour.';
}
