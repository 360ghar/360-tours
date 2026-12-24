import { API_BASE_URL } from '@/constants/config';

// These are hand-traced illustrations of two public listing plans. An ID alone
// cannot tell us whether the source drawing on a listing has been replaced.
const catalog = [
  {
    id: 114,
    title: 'Godrej Air — 2BHK Apartment in Sector 85',
    locality: 'Sector 85',
    bedrooms: 2,
    area: 1135,
    plan: 'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286211/360ghar/360ghar/seed/hc_properties/00142-godrej-air-sector-85-2bhk-apartment/floor_plan.jpg',
    image:
      'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286211/360ghar/360ghar/seed/hc_properties/00142-godrej-air-sector-85-2bhk-apartment/listing_images/living_room.jpg',
  },
  {
    id: 96,
    title: 'M3M Escala — 3BHK Apartment in Sector 67',
    locality: 'Sector 67',
    bedrooms: 3,
    area: 1685,
    plan: 'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286209/360ghar/360ghar/seed/hc_properties/00123-m3m-escala-sector-67-3bhk-apartment/floor_plan.jpg',
    image:
      'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286207/360ghar/360ghar/seed/hc_properties/00123-m3m-escala-sector-67-3bhk-apartment/listing_images/living_room.jpg',
  },
] as const;

export type ShowcaseProperty = (typeof catalog)[number];

export async function getShowcaseProperty(
  id: number,
  signal?: AbortSignal
): Promise<ShowcaseProperty | null> {
  const source = catalog.find(item => item.id === id);
  if (!source || signal?.aborted) return null;
  // Check anonymous visibility even for a signed-in visitor. Do not retain an
  // account's private listing in the query cache or attach account credentials.
  const controller = new AbortController();
  const cancel = () => controller.abort();
  signal?.addEventListener('abort', cancel);
  const timeout = setTimeout(cancel, 10000);
  try {
    // The detail endpoint records a property view. Background visibility
    // checks use the full listing search, which includes public tour links.
    const response = await fetch(`${API_BASE_URL.replace(/\/$/, '')}/properties?ids=${source.id}`, {
      signal: controller.signal,
      credentials: 'omit',
      cache: 'no-store',
      redirect: 'error',
    });
    if (!response.ok) return null;
    const page = await response.json();
    if (
      !Array.isArray(page?.items) ||
      page.items.length !== 1 ||
      page.has_more !== false ||
      page.next_cursor !== null
    )
      return null;
    const [listing] = page.items;
    if (
      controller.signal.aborted ||
      listing?.id !== id ||
      listing.status !== 'available' ||
      listing.tour_id != null ||
      (listing.tour_cover_pano_url != null && listing.tour_cover_pano_url !== '') ||
      (listing.virtual_tour_url != null && listing.virtual_tour_url !== '') ||
      listing.is_available !== true ||
      listing.city !== 'Gurugram' ||
      listing.locality !== source.locality ||
      listing.title !== source.title ||
      listing.bedrooms !== source.bedrooms ||
      listing.area_sqft !== source.area ||
      listing.floor_plan_url !== source.plan ||
      listing.main_image_url !== source.image
    )
      return null;
    return source;
  } catch {
    return null;
  } finally {
    clearTimeout(timeout);
    signal?.removeEventListener('abort', cancel);
  }
}

export const SHOWCASE_IDS = catalog.map(item => item.id);
export const showcaseUrl = (id: number) => `/showcase/${id}`;
