// Plain data shared with the Node prerenderer. Keep client-only imports out.
import { BEST_PAGES, SITE_ORIGIN, type JsonLdBlock } from './bestPages.ts';

export const HOME = {
  title: 'Create and explore virtual property tours',
  headline: 'Create virtual tours from 360° photos, videos or floor plans',
  description:
    'Explore homes in 360° on your phone or computer. Create virtual property tours from panoramas, walkthrough videos and floor plans, then share a link.',
};

type Section = [heading: string, body: string];
export interface Guide {
  slug: string;
  group: 'Product' | 'Tutorials' | 'Industries' | 'Integrations';
  title: string;
  answer: string;
  sections: Section[];
  next: string;
}

export const guides: Guide[] = [
  {
    slug: 'guides',
    group: 'Product',
    title: 'Virtual tour guides and tutorials',
    answer:
      'Start with a single panorama, then join several viewpoints into a walkthrough. Choose a guide for capture, editing, publishing or embedding.',
    sections: [
      [
        'What do I need?',
        'You can try the living room example without a camera. For your own project, bring a stitched 360° photo for each viewpoint and a list of the connections between them.',
      ],
      [
        'A first practice project',
        'Choose two adjoining rooms. Shoot from both sides of the doorway, name each scene, connect them in both directions and open the shared link on a phone.',
      ],
    ],
    next: 'virtual-tour-creator',
  },
  {
    slug: 'features',
    group: 'Product',
    title: '360 Tours features',
    answer:
      'Build a browser-based walkthrough from individual panoramas. The editor connects scenes, and the viewer lets visitors look around and choose where to go.',
    sections: [
      [
        'How does a scene become a tour?',
        'Each scene is a viewpoint. A navigation hotspot moves visitors to another viewpoint. An information hotspot can explain a detail without moving the visitor. Use a floor plan when several doors look similar.',
      ],
      [
        'Sharing and presentation',
        'Choose a starting scene, review the opening direction and check branding. Share a link in a message, download a QR code for print or copy the embed for your website.',
      ],
      [
        'After publication',
        'Check tour activity in the dashboard. If visitors miss a room, review the entry scene on a phone and move its navigation marker into view.',
      ],
    ],
    next: 'examples',
  },
  {
    slug: 'pricing',
    group: 'Product',
    title: '360 Tours pricing and account access',
    answer:
      'Public viewing is free. Some creation steps require credits and your consent. Sign in to create and manage tours. Visitors can open a published public tour without an editor account.',
    sections: [
      [
        'What is included?',
        'The web workflow includes uploading panoramas, editing scene connections, publishing and sharing links, embeds and QR codes. Check which AI tools are enabled in your editor.',
      ],
      [
        'What do I supply?',
        'Bring your own images and permission to publish them. Camera equipment, photography services and hosting your own website are separate costs. File type and size limits apply when uploading.',
      ],
    ],
    next: 'panorama-formats',
  },
  {
    slug: 'about',
    group: 'Product',
    title: 'About 360 Tours by 360Ghar',
    answer:
      '360Ghar makes 360 Tours for people who want to show how a space fits together before a visit. Creators can publish a walkthrough and viewers choose their own path.',
    sections: [
      [
        'Who uses a tour?',
        'Photographers can hand a client a single link. Agents can add the walkthrough to a property page. A venue manager can show how guests move from the entrance to a meeting room.',
      ],
      [
        'What does a panorama show?',
        'A panorama records a view from one point. It cannot establish room dimensions, current availability or the condition of something outside the frame. Include those details separately.',
      ],
    ],
    next: 'features',
  },
  {
    slug: 'examples',
    group: 'Product',
    title: 'Interactive 360° tour examples',
    answer:
      'Explore a living room in the browser. This example uses one panoramic image from the 360 Tours demo, with no customer property or account required.',
    sections: [
      [
        'Living room walkthrough',
        'Drag horizontally to follow the walls around the room. Look up and down, then return to your starting view. This single scene illustrates rotation from a fixed position.',
      ],
      [
        'Plan a multi-room version',
        'Imagine entering from the hallway. Put the first view just inside the door. Add a second viewpoint in the next room, connect the doorway and include a return marker. Test whether both directions feel natural.',
      ],
    ],
    next: 'interactive-hotspots',
  },
  {
    slug: 'virtual-tour-creator',
    group: 'Tutorials',
    title: 'How to create a virtual tour from 360° photos',
    answer:
      'Create a tour, upload a stitched panorama for each location, connect the scenes with navigation hotspots and publish the finished walkthrough.',
    sections: [
      [
        '1. Prepare a sequence',
        'Start at the entrance and photograph each decision point. Name the files in walking order, for example 01-entry, 02-living and 03-kitchen. Remove private paperwork and check reflections before uploading.',
      ],
      [
        '2. Build the route',
        'Sign in and choose the new tour action. Enter a title and upload the scenes. Wait for uploads to finish, then choose the entry view. Aim each hotspot at the next doorway and add a way back.',
      ],
      [
        '3. Test and publish',
        'Preview from the first scene. Visit every destination and test the return trip. Review visibility before publishing. Open the copied viewer URL in a signed-out window to check what a visitor sees.',
      ],
      [
        'What if the image is distorted?',
        'Open the exported file outside the editor. Two circles indicate an unstitched camera export. Re-export as an equirectangular panorama and preview it before rebuilding the route.',
      ],
    ],
    next: 'interactive-hotspots',
  },
  {
    slug: '360-photo-viewer',
    group: 'Tutorials',
    title: '360° photo viewer',
    answer:
      'Preview a stitched panorama in your browser. Select a local JPEG, PNG or WebP file to replace the sample. This preview keeps the file on your device.',
    sections: [
      [
        'How do I inspect the photo?',
        'Rotate through a full turn and check door frames across the stitching seam. Look at the floor for tripod marks and the ceiling for gaps. On touchscreens use two fingers to move the view.',
      ],
      [
        'Why does the horizon bend?',
        'A full spherical panorama usually has a width twice its height. Cropping an ordinary photo to that ratio cannot add the missing view. Export a full sphere and level it in the camera software.',
      ],
    ],
    next: 'panorama-formats',
  },
  {
    slug: 'panorama-formats',
    group: 'Tutorials',
    title: '360 camera exports and panorama formats',
    answer:
      'Use a stitched equirectangular image with a 2:1 aspect ratio. For example, a 4096 × 2048 image covers the full sphere when exported correctly.',
    sections: [
      [
        'Which cameras work?',
        'Check the export options of your camera or stitching software. For a dual-lens camera, stitch both views before upload. For a rendered interior, choose a spherical camera and export the entire scene.',
      ],
      [
        'Which files can I upload?',
        'The panorama uploader accepts JPEG, PNG, WebP, HEIC and HEIF up to 200 MiB each. The local preview accepts JPEG, PNG and WebP with a separate size limit. Follow the limit displayed in your editor if it differs. Preserve the original and compress a copy for the web.',
      ],
      [
        'Check before a large upload',
        'Try one test scene. Inspect the seam, horizon and floor on both phone and desktop. If the preview is black, try a lower resolution export and check that your browser supports WebGL.',
      ],
    ],
    next: '360-photo-viewer',
  },
  {
    slug: 'interactive-hotspots',
    group: 'Tutorials',
    title: 'How to create interactive tour hotspots',
    answer:
      'A navigation hotspot takes visitors to another scene. An information hotspot opens context about an object or area in the current scene.',
    sections: [
      [
        'Connect the kitchen',
        'In the living room scene, face the kitchen door. Place a navigation marker on the doorway and select the kitchen as its destination. Name it “Kitchen”. Save, switch to the kitchen and add the return connection.',
      ],
      [
        'Add an information point',
        'Choose a feature the visitor can see, such as a worktop. Place the marker beside it and add a short explanation. Confirm any material or dimension with the owner first.',
      ],
      [
        'Fix a confusing transition',
        'Check the target scene and its initial direction. If the visitor appears to face a blank wall, adjust the opening view. Move overlapping markers apart and try both on a small screen.',
      ],
    ],
    next: 'embed-virtual-tour',
  },
  {
    slug: 'ai-virtual-tour-creator',
    group: 'Tutorials',
    title: 'AI-assisted virtual tour creation',
    answer:
      'Where AI analysis is enabled, use suggestions for scene labels, descriptions and hotspot placement. Review each suggestion against the actual route before publishing.',
    sections: [
      [
        'Give each scene a clear purpose',
        'Upload a distinct viewpoint per room. Start with one floor so two similar bedrooms are easy to distinguish. Name rooms by location, such as “Bedroom beside stairs”.',
      ],
      [
        'Review the draft',
        'Compare suggested names with the floor plan. A reflection can look like another doorway. Remove false connections, verify the return route and delete unsupported details about finishes or size.',
      ],
      [
        'When analysis is unavailable',
        'Continue in the editor with manual names and links. Save the route and preview it before adding extra media.',
      ],
    ],
    next: 'interactive-hotspots',
  },
  {
    slug: 'embed-virtual-tour',
    group: 'Integrations',
    title: 'How to embed a virtual tour on a website',
    answer:
      'Publish the tour, open Share and copy the iframe embed code. Paste it into an HTML block on the page where viewers should explore the space.',
    sections: [
      [
        'WordPress',
        'Add a Custom HTML block and paste the embed code. Preview the published page while signed out. If the editor strips the iframe, ask the site administrator about supported embed blocks or use a viewer link.',
      ],
      [
        'Make the frame accessible',
        'Add a descriptive title to the iframe, reserve its height and place an ordinary link beneath it. Include a short description of the space so readers can understand the page without interacting.',
      ],
      [
        'Troubleshooting',
        'If the link works but the frame is blank, verify that the editor retained the embed URL and that the site allows frames from tours.360ghar.com. Check fullscreen on a phone as well.',
      ],
    ],
    next: 'developer-guides',
  },
  {
    slug: 'developer-guides',
    group: 'Integrations',
    title: 'Developer guide to 360 Tours embeds',
    answer:
      'Use the /view/ URL for a standalone walkthrough and the /embed/ URL for an iframe. Both use the same tour identifier.',
    sections: [
      [
        'Integrate with a CMS',
        'Store the published tour ID alongside the listing. Use the code supplied by Share, including its sandbox and permissions. Give the frame a human-readable title and set its width to 100%.',
      ],
      [
        'Fallback and testing',
        'Add a link to the full viewer outside the frame. Test with keyboard navigation, a narrow screen, restrictive browser settings and a removed tour. Keep a useful listing description even if the viewer cannot load.',
      ],
    ],
    next: 'virtual-tour-qr-code',
  },
  {
    slug: 'virtual-tour-qr-code',
    group: 'Integrations',
    title: 'How to share a virtual tour by QR code',
    answer:
      'Open Share on a published tour and download the QR code. Choose SVG for scalable print artwork or PNG for a digital flyer.',
    sections: [
      [
        'Check the destination',
        'Scan with a phone signed out of the creator account. Check the tour title, opening scene and visibility. Anyone with a printed unlisted link can pass it on.',
      ],
      [
        'Print a proof',
        'Keep a clear light margin around the code, preserve its square proportions and include a readable link. Test the actual paper size from the intended scanning distance before printing a batch.',
      ],
    ],
    next: 'real-estate-virtual-tours',
  },
];

