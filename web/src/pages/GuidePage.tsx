import { useEffect, useMemo, useState } from 'react';
import { MetaTags, StructuredData } from '@/components/common/MetaTags';
import { RoomPanorama } from '@/components/features/RoomPanorama';
import { SITE_ORIGIN } from '@/content/bestPages';
import { useNavigate } from 'react-router-dom';
import { guides, guideSchema, type Guide } from '@/content/library';
import { guideParts } from '@/content/libraryMarkup';
import { MAX_UPLOAD_SIZE_BYTES, MAX_UPLOAD_SIZE_MB } from '@/constants';

function Preview({ local }: { local: boolean }) {
  const [panorama, setPanorama] = useState<string>();
  const [error, setError] = useState('');
  useEffect(() => {
    return () => {
      if (panorama) URL.revokeObjectURL(panorama);
    };
  }, [panorama]);
  return (
    <>
      <div
        className="aspect-[16/10] rounded-2xl overflow-hidden bg-black text-white"
        data-testid="guide-preview"
        style={
          panorama
            ? { backgroundImage: 'url("' + panorama + '")', backgroundSize: 'cover' }
            : undefined
        }
      >
        <RoomPanorama key={panorama} src={panorama ?? '/demo/living-room-panorama.webp'} />
      </div>
      {local && (
        <label className="mt-4 block">
          Preview a panorama on this device
          <input
            type="file"
            accept="image/jpeg,image/png,image/webp"
            className="mt-3 block max-w-full"
            onChange={event => {
              const image = event.target.files?.[0];
              if (!image) return;
              if (
                !['image/jpeg', 'image/png', 'image/webp'].includes(image.type) ||
                image.size > MAX_UPLOAD_SIZE_BYTES
              ) {
                setError('Choose a JPEG, PNG or WebP up to ' + MAX_UPLOAD_SIZE_MB + ' MB.');
                return;
              }
              setError('');
              setPanorama(URL.createObjectURL(image));
            }}
          />
        </label>
      )}
      {error && <p role="alert">{error}</p>}
    </>
  );
}

export function GuideRoute({ slug }: { slug: string }) {
  return <GuidePage page={guides.find(page => page.slug === slug)!} />;
}

export function GuidePage({ page }: { page: Guide }) {
  const { header, details, example } = useMemo(() => guideParts(page), [page]);
  const schema = guideSchema(page);
  const navigate = useNavigate();
  function follow(event: React.MouseEvent) {
    if (event.button || event.ctrlKey || event.metaKey || event.altKey || event.shiftKey) return;
    const anchor = (event.target as Element).closest('a');
    if (!anchor || anchor.origin !== location.origin || anchor.target) return;
    event.preventDefault();
    navigate(anchor.pathname + anchor.search + anchor.hash);
  }
  return (
    <>
      <MetaTags title={page.title} url={SITE_ORIGIN + '/' + page.slug} description={page.answer} />
      <StructuredData {...schema} />
      <article
        onClick={follow}
        className="mx-auto w-full max-w-[940px] px-6 py-24 space-y-9 text-[var(--landing-text-hero)]"
      >
        <div className="space-y-9" dangerouslySetInnerHTML={{ __html: header }} />
        {example && <Preview local={page.slug === '360-photo-viewer'} />}
        <div className="space-y-9" dangerouslySetInnerHTML={{ __html: details }} />
      </article>
    </>
  );
}
