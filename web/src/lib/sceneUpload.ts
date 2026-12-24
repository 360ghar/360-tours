import { PANO_CONTENT_TYPES } from './panoIntake';

export const SCENE_UPLOAD_ACCEPT_ATTRIBUTE = [
  ...new Set(Object.values(PANO_CONTENT_TYPES)),
  ...Object.keys(PANO_CONTENT_TYPES),
  '.insp',
  '.insv',
].join(',');
