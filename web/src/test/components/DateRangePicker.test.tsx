import { fireEvent, render, screen } from '@testing-library/react';
import { expect, it } from 'vitest';
import { DateRangePicker } from '@/components/ui';

it('gives the project styles to the days of the range and to the month buttons', () => {
  render(<DateRangePicker value={{ from: new Date(2026, 4, 11), to: new Date(2026, 4, 13) }} />);
  fireEvent.click(screen.getByRole('button', { name: /May 11/ }));

  const day = (label: RegExp) => screen.getByRole('button', { name: label }).parentElement;
  expect(day(/May 11th/)).toHaveClass('bg-[var(--color-primary-500)]', 'text-white');
  expect(day(/May 12th/)).toHaveClass('bg-[var(--color-primary-100)]');
  expect(day(/May 13th/)).toHaveClass('bg-[var(--color-primary-500)]', 'text-white');
  expect(screen.getByRole('button', { name: /previous month/i })).toHaveClass(
    'border-[var(--color-border)]'
  );
});
