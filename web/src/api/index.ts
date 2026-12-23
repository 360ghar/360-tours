export { apiClient, onAuthExpired } from './client';
export { authApi, checkIdentifierStatusSafe } from './auth';
export type {
  IdentifierStatus,
  IdentifierStatusResult,
  IdentifierChannel,
  IdentifierNextStep,
} from './auth';
export { tourUploadsApi } from './tourUploads';
export { toursApi } from './tours';
export type { TourLikeCount, TourListParams } from './tours';
export { usersApi } from './users';
export { propertiesApi } from './properties';
export { uploadApi } from './upload';
export type { UploadOptions, MediaListParams, BatchDeleteResponse } from './upload';
export { aiApi, assembleTour, getOpenTourJobs } from './ai';
export { customDomainsApi } from './customDomains';
export type {
  CustomDomainResponse,
  CustomDomainVerificationResponse,
  CustomDomainVerificationStatus,
  CustomDomainSslStatus,
} from './customDomains';
export type {
  AIJobResponse,
  AIJobResult,
  AIJobStatusResponse,
  DescriptionOptions,
  TourGenerationOptions,
  TourGenerationResponse,
  CaptureMetricsEntry,
  SpatialGenerationResult,
} from './ai';
export {
  readDescriptions,
  readHotspotSuggestions,
  readSceneAnalysis,
  readSpatialLinkSummary,
  readTourGenerationResult,
} from './aiResults';
export type {
  GeneratedTourSummary,
  HotspotSuggestion,
  SceneAnalysisResult,
  SpatialLinkSummary,
} from './aiResults';
export { fetchAllPages, MAX_PAGE_LIMIT } from './pagination';
export { parseApiError, describeFieldErrors } from './errors';
