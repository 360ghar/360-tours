import type { SceneFromUpload } from '@/types';

type Source = SceneFromUpload['provenance'];
const labels: Record<Source, string> = {
  camera_360: '360° camera',
  phone_stitch: 'Stitched phone photos',
  video_keyframe: 'Video frame',
  rendered_from_plan: 'Rendered from a plan',
  ai_edited: 'AI-edited photo',
  ai_generated: 'AI-generated panorama (including seed images)',
};

export function PanoramaSource({
  value, onChange, disabled,
}: { value: Source; onChange: (source: Source) => void; disabled: boolean }) {
  return (
    <label className="grid gap-1 text-sm">
      Panorama source
      <select className="min-w-0 rounded-lg border p-2" value={value} disabled={disabled}
        onChange={event => onChange(event.target.value as Source)}>
        {Object.entries(labels).map(([source, label]) => (
          <option key={source} value={source}>{label}</option>
        ))}
      </select>
      <span>Upload photos from different sources in separate batches.</span>
    </label>
  );
}
