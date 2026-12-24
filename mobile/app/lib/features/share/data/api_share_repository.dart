import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/api/backend_api.dart';
import '../../../core/models/models.dart';
import '../../../core/models/wire_enums.dart';
import '../../../core/repositories/repositories.dart';
import '../../../core/storage/guided_preview.dart';

/// User-facing failure when publishing a tour (minting its share link) fails.
/// The server's message (from the error envelope) is shown; raw Dio/network
/// text never is.
class SharePublishException implements Exception {
  SharePublishException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}

/// Share links via the backend: publishing a tour mints a short_code served
/// at {API_ROOT}/v/{code} (an OG page that redirects to the web viewer).
class ApiShareRepository implements ShareRepository {
  ApiShareRepository(
    this._api, {
    required this._saveAsset,
    this._getRooms,
    this._verifyShare,
  });

  final BackendApi _api;
  final Future<void> Function(ScanAsset)? _verifyShare;
  final Future<void> Function(ScanAsset asset) _saveAsset;
  final Future<List<Room>> Function(String id)? _getRooms;

  @override
  Future<ShareLink> createLink(ScanAsset asset) async {
    final tourId = asset.remoteTourId;
    if (asset.type != AssetType.pano360 ||
        tourId == null ||
        asset.hasPrivatePreview) {
      throw StateError('Asset is not uploaded yet');
    }
    final verify = _verifyShare;
    if (verify != null) {
      await verify(asset);
    } else {
      final rooms = await _getRooms?.call(asset.id);
      if (rooms != null && containsGuidedRoom(rooms)) {
        throw StateError('A guided room awaits privacy processing');
      }
    }
    var code = asset.shareCode;
    if (code == null || code.trim().isEmpty) {
      try {
        final tour = await forApiOwner(
          asset.ownerId,
          () => _api.publishTour(tourId),
        );
        if (tour.id != tourId ||
            tour.restricted ||
            tour.status != TourStatus.published ||
            !const {
              TourVisibility.public,
              TourVisibility.unlisted,
            }.contains(tour.visibility)) {
          throw StateError('Tour unavailable');
        }
        code = tour.shortCode;
      } catch (e) {
        throw SharePublishException(
          e is ApiException && !e.isNetwork
              ? 'Could not publish the tour: ${e.userMessage}'
              : 'Could not publish the tour. Check your connection and try '
                    'again.',
          e,
        );
      }
      // Publish always mints a short code. Without one there is no link to
      // give: an error, not an empty link.
      if (code == null || code.trim().isEmpty) {
        throw SharePublishException(
          'The server published the tour but sent no share link. Try again.',
        );
      }
      await _saveAsset(asset.copyWith(shareCode: code));
    }
    return ShareLink(code: code, assetId: asset.id, createdAt: DateTime.now());
  }

  @override
  Future<ViewAnalytics> getAnalytics(String tourId) async {
    final data = await _api.getAnalytics(tourId);
    return ViewAnalytics(
      tourId: tourId,
      views: data.totalViews,
      totalSeconds: data.sessionDurations
          .fold<double>(0, (a, b) => a + b)
          .round(),
      hotspotClicks: data.hotspotClicks.values.fold<int>(0, (a, b) => a + b),
    );
  }
}
