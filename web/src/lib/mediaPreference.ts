/** Safari before 14 supports the older MediaQueryList listener API only. */
export function watchMedia(query: MediaQueryList, update: () => void) {
  if (typeof query.addEventListener === 'function') {
    query.addEventListener('change', update);
    return () => query.removeEventListener('change', update);
  }
  query.addListener?.(update);
  return () => query.removeListener?.(update);
}
