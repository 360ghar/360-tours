import { useEffect, useId, useState } from 'react';
import { Button, Input } from '@/components/ui';
import { traceMetres, type Point } from '@/lib/buildingDraft';

const rasterTypes = ['image/jpeg', 'image/png', 'image/webp'];

export function SiteTrace({ onEdit }: { onEdit: () => void }) {
  const [selection, setSelection] = useState<{ file?: File; revision: number }>({ revision: 0 });
  function choose(file?: File) {
    onEdit();
    setSelection(old => ({ file, revision: old.revision + 1 }));
  }
  const { file, revision } = selection;
  const invalid =
    file && (!rasterTypes.includes(file.type) || !file.size || file.size > 16 * 1024 ** 2);
  return (
    <div className="grid gap-3">
      <p>Draw on a blank grid or trace a north-up site plan. The image stays on this device.</p>
      <Input
        key={'picker-' + revision}
        label="Local site plan (optional)"
        helperText="JPEG, PNG or WebP, up to 16 MiB"
        type="file"
        accept={rasterTypes.join(',')}
        onChange={e => {
          const next = e.target.files?.[0];
          if (next) choose(next);
        }}
      />
      {file && (
        <Button type="button" variant="outline" onClick={() => choose()}>
          Use blank grid
        </Button>
      )}
      {invalid ? (
        <p role="alert">Choose a JPEG, PNG or WebP up to 16 MiB.</p>
      ) : (
        <TraceCanvas key={revision} file={file} onEdit={onEdit} />
      )}
    </div>
  );
}

