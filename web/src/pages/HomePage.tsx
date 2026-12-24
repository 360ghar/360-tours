import {
  HeroSection,
  FeaturedTours,
  HowItWorks,
  FeaturesGrid,
  PricingSection,
} from '@/components/landing';
import {
  MetaTags,
  OrganizationStructuredData,
  WebApplicationStructuredData,
} from '@/components/common/MetaTags';
import { ORGANIZATION, SITE_ORIGIN, WEB_APPLICATION_ID } from '@/content/bestPages';

export function HomePage() {
  return (
    <>
      <MetaTags
        title="Create and explore virtual property tours"
        description="Explore homes in 360° on your phone or computer. Create virtual property tours from panoramas, walkthrough videos and floor plans, then share a link."
        keywords={['360 virtual tours', 'virtual property tours', 'real estate virtual tours']}
        url={`${SITE_ORIGIN}/`}
      />
      <OrganizationStructuredData
        id={ORGANIZATION.id}
        name={ORGANIZATION.name}
        url={ORGANIZATION.url}
        logo={ORGANIZATION.logo}
        sameAs={[...ORGANIZATION.sameAs]}
      />
      <WebApplicationStructuredData id={WEB_APPLICATION_ID} publisherId={ORGANIZATION.id} />
      <HeroSection />
      <div className="home-content mx-auto max-w-[1440px] px-4 sm:px-8 lg:px-12">
        <FeaturedTours />
        <HowItWorks />
        <FeaturesGrid />
        <PricingSection />
        <nav
          className="flex flex-wrap gap-6 py-8 [&_a]:underline [&_a]:py-3"
          aria-label="Resources"
        >
          <a href="/guides">Virtual tour guides</a>
          <a href="/360-photo-viewer">Preview a panorama</a>
          <a href="/developer-guides">Developer guides</a>
        </nav>
      </div>
    </>
  );
}
