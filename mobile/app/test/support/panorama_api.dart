import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/wire_enums.dart';

import 'gallery_api.dart';

class PanoramaApi extends GalleryApi {
  bool cancelled = false;
  @override
  Future<AiJobSnapshotDto> getAiJob(String jobId) async {
    if (cancelled) {
      return AiJobSnapshotDto(
        job: task(jobId.substring(4), status: AIJobStatus.cancelled),
      );
    }
    return super.getAiJob(jobId);
  }

  @override
  Future<TourDto> createTour({
    required String title,
    String? description,
    int? propertyId,
    String? idempotencyKey,
  }) async {
    await super.createTour(
      title: title,
      propertyId: propertyId,
      idempotencyKey: idempotencyKey,
    );
    return tour();
  }

  @override
  Future<TourDto> setUnlisted(String id) async => tour();

  @override
  Future<AiJobSnapshotDto> preprocessScene(String sceneId) async {
    calls.add('preprocess:$sceneId');
    return AiJobSnapshotDto(
      job: task(remote.keys.singleWhere((k) => remote[k] == sceneId)),
    );
  }
}