function TraceCanvas({ file, onEdit }: { file?: File; onEdit: () => void }) {
  const grid = useId();
  const [raster, setRaster] = useState<{ url: string; width: number; height: number }>();
  const [failed, setFailed] = useState(false);
  const [widthM, setWidthM] = useState('');
  const [points, setPoints] = useState<Point[]>([]);
  const [cursor, setCursor] = useState<Point>();

  useEffect(() => {
    if (!file) return;
    const image = new Image();
    const reader = new FileReader();
    let url: string | undefined;
    const fail = () => setFailed(true);
    reader.onerror = fail;
    reader.onload = () => {
      // Reject mislabeled files before passing the blob to the image decoder.
      const bytes = String.fromCharCode(...new Uint8Array(reader.result as ArrayBuffer));
      const raster =
        file.type === 'image/png'
          ? bytes.startsWith('\x89PNG\r\n\x1a\n')
          : file.type === 'image/jpeg'
            ? bytes.startsWith('\xff\xd8\xff')
            : bytes.startsWith('RIFF') && bytes.slice(8, 12) === 'WEBP';
      if (!raster) return fail();
      image.onerror = fail;
      image.onload = () => {
        const { naturalWidth: width, naturalHeight: height } = image;
        if (!url || !width || !height || width * height > 40_000_000) return fail();
        setRaster({ url, width, height });
      };
      try {
        url = URL.createObjectURL(file);
        image.src = url;
      } catch {
        fail();
      }
    };
    reader.readAsArrayBuffer(file.slice(0, 12));
    return () => {
      reader.abort();
      image.onload = image.onerror = null;
      if (url) URL.revokeObjectURL(url);
    };
  }, [file]);

  if (failed)
    return (
      <p role="alert">The site plan could not be read. Use a raster image up to 40 megapixels.</p>
    );
  if (file && !raster) return <p role="status">Reading site plan on this device…</p>;

  const { width, height } = raster ?? { width: 900, height: 600 };
  const [anchor, ...corners] = points;
  const radius = Math.max(width, height) / 105;
  const outline = traceMetres(points, width, Number(widthM));
  function edit(next: Point[]) {
    onEdit();
    setPoints(next);
  }
  return (
    <>
      <Input
        label="Full width in metres"
        name="traceWidth"
        type="number"
        step="any"
        min="0.001"
        required
        value={widthM}
        onChange={e => setWidthM(e.target.value)}
        helperText="Enter the real distance across the entire image or grid, from left to right."
      />
      <p aria-live="polite">
        {!anchor
          ? 'Place the pin where your latitude and longitude fall.'
          : 'Add each corner in order. The last corner connects to the first.'}{' '}
        North is up. {corners.length} of 150 corners.
      </p>
      <p>Move with the arrow keys and press Enter to place a point, or tap the drawing.</p>
      <svg
        role="img"
        tabIndex={0}
        onBlur={() => setCursor(undefined)}
        onKeyDown={event => {
          if (event.currentTarget.closest('fieldset:disabled')) return;
          const [x, z] = cursor ?? [width / 2, height / 2];
          const step = width / (event.shiftKey ? 500 : 100);
          switch (event.key) {
            case 'ArrowLeft':
              setCursor([Math.max(0, x - step), z]);
              break;
            case 'ArrowRight':
              setCursor([Math.min(width, x + step), z]);
              break;
            case 'ArrowUp':
              setCursor([x, Math.max(0, z - step)]);
              break;
            case 'ArrowDown':
              setCursor([x, Math.min(height, z + step)]);
              break;
            case 'Enter':
            case ' ':
              if (corners.length < 150) edit([...points, [x, z]]);
              break;
            default:
              return;
          }
          event.preventDefault();
        }}
        aria-label="North-up building drawing"
        viewBox={['0 0', width, height].join(' ')}
        className="block w-full touch-manipulation cursor-crosshair rounded-lg bg-slate-100"
        style={{ aspectRatio: width / height, maxWidth: (width / height) * 56 + 'vh' }}
        onClick={e => {
          if (corners.length >= 150 || e.currentTarget.closest('fieldset:disabled')) return;
          const box = e.currentTarget.getBoundingClientRect();
          if (!box.width || !box.height) return;
          const x = (e.clientX - box.left) / box.width,
            y = (e.clientY - box.top) / box.height;
          if (x >= 0 && x <= 1 && y >= 0 && y <= 1) {
            setCursor(undefined);
            edit([...points, [x * width, y * height]]);
          }
        }}
      >
        <defs>
          <pattern id={grid} width={width / 20} height={width / 20} patternUnits="userSpaceOnUse">
            <path
              d={['M0', width / 20, 'V0H', width / 20].join(' ')}
              fill="none"
              stroke="#94a3b8"
              strokeWidth={width / 700}
            />
          </pattern>
        </defs>
        {raster ? (
          <image href={raster.url} width={width} height={height} />
        ) : (
          <rect width={width} height={height} fill={'url(#' + grid + ')'} />
        )}
        <polygon
          points={corners.map(p => p.join(',')).join(' ')}
          fill="#fb923c"
          fillOpacity=".35"
          stroke="#9a3412"
          strokeWidth={radius / 2}
        />
        {corners.map(([x, y], i) => (
          <circle
            key={i}
            cx={x}
            cy={y}
            r={radius}
            stroke="white"
            strokeWidth={radius / 4}
            fill="#c2410c"
          />
        ))}
        {anchor && (
          <circle
            cx={anchor[0]}
            cy={anchor[1]}
            r={radius * 1.3}
            fill="#1d4ed8"
            stroke="white"
            strokeWidth={radius / 3}
          />
        )}
        {cursor && (
          <circle
            cx={cursor[0]}
            cy={cursor[1]}
            r={radius * 2}
            fill="none"
            stroke="#172554"
            strokeWidth={radius / 3}
          />
        )}
      </svg>
      <div className="flex flex-wrap gap-2">
        <Button
          type="button"
          variant="outline"
          disabled={!points.length}
          onClick={() => edit(points.slice(0, -1))}
        >
          Undo last point
        </Button>
        <Button type="button" variant="outline" disabled={!points.length} onClick={() => edit([])}>
          Redraw
        </Button>
      </div>
      <input type="hidden" name="footprint" value={outline.map(p => p.join(',')).join('\n')} />
    </>
  );
}