const industries = [
  [
    'real-estate-virtual-tours',
    'Real estate virtual tours',
    'Help a buyer understand the layout before scheduling a visit. Start at the front door and follow the route a visitor would take.',
    'Capture the entrance, living area, kitchen and each bedroom. Give similar rooms distinct names. Add a floor plan so a visitor can see which rooms connect.',
    'Check whether a buyer can find the balcony and return to the entrance. Put current asking terms on the property page so a price change does not require a new panorama.',
  ],
  [
    'virtual-tour-software-for-photographers',
    'Virtual tour software for photographers',
    'Turn a set of client panoramas into a walkthrough with a reviewable route and an embed for delivery.',
    'Create a shot list by floor. Lock the camera height, keep an overlap between adjacent viewpoints and review mirrors for equipment. Save original exports separately.',
    'Send a review link with a scene list. Ask the client to check room names, branding and release permissions. Deliver the final URL, iframe and QR file together.',
  ],
  [
    'hotel-virtual-tours',
    'Hotel virtual tours',
    'Show guests the difference between room categories and the route from reception to shared amenities.',
    'Capture a representative room for each category. Start at the doorway, then show the sleeping area, bathroom and view. Label the category and avoid identifying guests.',
    'Link each walkthrough from its matching room page. Mark sample views clearly and confirm step-free routes with the property team before describing them.',
  ],
  [
    'venue-virtual-tours',
    'Virtual tours for event venues',
    'Let organisers trace the guest journey from arrival through registration to seating and breakout rooms.',
    'Photograph the same hall in two layouts. Label the scenes “Dinner layout” and “Conference layout”. Add a marker beside the stage for the organiser’s equipment notes.',
    'Walk through the preview as a first-time attendee. Keep capacities, dates and booking details in editable text alongside the tour.',
  ],
  [
    'education-virtual-tours',
    'Virtual tours for schools and campuses',
    'Build a self-guided open day that connects the welcome area, teaching spaces and student facilities.',
    'Capture empty spaces with permission. Remove student work containing names. Give each building a clear entry view and add a text stop explaining what happens there.',
    'Ask someone unfamiliar with the campus to find the library. Provide an ordered text itinerary alongside the viewer for families who prefer to read.',
  ],
  [
    'architecture-virtual-tours',
    'Architecture and interior design tours',
    'Use panoramic renders to compare proposed finishes and sight lines from a consistent viewpoint.',
    'Export alternative designs at the same height and orientation. Label the material option and revision on each scene. Use an information marker to explain a design decision.',
    'Keep renders distinct from completed photographs. Pair the tour with a dimensioned drawing and ask reviewers to name the viewpoint when sending feedback.',
  ],
  [
    'virtual-gallery-tours',
    'Virtual gallery and portfolio tours',
    'Plan a visitor route through an exhibition and give each piece a readable label at its viewing position.',
    'Start with a wide view showing the relationship between pieces. Add a second viewpoint for the far wall. Place markers next to each work so the art stays visible.',
    'Confirm reproduction permissions and credits. Include a text catalogue with artist, title, medium and description, then test that visitors can return to the gallery entrance.',
  ],
] as const;

