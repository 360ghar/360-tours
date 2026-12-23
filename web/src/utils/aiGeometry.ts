export const ESTIMATED_LABEL = 'Estimated';
export const ESTIMATED_HELP = 'Placed by AI. Check it, then confirm it.';

export function isEstimatedHotspot({ auto_source }: { auto_source?: string | null }) {
  return auto_source === 'geometry' || auto_source === 'llm';
}
export function isEstimatedPosition({
  position_m,
}: {
  position_m?: { estimated?: boolean } | null;
}) {
  return position_m?.estimated === true;
}
