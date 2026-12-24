import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/upload_state.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';

class IntakeProgressCard extends ConsumerWidget {
  const IntakeProgressCard({
    super.key,
    required this.assetId,
    required this.state,
  });
  final String assetId;
  final GalleryState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final stage = state.stage;
    final uploaded = l.intakeUploaded(state.sent, state.total);
    final heading = switch (stage) {
      GalleryStage.uploading => uploaded,
      GalleryStage.checking => l.intakeChecking,
      GalleryStage.assembling => l.intakeAssembling,
      GalleryStage.publishing => l.intakePublishing,
      GalleryStage.ready => l.intakePublished,
      GalleryStage.waiting => l.cloudSignIn,
      GalleryStage.stopped => l.intakeCancelled,
      GalleryStage.stopping => l.intakeStopping,
      GalleryStage.failed when state.retryCancellation => l.intakeCancelProblem,
      GalleryStage.failed => switch (state.code) {
        'NO_READY_SCENES' => l.intakeNoScenes,
        'SCENE_IMAGE_REPLACED' || 'VISIBILITY_CHANGED' => l.cloudChanged,
        'R2_NOT_CONFIGURED' || 'STORAGE_DENIED' => l.cloudStorage,
        'TOUR_UNDER_MODERATION' => l.cloudModeration,
        'TOUR_RELEASE_UNAVAILABLE' || 'PRIVACY_UNAVAILABLE' => l.cloudPrivacy,
        'TIMEOUT' => l.cloudTimeout,
        'SESSION_EXPIRED' => l.cloudSignIn,
        _ => l.intakeProblem,
      },
    };
    final warning = state.assemblyError != null;
    final style = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              heading,
              style: style.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: stage == GalleryStage.failed
                    ? AppColors.dangerStrong
                    : AppColors.ink,
              ),
            ),
          ),
          if (stage != GalleryStage.uploading && state.total > 0) ...[
            const SizedBox(height: 8),
            Text(uploaded),
          ],
          if (stage == GalleryStage.uploading && state.total > 0) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: state.sent / state.total,
              color: AppColors.accentDim,
              backgroundColor: AppColors.surface,
            ),
          ],
          if (state.total > 0) ...[
            const SizedBox(height: 8),
            Text(l.intakeReadyCount(state.ready)),
          ],
          for (final error in state.rejections) ...[
            const SizedBox(height: 8),
            Text(
              l.intakeIssue(error.index, _error(error.code, l)),
              style: style.bodyMedium?.copyWith(color: AppColors.dangerStrong),
            ),
          ],
          if (warning) ...[
            const SizedBox(height: 8),
            Text(
              state.assemblyError == 'QUOTA_EXCEEDED'
                  ? l.intakeAssemblyQuota
                  : l.intakeAssemblySkipped,
            ),
          ],
          if (state.canRetry || stage == GalleryStage.uploading) ...[
            const SizedBox(height: 12),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.ink),
              onPressed: () => _change(context, ref, l),
              child: Text(
                state.retryCancellation
                    ? l.intakeRetryStop
                    : state.canRetry
                    ? l.intakeRetry
                    : l.intakeStop,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _error(String code, AppLocalizations l) => switch (code) {
    'INSTA360_EXPORT_REQUIRED' => l.intakeInsta360,
    'NOT_A_PANORAMA' => l.intakeNotPanorama,
    'UPLOAD_TYPE_NOT_ALLOWED' => l.intakeUnsupported,
    'UPLOAD_LIMIT_EXCEEDED' => l.intakeTooLarge,
    'TOUR_UNDER_MODERATION' => l.cloudModeration,
    'TOUR_RELEASE_UNAVAILABLE' || 'PRIVACY_UNAVAILABLE' => l.cloudPrivacy,
    'FILE_CHANGED' => l.intakeBadFile,
    _ => l.intakeRejected,
  };

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
  ) async {
    try {
      final queue = ref.read(uploadQueueProvider);
      if (state.canRetry) {
        await queue.retry(assetId);
      } else {
        await queue.cancelIntake(assetId);
      }
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.cloudActionFailed)));
      }
    }
  }
}
