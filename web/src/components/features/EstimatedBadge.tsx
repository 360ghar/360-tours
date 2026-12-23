import { Badge } from '@/components/ui';
import { ESTIMATED_LABEL, ESTIMATED_HELP } from '@/utils/aiGeometry';

export function EstimatedBadge({
  className,
  'aria-label': label,
}: {
  className?: string;
  'aria-label'?: string;
}) {
  return (
    <Badge className={className} aria-label={label} title={ESTIMATED_HELP} variant="outline">
      {ESTIMATED_LABEL}
    </Badge>
  );
}
