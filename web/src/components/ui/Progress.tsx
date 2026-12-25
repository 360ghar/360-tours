import * as React from 'react';
import * as ProgressPrimitive from '@radix-ui/react-progress';
import { cn } from '@/utils';

const Progress = React.forwardRef<
  React.ElementRef<typeof ProgressPrimitive.Root>,
  React.ComponentPropsWithoutRef<typeof ProgressPrimitive.Root>
>(({ className, value, ...props }, ref) => {
  const max = typeof props.max === 'number' ? props.max : 100;
  const clampedValue =
    typeof value === 'number' ? Math.min(Math.max(value, 0), max) : value;
  const indicatorValue =
    typeof clampedValue === 'number' && max > 0 ? (clampedValue / max) * 100 : 0;

  return (
    <ProgressPrimitive.Root
      ref={ref}
      className={cn(
        'relative h-2 w-full overflow-hidden rounded-full bg-[var(--color-surface)]',
        className
      )}
      value={clampedValue}
      {...props}
    >
      <ProgressPrimitive.Indicator
        className="h-full w-full flex-1 bg-[var(--color-primary-600)] transition-all duration-300 ease-out"
        style={{ transform: `translateX(-${100 - indicatorValue}%)` }}
      />
    </ProgressPrimitive.Root>
  );
});
Progress.displayName = ProgressPrimitive.Root.displayName;

export { Progress };
