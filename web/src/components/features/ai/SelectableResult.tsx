import { Check } from 'lucide-react';
import type { ReactNode } from 'react';
import { cn } from '@/utils';

/** A result card. A click anywhere on it, `ResultCheckbox` included, toggles it. */
export function SelectableResultCard({
  selected,
  onToggle,
  className,
  children,
}: {
  selected: boolean;
  onToggle: () => void;
  className: string;
  children: ReactNode;
}) {
  return (
    <div
      className={cn(
        'rounded-lg border cursor-pointer transition-colors',
        selected
          ? 'border-[var(--color-primary-500)] bg-[var(--color-primary-50)]'
          : 'border-[var(--color-border)] hover:bg-[var(--color-surface-elevated)]',
        className
      )}
      onClick={onToggle}
    >
      {children}
    </div>
  );
}

/**
 * The control of a `SelectableResultCard`: its click bubbles to the card. The
 * card itself is not the checkbox, because a checkbox hides the text inside it
 * from screen readers.
 */
export function ResultCheckbox({ selected, name }: { selected: boolean; name: string }) {
  return (
    <button
      type="button"
      role="checkbox"
      aria-checked={selected}
      aria-label={`Select ${name}`}
      className={cn(
        'w-5 h-5 rounded border-2 flex items-center justify-center shrink-0 cursor-pointer',
        selected
          ? 'bg-[var(--color-primary-500)] border-[var(--color-primary-500)]'
          : 'border-[var(--color-border)]'
      )}
    >
      {selected && <Check className="h-3 w-3 text-white" />}
    </button>
  );
}
