import 'wire_enums.dart';
import 'wire_object.dart';

/// The app only needs the target, the next job, and proof that the loaded
/// scene is the image produced by this job. Private keys stay in the queue.
class PipelineResult {
  const PipelineResult({
    required this.sceneId,
    this.passed,
    this.originalKey,
    this.nextJobId,
    this.nextJobType,
    this.webUrl,
    this.privacyChecked,
  });
  final String sceneId;
  final bool? passed, privacyChecked;
  final String? originalKey, nextJobId, webUrl;
  final AIJobType? nextJobType;

  static PipelineResult? parse(AIJobType? type, WireObject? json) {
    if (json == null) return null;
    switch (type) {
      case AIJobType.panoStitchV3:
        final passed = json.field<bool>('passed');
        final original = json.optional<String>('original_key');
        if (passed && (original == null || original.trim().isEmpty)) {
          throw const FormatException('Missing stitch original key');
        }
        return PipelineResult(
          sceneId: json.identifier('scene_id'),
          passed: passed,
          originalKey: original,
          nextJobId: json.optional('next_job_id'),
          nextJobType: AIJobType.fromJson(
            json.optional<String>('next_job_type'),
          ),
        );
      case AIJobType.panoPreprocess:
      case AIJobType.panoDerive:
        final scene = json.identifier('scene_id');
        final preprocess = type == AIJobType.panoPreprocess;
        final image = preprocess ? json.field<WireObject>('derive') : json;
        if (image.identifier('scene_id') != scene) {
          throw const FormatException('Wrong image scene');
        }
        final privacy = preprocess ? json.field<WireObject>('privacy') : null;
        return PipelineResult(
          sceneId: scene,
          webUrl: image.identifier('web_url'),
          privacyChecked: privacy == null
              ? null
              : ['faces', 'plates'].every(
                  (name) => const {'blurred', 'none_found'}.contains(
                    privacy.field<WireObject>(name).identifier('status'),
                  ),
                ),
        );
      default:
        return null;
    }
  }
}
