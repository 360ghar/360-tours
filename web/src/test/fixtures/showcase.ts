// Public listing fields used to validate the two plan illustrations.
export const showcaseListings = [
  {
    id: 114,
    title: 'Godrej Air — 2BHK Apartment in Sector 85',
    locality: 'Sector 85',
    bedrooms: 2,
    area_sqft: 1135.0,
    city: 'Gurugram',
    is_available: true,
    status: 'available',
    tour_id: null,
    virtual_tour_url: null,
    tour_cover_pano_url: null,
    main_image_url:
      'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286211/360ghar/360ghar/seed/hc_properties/00142-godrej-air-sector-85-2bhk-apartment/listing_images/living_room.jpg',
    floor_plan_url:
      'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286211/360ghar/360ghar/seed/hc_properties/00142-godrej-air-sector-85-2bhk-apartment/floor_plan.jpg',
  },
  {
    id: 96,
    title: 'M3M Escala — 3BHK Apartment in Sector 67',
    locality: 'Sector 67',
    bedrooms: 3,
    area_sqft: 1685.0,
    city: 'Gurugram',
    is_available: true,
    status: 'available',
    tour_id: null,
    virtual_tour_url: null,
    tour_cover_pano_url: null,
    main_image_url:
      'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286207/360ghar/360ghar/seed/hc_properties/00123-m3m-escala-sector-67-3bhk-apartment/listing_images/living_room.jpg',
    floor_plan_url:
      'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286209/360ghar/360ghar/seed/hc_properties/00123-m3m-escala-sector-67-3bhk-apartment/floor_plan.jpg',
  },
] as const;

export function showcasePage(items: readonly unknown[]) {
  return { items, next_cursor: null, has_more: false, limit: 20, total: null };
}

export function listingResponse(url: string, change: Record<string, unknown> = {}) {
  const source = showcaseListings.find(item => url.endsWith('/properties?ids=' + item.id));
  return source
    ? Response.json(showcasePage([{ ...source, ...change }]))
    : new Response(null, { status: 404 });
}
