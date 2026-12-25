export interface PlanPoint {
  x: number;
  z: number;
}
export function normalizeDeg(deg: number): number {
  return ((deg % 360) + 360) % 360;
}
export function northPlanBearing(tourHeadingDeg: number | null | undefined): number | null {
  return tourHeadingDeg == null ? null : normalizeDeg(-tourHeadingDeg);
}
export function planToSvg(p: PlanPoint): { x: number; y: number } {
  return { x: p.x, y: -p.z };
}
export function planViewBox(points: PlanPoint[], paddingM = 1, minSizeM = 6): string {
  const corners = points.length ? points.map(planToSvg) : [{ x: 0, y: 0 }];
  function bounds(axis: 'x' | 'y') {
    let min = Infinity,
      max = -Infinity;
    for (const c of corners) {
      min = Math.min(min, c[axis]);
      max = Math.max(max, c[axis]);
    }
    const size = Math.max(minSizeM, max - min + 2 * paddingM);
    return { start: (min + max - size) / 2, size };
  }
  const x = bounds('x'),
    y = bounds('y');
  return [x.start, y.start, x.size, y.size].join(' ');
}
