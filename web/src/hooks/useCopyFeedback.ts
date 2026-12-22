import { useCallback, useEffect, useState } from 'react';
import { copyToClipboard } from '@/utils/copyToClipboard';

export function useCopyFeedback() {
  const [copies, setCopies] = useState(0);

  useEffect(() => {
    if (!copies) return;
    const timer = setTimeout(() => setCopies(0), 2000);
    return () => clearTimeout(timer);
  }, [copies]);

  const copy = useCallback(async (text: string) => {
    const success = await copyToClipboard(text);
    // A second success should restart the feedback window.
    if (success) setCopies(count => count + 1);
    return success;
  }, []);

  return { copy, copied: copies > 0 };
}
