import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/models.dart';
import '../../../core/models/upload_state.dart';
import '../../../core/providers.dart';
import '../../../core/storage/guided_preview.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import 'asset_providers.dart';
import 'widgets/asset_detail_actions.dart';
import 'widgets/asset_detail_controls.dart';
import 'widgets/cloud_refine_card.dart';
import 'widgets/intake_progress_card.dart';
import 'widgets/world_status.dart';

class AssetDetailScreen extends ConsumerWidget {
  const AssetDetailScreen({super.key, required this.assetId});

  final String assetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assetAsync = ref.watch(assetProvider(assetId));
    final owner = ref.watch(activeOwnerIdProvider);
    final unavailable = Center(
      child: Text(
        (Localizations.of<AppLocalizations>(context, AppLocalizations) ??
                lookupAppLocalizations(const Locale('en')))
            .cloudNoAccess,
        style: const TextStyle(color: AppColors.inkDim),
      ),
    );
    return Scaffold(
      appBar: AppBar(),
      body: assetAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => unavailable,
        data: (asset) {
          if (asset == null || asset.ownerId != owner) return unavailable;
          return _Body(asset: asset);
        },
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.asset});

  final ScanAsset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (asset.deletePending) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(asset.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          AssetDetailActions(asset: asset),
        ],
      );
    }
    final queued = ref.watch(uploadJobProvider(asset.id));
    final job = queued.value;
    final gallery = asset.galleryUpload || job?['kind'] == 'intake';
    final guided = asset.isGuidedCapture || job?['csKey'] != null;
    final legacyBanner = gallery || guided
        ? null
        : _legacyBanner(context, ref, job);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 2,
            child:
                asset.panoramaPath != null &&
                    File(asset.panoramaPath!).existsSync()
                ? Image.file(
                    File(asset.panoramaPath!),
                    fit: BoxFit.cover,
                    cacheWidth: 1024,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.panorama_horizontal_outlined),
                  )
                : const ColoredBox(
                    color: AppColors.surface,
                    child: Icon(
                      Icons.panorama_horizontal,
                      color: AppColors.inkFaint,
                      size: 42,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          asset.name,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
        ),
        const SizedBox(height: 4),
        if (job?['kind'] == 'world')
          WorldStatus(job: job!)
        else if ((gallery || guided) && queued.isLoading && job == null)
          const LinearProgressIndicator()
        else if (gallery)
          IntakeProgressCard(
            assetId: asset.id,
            state: GalleryState.fromJob(asset, job),
          )
        else if (guided)
          CloudRefineCard(asset: asset, state: CloudState.fromJob(asset, job))
        else ...[
          // A banner already says what the status line would repeat.
          if (legacyBanner == null ||
              job?['step'] == 'awaitingPrivacyProcessing')
            Text(
              job?['step'] == 'awaitingPrivacyProcessing'
                  ? AppLocalizations.of(context).capturePrivacyPending
                  : _statusLine(job),
              style: const TextStyle(color: AppColors.inkDim),
            ),
          if (_showProgress(job)) ...[
            const SizedBox(height: 12),
            _progressBar(job!),
          ],
          if (legacyBanner != null) ...[
            const SizedBox(height: 12),
            legacyBanner,
          ],
        ],
        const SizedBox(height: 24),
        AssetDetailActions(asset: asset),
      ],
    );
  }

  /// The user always knows what is happening: distinct wording for every
  /// pipeline stage (spec §3, §14). A published tour stays "ready" regardless
  /// of cloud refinement state.
  String _statusLine(Map<String, dynamic>? job) {
    if (asset.published) {
      if (asset.cloudStitchPending) {
        return 'Tour ready — improving panorama quality…';
      }
      if (asset.cloudStitchFailed) {
        return 'Tour ready. Panorama refinement could not be completed.';
      }
      if (asset.spatialAiPending) {
        return 'Tour ready — building AI navigation…';
      }
      if (asset.spatialAiFailed) {
        return 'Tour ready. AI navigation could not be generated.';
      }
      if (asset.status == AssetStatus.failed) {
        return 'Tour is live; an upload job failed.';
      }
      return 'Virtual tour ready';
    }
    return switch (asset.status) {
      AssetStatus.capturing => 'Capture incomplete',
      AssetStatus.stitching => 'Preparing panorama…',
      AssetStatus.uploading => _uploadingLine(job),
      AssetStatus.pendingCloudStitch => 'Preparing panorama…',
      AssetStatus.processing3d => 'Building the 3D world…',
      AssetStatus.ready =>
        asset.type == AssetType.pano360 ? 'Ready to share' : 'Model ready',
      AssetStatus.failed =>
        asset.panoramaPath != null && File(asset.panoramaPath!).existsSync()
            ? 'Upload could not be completed. Your panorama is saved on this device.'
            : 'Upload could not be completed.',
    };
  }

  /// Exact sub-step while the pre-publish upload pipeline runs.
  String _uploadingLine(Map<String, dynamic>? job) {
    if (job == null) return 'Uploading your virtual tour…';
    return switch (job['step']) {
      'createTour' => 'Uploading — creating your tour…',
      'presign' || 'putCloudinary' => 'Uploading panorama…',
      'confirm' => 'Uploading — finalizing…',
      'createScene' => 'Uploading — creating scene…',
      'publish' => 'Publishing your tour…',
      'uploadFrames' => 'Uploading source frames…',
      'requestStitch' || 'pollStitch' => 'Refining panorama in the cloud…',
      _ => 'Uploading your virtual tour…',
    };
  }

  bool _showProgress(Map<String, dynamic>? job) {
    if (job == null) return false;
    return job['step'] == 'uploadFrames' ||
        job['step'] == 'putCloudinary' ||
        job['bytesFraction'] != null;
  }

  Widget _progressBar(Map<String, dynamic> job) {
    final fraction = job['bytesFraction'] as double?;
    final framesTotal = job['framesTotal'] as int? ?? 0;
    final framesDone = (job['frameUrlsByIndex'] as Map?)?.length ?? 0;
    if (job['step'] == 'uploadFrames' && framesTotal > 0) {
      return AssetProgressCard(
        label: 'Uploading source frames',
        fraction: framesDone / framesTotal,
        detail: '$framesDone of $framesTotal frames',
      );
    }
    return AssetProgressCard(
      label: 'Uploading panorama',
      fraction: fraction,
      detail: fraction == null ? '' : '${(fraction * 100).round()}%',
    );
  }

  Widget? _legacyBanner(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic>? job,
  ) {
    if (asset.published && asset.spatialAiPending) {
      return AssetBanner(
        icon: Icons.auto_awesome,
        color: AppColors.accent,
        title:
            'Your tour is live — AI navigation is being generated in the '
            'background. You can view the tour now.',
        actions: const [],
      );
    }
    if (asset.published && asset.spatialAiFailed) {
      return AssetBanner(
        icon: Icons.warning_amber_rounded,
        color: AppColors.dangerStrong,
        title:
            'Your virtual tour is ready. AI navigation could not be '
            'generated — manual navigation still works.',
        actions: [
          FilledButton.tonal(
            onPressed: () => _retrySpatialAi(context, ref),
            child: const Text('Retry AI navigation'),
          ),
        ],
      );
    }
    if (asset.published && asset.cloudStitchPending) {
      return AssetBanner(
        icon: Icons.auto_awesome,
        color: AppColors.accent,
        title:
            'Your tour is live — panorama refinement is running in the '
            'background. You can view the tour now.',
        actions: const [],
      );
    }
    if (asset.published && asset.cloudStitchFailed) {
      return AssetBanner(
        icon: Icons.warning_amber_rounded,
        color: AppColors.dangerStrong,
        title:
            'Your virtual tour is ready. Panorama refinement could not be '
            'completed.',
        actions: [
          FilledButton.tonal(
            onPressed: () => _retryLegacyRefinement(context, ref),
            child: const Text('Retry refinement'),
          ),
          TextButton(
            onPressed: () => _useCurrentPanorama(context, ref),
            child: const Text('Use current panorama'),
          ),
        ],
      );
    }
    if (!asset.published && asset.status == AssetStatus.failed) {
      return AssetBanner(
        icon: Icons.cloud_off,
        color: AppColors.dangerStrong,
        title:
            asset.panoramaPath != null && File(asset.panoramaPath!).existsSync()
            ? 'Upload could not be completed. Your panorama is saved on this '
                  'device.'
            : 'Upload could not be completed.',
        detail: _jobError(job),
        actions: [
          FilledButton.tonal(
            onPressed: () => _retryUpload(context, ref),
            child: const Text('Retry upload'),
          ),
        ],
      );
    }
    if (asset.published && asset.status == AssetStatus.failed) {
      return AssetBanner(
        icon: Icons.cloud_off,
        color: AppColors.dangerStrong,
        title: 'Your tour is live, but an upload job failed.',
        detail: _jobError(job),
        actions: [
          FilledButton.tonal(
            onPressed: () => _retryUpload(context, ref),
            child: const Text('Retry upload'),
          ),
        ],
      );
    }
    return null;
  }

  /// Last recorded pipeline error (HTTP status + backend detail), so a
  /// failing upload is diagnosable from the device without logs.
  String? _jobError(Map<String, dynamic>? job) {
    final error = job?['lastError'] as String?;
    if (error == null || error.isEmpty) return null;
    return error.length > 200 ? error.substring(0, 200) : error;
  }

  Future<void> _retryUpload(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(assetRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final retried = asset.copyWith(
        status: asset.published ? asset.status : AssetStatus.stitching,
      );
      await repo.saveAsset(retried);
      await repo.enqueueUpload(retried);
      messenger.showSnackBar(const SnackBar(content: Text('Retrying upload…')));
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not retry the upload.')),
      );
    }
  }

  /// Re-queues the (resumable) upload pipeline; a failed cloud-stitch job
  /// resumes at a fresh stitch request, keeping the uploaded frames.
  Future<void> _retryLegacyRefinement(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final repo = ref.read(assetRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await repo.enqueueUpload(
        asset.copyWith(status: AssetStatus.pendingCloudStitch),
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Refinement queued — you will be '
            'notified when it finishes.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not queue the refinement.')),
      );
    }
  }

  /// Dismisses the refinement-failure notice; the published local panorama
  /// stays live.
  Future<void> _useCurrentPanorama(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(assetRepositoryProvider);
    await repo.saveAsset(asset.copyWith(cloudStitchFailed: false));
  }

  /// Re-queues the non-fatal AI spatial-navigation job (a failed spatial job
  /// resumes at a fresh request). The published tour is unaffected either way.
  Future<void> _retrySpatialAi(BuildContext context, WidgetRef ref) async {
    final queue = ref.read(uploadQueueProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await queue.retry(asset.id);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'AI navigation queued — you will be notified when it finishes.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not queue AI navigation.')),
      );
    }
  }
}
