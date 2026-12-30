import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/models/models.dart';
import '../../../../core/providers.dart';
import '../../../../core/storage/guided_preview.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import 'asset_detail_controls.dart';
import 'world_actions.dart';

class AssetDetailActions extends ConsumerWidget {
  const AssetDetailActions({super.key, required this.asset});
  final ScanAsset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        lookupAppLocalizations(const Locale('en'));
    if (asset.deletePending) {
      return Column(
        children: [
          Text(l.cloudDeletePending),
          TextButton.icon(
            onPressed: () => _delete(context, ref, l),
            icon: const Icon(Icons.refresh),
            label: Text(l.cloudDeleteRetry),
          ),
        ],
      );
    }
    final editable =
        asset.remoteTourId != null && (!asset.galleryUpload || asset.published);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (asset.type != AssetType.pano360)
          WorldActions(asset: asset)
        else ...[
          if (asset.canViewTour) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => context.push('/asset/${asset.id}/view'),
                    icon: const Icon(Icons.threesixty),
                    label: Text(l.cloudViewTour),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/asset/${asset.id}/share'),
                    icon: const Icon(Icons.ios_share),
                    label: Text(l.cloudShareLink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ] else if (!asset.published)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                l.cloudPrivateHint,
                style: const TextStyle(color: AppColors.inkDim),
              ),
            ),
          if (editable)
            AssetAction(
              icon: Icons.meeting_room_outlined,
              label: l.cloudRooms,
              onTap: () => context.push('/asset/${asset.id}/rooms'),
            ),
        ],
        if (editable) ...[
          AssetAction(
            icon: Icons.grid_on_outlined,
            label: l.cloudFloorPlan,
            onTap: () => context.push('/asset/${asset.id}/floorplan'),
          ),
          AssetAction(
            icon: Icons.query_stats,
            label: l.cloudAnalytics,
            onTap: () => context.push('/asset/${asset.id}/analytics'),
          ),
        ],
        const SizedBox(height: 24),
        TextButton.icon(
          onPressed: () => _confirmDelete(context, ref, l),
          icon: const Icon(Icons.delete_outline, color: AppColors.dangerStrong),
          label: Text(
            l.cloudDelete,
            style: const TextStyle(color: AppColors.dangerStrong),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceRaised,
        title: Text(l.cloudRemoveTitle),
        content: Text(l.cloudRemoveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              l.cloudRemoveAction,
              style: const TextStyle(color: AppColors.dangerStrong),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !context.mounted ||
        ref.read(authRepositoryProvider).currentUser?.id != asset.ownerId) {
      return;
    }
    await _delete(context, ref, l);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l,
  ) async {
    if (ref.read(authRepositoryProvider).currentUser?.id != asset.ownerId) {
      return;
    }
    final router = GoRouter.of(context);
    final route = ModalRoute.of(context);
    try {
      await ref.read(assetRepositoryProvider).deleteAsset(asset.id);
      if (route?.isCurrent == true) router.go('/');
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.cloudDeletePending)));
      }
    }
  }
}
