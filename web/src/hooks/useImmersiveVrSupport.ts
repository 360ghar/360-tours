import { useEffect, useState } from 'react';
import { isImmersiveVrSupported, onXrDeviceChange } from '@/utils/webxr';

/**
 * False first; then the result of isImmersiveVrSupported().
 * Checks again on each navigator.xr `devicechange` event, so the value follows
 * a headset that connects or disconnects after page load.
 * Only the latest check sets the value. Ignores a result that comes after unmount.
 */
export function useImmersiveVrSupport(): boolean {
  const [supported, setSupported] = useState(false);

  useEffect(() => {
    let active = true;
    let latestCheck = 0;

    const check = () => {
      latestCheck += 1;
      const checkId = latestCheck;
      void isImmersiveVrSupported().then(result => {
        if (active && checkId === latestCheck) setSupported(result);
      });
    };

    check();
    const stopListening = onXrDeviceChange(check);
    return () => {
      active = false;
      stopListening();
    };
  }, []);

  return supported;
}
