import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/env.dart';
import '../../../../core/models/models.dart';
import '../../../../core/providers.dart';
import '../../../../l10n/app_localizations.dart';
import '../asset_providers.dart';

final ownerBrowserProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (url) => launchUrl(url, mode: LaunchMode.externalApplication),
);

/// Owner-only pages authenticate in the browser. Never put app credentials
/// or a signed media URL in the link, including on sign-in redirects.
class WorldActions extends ConsumerWidget {
  const WorldActions({super.key, required this.asset});
  final ScanAsset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tour = asset.remoteTourId;
    bool changedPlan(ScanAsset current, Map<String, dynamic>? job) =>
        current.status == AssetStatus.failed &&
        job?['assetId'] == current.id &&
        job?['ownerId'] == current.ownerId &&
        job?['tourId'] == current.remoteTourId &&
        job?['kind'] == 'world' &&
        job?['step'] == 'failed' &&
        job?['lastError'] == 'PLAN_MODEL_CHANGED';
    final reviewOnly =
        asset.status == AssetStatus.failed &&
        changedPlan(asset, ref.watch(uploadJobProvider(asset.id)).value);
    if ((!reviewOnly && asset.status != AssetStatus.ready) ||
        asset.deletePending ||
        asset.ownerId != ref.watch(activeOwnerIdProvider) ||
        tour == null ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(tour)) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    Future<void> browser({bool edit = false}) async {
      try {
        final latest = await ref
            .read(assetRepositoryProvider)
            .getAsset(asset.id);
        if (!context.mounted ||
            latest == null ||
            latest.ownerId != asset.ownerId ||
            latest.remoteTourId != tour ||
            latest.deletePending ||
            (reviewOnly
                ? !changedPlan(
                    latest,
                    ref.read(uploadJobProvider(asset.id)).value,
                  )
                : latest.status != AssetStatus.ready) ||
            latest.type != asset.type ||
            ref.read(activeOwnerIdProvider) != asset.ownerId ||
            ref.read(authRepositoryProvider).currentUser?.id != asset.ownerId) {
          return;
        }
        final suffix = reviewOnly
            ? '?review=plan'
            : edit
            ? '/edit?walkthrough=1'
            : '';
        final url = Uri.parse('${Env.viewerBase}/tours/$tour$suffix');
        if (await ref.read(ownerBrowserProvider)(url)) return;
      } on Exception {
        // A device without a browser must not appear to have opened the tour.
      }
      if (context.mounted && ref.read(activeOwnerIdProvider) == asset.ownerId) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.cloudWorldBrowserError)));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: browser,
          icon: const Icon(Icons.open_in_browser),
          label: Text(l.cloudWorldReview),
        ),
        if (!reviewOnly)
          OutlinedButton.icon(
            onPressed: () => browser(edit: true),
            icon: const Icon(Icons.edit_outlined),
            label: Text(l.cloudWorldEdit),
          ),
        if (!reviewOnly)
          OutlinedButton.icon(
            onPressed: () => context.push('/asset/${asset.id}/view'),
            icon: const Icon(Icons.threesixty),
            label: Text(l.cloudWorldView),
          ),
        if (!reviewOnly)
          OutlinedButton.icon(
            onPressed: () => context.push('/asset/${asset.id}/share'),
            icon: const Icon(Icons.ios_share),
            label: Text(l.cloudWorldShare),
          ),
      ],
    );
  }
}
