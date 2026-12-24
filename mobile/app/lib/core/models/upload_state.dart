import 'models.dart';
import 'wire_object.dart';

/// A read-only projection of owner queue rows. Never send server details,
/// private object keys, picked filenames or storage credentials to widgets.
enum CloudStage {
  private,
  preparing,
  uploading,
  stitching,
  finishing,
  waiting,
  failed,
  ready,
}

class CloudState {
  const CloudState._(
    this.stage,
    this.code,
    this.sent,
    this.total,
    this.retryPaid,
    this.retryImage,
    this.canRetry,
  );
  final CloudStage stage;
  final String? code;
  final int sent, total;
  final bool retryPaid, retryImage, canRetry;

  factory CloudState.fromJob(ScanAsset asset, WireObject? record) {
    final job = _owned(asset, record, 'asset');
    final step = job['step'];
    final frames = _items(job['csFrames']);
    final sent = frames.where((f) => f['registered'] == true).length;
    final image =
        job['csNextJobId'] != null || job['lastStep'] == 'csRetryImage';
    final code = _string(job['csErrorCode']);
    final stage = switch (step) {
      'waiting-auth' => CloudStage.waiting,
      'failed' when asset.cloudStitchFailed => CloudStage.failed,
      'done'
          when asset.canViewTour &&
              _string(job['csKey']) != null &&
              _string(asset.remoteSceneId) != null &&
              _string(asset.panoramaUrl) != null &&
              job['sceneId'] == asset.remoteSceneId &&
              job['webUrl'] == asset.panoramaUrl =>
        CloudStage.ready,
      'csCreate' => CloudStage.preparing,
      'csFrames' => CloudStage.uploading,
      'csFollow' when !image => CloudStage.stitching,
      'csComplete' ||
      'csFollow' ||
      'csRetryImage' ||
      'csVerify' ||
      'csPublish' => CloudStage.finishing,
      _ => CloudStage.private,
    };
    final blocked = const {
      'SCENE_IMAGE_REPLACED',
      'VISIBILITY_CHANGED',
      'LOG_UNREADABLE',
      'FILE_CHANGED',
    }.contains(code);
    return CloudState._(
      stage,
      code,
      sent,
      frames.length,
      !image && job['lastStep'] == 'csFollow',
      image && const {'csRetryImage', 'csFollow'}.contains(job['lastStep']),
      !blocked && _string(job['csKey']) != null && stage == CloudStage.failed,
    );
  }
}

enum GalleryStage {
  uploading,
  checking,
  assembling,
  publishing,
  waiting,
  stopped,
  stopping,
  failed,
  ready,
}

typedef PhotoFailure = ({int index, String code});

class GalleryState {
  const GalleryState._(
    this.stage,
    this.sent,
    this.total,
    this.ready,
    this.rejections,
    this.assemblyError,
    this.code,
    this.canRetry,
    this.retryCancellation,
  );
  final GalleryStage stage;
  final int sent, total, ready;
  final List<PhotoFailure> rejections;
  final String? assemblyError, code;
  final bool canRetry, retryCancellation;

  factory GalleryState.fromJob(ScanAsset asset, WireObject? row) {
    final job = _owned(asset, row, 'intake');
    final items = _items(job['items']);
    final code = _string(job['errorCode']);
    final stage = switch (job['step']) {
      'waiting-auth' => GalleryStage.waiting,
      'inCancel' => GalleryStage.stopping,
      'failed' when job['cancelRequested'] == true && code == 'CANCELLED' =>
        GalleryStage.stopped,
      'failed' => GalleryStage.failed,
      'inDerive' || 'inFollow' || 'inVerify' => GalleryStage.checking,
      'inAssemble' || 'inAssembleFollow' => GalleryStage.assembling,
      'publish' => GalleryStage.publishing,
      'createTour' ||
      'inUpload' when items.isNotEmpty => GalleryStage.uploading,
      _ when asset.published => GalleryStage.ready,
      _ => GalleryStage.failed,
    };
    return GalleryState._(
      stage,
      items.where((i) => i['uploaded'] == true).length,
      items.length,
      items.where((i) => i['status'] == 'ready').length,
      [
        for (final item in items)
          if (item case {
            'index': final int index,
            'errorCode': final String code,
          })
            (index: index, code: code),
      ],
      _string(job['assembleErrorCode']),
      code,
      stage == GalleryStage.failed &&
          job['step'] == 'failed' &&
          items.isNotEmpty &&
          (job['cancelRequested'] == true ||
              !const {
                'NO_READY_SCENES',
                'SCENE_IMAGE_REPLACED',
                'VISIBILITY_CHANGED',
                'FILE_CHANGED',
              }.contains(code)),
      stage == GalleryStage.failed && job['cancelRequested'] == true,
    );
  }
}

Iterable<WireObject> _items(Object? value) =>
    value is List ? value.whereType<WireObject>() : const <WireObject>[];

String? _string(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

WireObject _owned(ScanAsset asset, WireObject? job, String kind) =>
    job != null &&
        job['kind'] == kind &&
        job['ownerId'] == asset.ownerId &&
        job['assetId'] == asset.id
    ? job
    : const {};
