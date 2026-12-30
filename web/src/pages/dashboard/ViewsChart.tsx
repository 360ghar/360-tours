import { parseServerTimestamp } from '@/utils/format';
import {
  LineChart,
  Line,
  XAxis,
  YAxis,
  CartesianGrid,
  Tooltip,
  ResponsiveContainer,
} from 'recharts';

/** `recent_views[].timestamp` is the UTC start of a 5-minute bucket; show it in local time. */
function formatBucketTime(value: string): string {
  return parseServerTimestamp(value).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}

export function ViewsChart({ data }: { data: { timestamp: string; views: number }[] }) {
  return (
    <ResponsiveContainer width="100%" height="100%">
      <LineChart data={data}>
        <CartesianGrid strokeDasharray="3 3" stroke="var(--color-border)" />
        <XAxis
          dataKey="timestamp"
          tickFormatter={formatBucketTime}
          stroke="var(--color-text-muted)"
          fontSize={12}
          tickLine={false}
          axisLine={false}
        />
        <YAxis stroke="var(--color-text-muted)" fontSize={12} tickLine={false} axisLine={false} />
        <Tooltip
          contentStyle={{
            backgroundColor: 'var(--color-surface-elevated)',
            border: '1px solid var(--color-border)',
            borderRadius: '8px',
          }}
          labelFormatter={value => formatBucketTime(String(value))}
        />
        <Line
          type="monotone"
          dataKey="views"
          stroke="var(--color-primary-600)"
          strokeWidth={2}
          dot={{ fill: 'var(--color-primary-600)', strokeWidth: 0, r: 4 }}
          activeDot={{ r: 6, fill: 'var(--color-primary-600)' }}
        />
      </LineChart>
    </ResponsiveContainer>
  );
}