for (const [slug, title, answer, capture, review] of industries) {
  guides.push({
    slug,
    title,
    answer,
    group: 'Industries',
    sections: [
      ['What to capture', capture],
      ['Before you share', review],
    ],
    next: 'virtual-tour-creator',
  });
}
guides.push({
  slug: 'compare',
  group: 'Product',
  title: 'Compare virtual tour software and alternatives',
  answer:
    'To compare Matterport, Kuula, CloudPano, 3DVista and 360 Tours, start with the files you already have and the way your audience will view the result.',
  sections: [
    [
      'Capture and processing',
      'Test the same room with each workflow. Check whether you need a dedicated camera, an export from another tool or an upload of a stitched panorama. Verify any requirement for measured geometry separately.',
    ],
    [
      'Publishing and cost',
      'Compare the number of live tours, branding, mobile support, client handover and the cost of keeping a tour online for a year. The guides below name product sources and the dates checked. Confirm current pricing with each provider.',
    ],
  ],
  next: 'pricing',
});

export const catalogue = [
  ...guides.map(({ slug, title, group }) => ({ slug, title, group })),
  ...BEST_PAGES.map(({ slug, term }) => ({ slug, title: term, group: 'Comparisons' })),
];

export function guideSchema(page: Guide): JsonLdBlock {
  const items = [{ name: 'Home', item: SITE_ORIGIN + '/' }];
  if (page.slug !== 'guides') items.push({ name: 'Guides', item: SITE_ORIGIN + '/guides' });
  items.push({ name: page.title, item: SITE_ORIGIN + '/' + page.slug });
  return {
    type: 'BreadcrumbList',
    data: {
      itemListElement: items.map((entry, i) => ({
        '@type': 'ListItem',
        position: i + 1,
        ...entry,
      })),
    },
  };
}
