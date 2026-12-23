import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/models.dart';
import '../../../../core/models/upload_state.dart';
import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import 'asset_detail_controls.dart';

/// Guided captures have a local preview throughout the private pipeline.
/// Retrying goes through the original owner-bound session and receipts.
class CloudRefineCard extends ConsumerWidget {
  const CloudRefineCard({super.key, required this.asset, required this.state});
  final ScanAsset asset;
  final CloudState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final failed = state.stage == CloudStage.failed;
    final ready = state.stage == CloudStage.ready;
    final title = switch (state.stage) {
      CloudStage.private => l.capturePrivatePreview,
      CloudStage.preparing => l.cloudPreparing,
      CloudStage.uploading => l.cloudFrames(state.sent, state.total),
      CloudStage.stitching => l.cloudStitching,
      CloudStage.finishing => l.cloudFinishing,
      CloudStage.waiting => l.cloudSignIn,
      CloudStage.failed => _error(l),
      CloudStage.ready => l.cloudReady,
    };
    return Semantics(
      liveRegion: true,
      child: AssetBanner(
        icon: failed
            ? Icons.cloud_off
            : ready
            ? Icons.cloud_done_outlined
            : Icons.panorama_horizontal_outlined,
        color: failed ? AppColors.dangerStrong : AppColors.accentDim,
        title: title,
        detail: failed && state.canRetry
            ? state.retryImage
                  ? l.cloudFree
                  : state.retryPaid
                  ? l.cloudPaid
                  : null
            : null,
        actions: [
          if (ready)
            FilledButton.tonal(
              onPressed: () => context.push('/asset/${asset.id}/view'),
              child: Text(l.cloudView),
            ),
          if (failed && state.canRetry)
            FilledButton.tonal(
              onPressed: () => _retry(context, ref, l),
              child: Text(l.cloudRetry),
            ),
          if (failed)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.ink),
              onPressed: () => _useCurrent(context, ref, l),
              child: Text(l.cloudUseCurrent),
            ),
        ],
      ),
    );
  }

  String _error(AppLocalizations l) => switch (state.code) {
    'STITCH_QUALITY_FAILED' || 'FRAME_GEOMETRY_MISMATCH' => l.cloudQuality,
    'CAPTURE_NOT_STITCHABLE' => l.cloudNotStitchable,
    'QUOTA_EXCEEDED' => l.cloudQuota,
    'STORAGE_DENIED' ||
    'UPLOAD_NOT_FOUND' ||
    'UPLOAD_NOT_IN_STORAGE' ||
    'R2_NOT_CONFIGURED' => l.cloudStorage,
    'TIMEOUT' => l.cloudTimeout,
    'LOG_UNREADABLE' || 'FILE_CHANGED' => l.cloudLog,
    'TOUR_UNDER_MODERATION' => l.cloudModeration,
    'TOUR_RELEASE_UNAVAILABLE' || 'PRIVACY_UNAVAILABLE' => l.cloudPrivacy,
    'SCENE_IMAGE_REPLACED' || 'VISIBILITY_CHANGED' => l.cloudChanged,
    'SESSION_EXPIRED' => l.cloudSignIn,
    _ => l.cloudFailure,
  };

  Future<void> _retry(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
  ) async {
    if (state.retryPaid) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(l.cloudRetry),
          content: Text(l.cloudPaid),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(l.cloudConfirmRetry),
            ),
          ],
        ),
      );
      if (accepted != true || !context.mounted) return;
    }
    try {
      await ref.read(uploadQueueProvider).retryRefinement(asset.id);
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.cloudActionFailed)));
      }
    }
  }

  Future<void> _useCurrent(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
  ) async {
    try {
      await ref.read(uploadQueueProvider).keepPreview(asset.id);
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.cloudActionFailed)));
      }
    }
  }
}
