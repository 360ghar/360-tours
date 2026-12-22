import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/permissions/media_consent.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../data/intake_files.dart';
import '../domain/intake_rules.dart';
import '../domain/pano_probe.dart';
import 'intake_controller.dart';

class IntakeScreen extends ConsumerStatefulWidget {
  const IntakeScreen({super.key});

  @override
  ConsumerState<IntakeScreen> createState() => _IntakeScreenState();
}

class _IntakeScreenState extends ConsumerState<IntakeScreen> {
  final _route = Object();

  @override
  Widget build(BuildContext context) {
    final provider = intakeControllerProvider(_route);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final l = AppLocalizations.of(context);
    if (state.closed) {
      return Scaffold(
        appBar: AppBar(title: Text(l.intakeTitle)),
        body: Center(child: Text(l.intakeClosed)),
      );
    }
    if (!state.consent) {
      return MediaConsent(
        title: l.intakeConsentTitle,
        paragraphs: [
          l.intakeRights,
          l.intakePrivacy,
          l.intakeCost,
          l.intakeHandoff,
        ],
        actionKey: 'intake-consent',
        acceptLabel: l.intakeAccept,
        accept: controller.agree,
        decline: () {
          final nav = Navigator.of(context);
          if (nav.canPop()) {
            nav.pop();
          } else {
            GoRouter.maybeOf(context)?.go('/');
          }
        },
      );
    }
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l.intakeTitle)),
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.intakeInstructions, style: text.bodyLarge),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('intake-photos'),
                          onPressed: state.busy
                              ? null
                              : () => controller.pick(photos: true),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: Text(l.intakePhotos),
                        ),
                        OutlinedButton.icon(
                          key: const Key('intake-files'),
                          onPressed: state.busy
                              ? null
                              : () => controller.pick(photos: false),
                          icon: const Icon(Icons.folder_open_outlined),
                          label: Text(l.intakeFiles),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l.intakeHandoff,
                      style: text.bodyMedium?.copyWith(color: AppColors.inkDim),
                    ),
                    if (state.failed || state.uploadFailed) ...[
                      const SizedBox(height: 10),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          state.uploadFailed
                              ? l.intakeUploadFailed
                              : l.intakeReadFailed,
                          style: text.bodyMedium?.copyWith(
                            color: AppColors.dangerStrong,
                          ),
                        ),
                      ),
                    ],
                    if (state.busy) ...[
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(),
                    ],
                  ],
                ),
              ),
            ),
            SliverList.builder(
              itemCount: state.items.length,
              itemBuilder: (_, i) {
                final item = state.items[i];
                return _ItemTile(
                  key: ValueKey(item.index),
                  item: item,
                  remove: state.busy ? null : () => controller.remove(item),
                );
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: FilledButton(
          key: const Key('intake-upload'),
          onPressed: state.busy || state.accepted == 0
              ? null
              : () async {
                  final accepted = await controller.upload(l.intakeTourName);
                  if (!accepted || !context.mounted) return;
                  final router = GoRouter.maybeOf(context);
                  if (router == null) {
                    Navigator.of(context).maybePop();
                  } else {
                    router.go('/');
                  }
                },
          child: Text(l.intakeUpload(state.accepted)),
        ),
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({super.key, required this.item, required this.remove});
  final IntakeItem item;
  final VoidCallback? remove;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final label = switch (item.verdict) {
      IntakeVerdict.full => l.intakeFull,
      IntakeVerdict.partial => l.intakePartial,
      IntakeVerdict.unknown => l.intakeUnknown,
      IntakeVerdict.rejectInsta360 => l.intakeInsta360,
      IntakeVerdict.rejectNotPanorama => l.intakeNotPanorama,
      IntakeVerdict.rejectTooLarge => l.intakeTooLarge,
      IntakeVerdict.rejectUnsupported => l.intakeUnsupported,
    };
    final file = item.file;
    const icon = Icon(Icons.panorama_outlined, color: AppColors.inkDim);
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 64,
          height: 48,
          child: ColoredBox(
            color: AppColors.surfaceRaised,
            child:
                file == null ||
                    (item.verdict == IntakeVerdict.unknown &&
                        item.probe.format != PanoFormat.heic)
                ? icon
                : _Thumbnail(file: file),
          ),
        ),
      ),
      title: Text(
        item.probe.fileName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        label,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: item.verdict.accepted
              ? AppColors.inkDim
              : AppColors.dangerStrong,
        ),
      ),
      trailing: IconButton(
        key: Key('intake-remove-${item.index}'),
        tooltip: l.intakeRemove,
        onPressed: remove,
        icon: const Icon(Icons.close),
      ),
    );
  }
}

/// Evict private thumbnails when a selection is removed or the route goes
/// away. Cache a small, aspect-preserving decode, never the full grid.
class _Thumbnail extends StatefulWidget {
  const _Thumbnail({required this.file});
  final File file;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  late final provider = ResizeImage(
    FileImage(widget.file),
    width: 192,
    height: 144,
    policy: ResizeImagePolicy.fit,
  );

  @override
  void dispose() {
    unawaited(provider.evict());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Image(
    image: provider,
    fit: BoxFit.cover,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) =>
        const Icon(Icons.panorama_outlined, color: AppColors.inkDim),
  );
}
