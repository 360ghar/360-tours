import { useEffect, useState } from 'react';
import { isImmersiveVrSupported } from '@/utils/webxr';

/**
 * False first; then the result of isImmersiveVrSupported().
 * Ignores a result that comes after unmount.
 */
export function useImmersiveVrSupport(): boolean {
  const [supported, setSupported] = useState(false);

  useEffect(() => {
    let cancelled = false;
    void isImmersiveVrSupported().then(result => {
      if (!cancelled) setSupported(result);
    });
    return () => {
      cancelled = true;
    };
  }, []);

  return supported;
}
