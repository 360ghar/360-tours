import { useState } from 'react';
import { confirm } from '@/stores';
import {
  Dialog,
  DialogContent,
  DialogHeader,
  DialogTitle,
  DialogDescription,
  Button,
} from '@/components/ui';
import { PanoUploadList } from './PanoUploadList';
interface BulkUploaderProps {
  tourId: string;
  open: boolean;
  onOpenChange: (open: boolean) => void;
}
export function BulkUploader({ tourId, open, onOpenChange }: BulkUploaderProps) {
  const [busy, setBusy] = useState(false);
  async function close() {
    if (
      busy &&
      !(await confirm({
        title: 'Upload in progress',
        message: 'Close the uploader while files are still uploading?',
        confirmLabel: 'Close uploader',
        cancelLabel: 'Keep open',
        destructive: true,
      }))
    )
      return;
    setBusy(false);
    onOpenChange(false);
  }
  return (
    <Dialog
      open={open}
      onOpenChange={next => {
        if (!next) void close();
      }}
    >
      <DialogContent className="max-h-[90dvh] overflow-y-auto">
        <DialogHeader>
          <DialogTitle>Upload 360° photos</DialogTitle>
          <DialogDescription>
            Each photo adds one room. Closing stops unfinished transfers. Select the same files
            again to resume.
          </DialogDescription>
        </DialogHeader>
        <PanoUploadList onBusy={setBusy} key={tourId} tourId={tourId} />
        <Button variant="outline" onClick={() => void close()}>
          Close uploader
        </Button>
      </DialogContent>
    </Dialog>
  );
}
