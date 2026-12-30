import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/models.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import 'asset_providers.dart';

class AssetListScreen extends ConsumerWidget {
  const AssetListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(activeOwnerIdProvider);
    if (userId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Assets')),
        body: const Center(
          child: Text(
            'Not signed in',
            style: TextStyle(color: AppColors.inkDim),
          ),
        ),
      );
    }
    final provider = assetTickProvider(userId);
    final assets = ref.watch(provider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Assets'),
        actions: [
          IconButton(
            tooltip: 'Create a private model',
            onPressed: () => context.push('/world'),
            icon: const Icon(Icons.view_in_ar),
          ),
          IconButton(
            tooltip: AppLocalizations.of(context).intakeTitle,
            onPressed: () => context.push('/upload'),
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 21),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.tune, size: 20),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => _signOut(context, ref),
            icon: const Icon(Icons.logout, size: 20),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/capture'),
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.background,
        icon: const Icon(Icons.camera_alt_outlined),
        label: const Text('Scan a room'),
      ),
      body: assets.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Could not load your scans.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),

                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(provider),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (items) => items.isEmpty
            ? const _EmptyState()
            : RefreshIndicator(
                onRefresh: () => ref.refresh(provider.future),
                child: GridView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.76,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _AssetCard(asset: items[i]),
                ),
              ),
      ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceRaised,
        title: const Text('Sign out?'),
        content: const Text('You can sign back in any time.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not sign out. Please try again.'),
          ),
        );
      }
    }
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'No scans yet.',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
            ),
            const SizedBox(height: 10),
            const Text(
              'Stand in the middle of a room, tap Scan, and follow '
              'the dots until every angle is captured.',
              style: TextStyle(
                color: AppColors.inkDim,
                fontSize: 16,
                height: 1.4,
              ),
            ),
            if (defaultTargetPlatform == TargetPlatform.iOS) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => context.push('/world?walkthrough=1'),
                icon: const Icon(Icons.videocam_outlined),
                label: Text(AppLocalizations.of(context).captureWalkShortcut),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AssetCard extends ConsumerWidget {
  const _AssetCard({required this.asset});

  final ScanAsset asset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final image =
        asset.thumbnailPath ??
        (asset.galleryUpload ? asset.panoramaPath : null);
    const placeholder = ColoredBox(
      color: AppColors.surfaceRaised,
      child: Icon(
        Icons.panorama_horizontal,
        color: AppColors.inkFaint,
        size: 36,
      ),
    );
    return GestureDetector(
      onTap: () => context.push('/asset/${asset.id}'),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (image != null && File(image).existsSync())
                    Image.file(
                      File(image),
                      fit: BoxFit.cover,
                      cacheWidth: 512,
                      errorBuilder: (_, _, _) => placeholder,
                    )
                  else
                    placeholder,
                  if (asset.status != AssetStatus.ready)
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: _StatusBadge(status: asset.status),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    asset.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _relativeDate(asset.createdAt),
                    style: const TextStyle(
                      color: AppColors.inkDim,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final AssetStatus status;

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      AssetStatus.capturing => 'Capturing',
      AssetStatus.stitching => 'Stitching…',
      AssetStatus.uploading => 'Uploading…',
      AssetStatus.pendingCloudStitch => 'Uploading…',
      AssetStatus.processing3d => 'Processing…',
      AssetStatus.failed => 'Failed',
      AssetStatus.ready => 'Ready',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: status == AssetStatus.failed
            ? AppColors.dangerStrong
            : AppColors.ink.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String _relativeDate(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 30) return '${diff.inDays}d ago';
  return '${dt.day}/${dt.month}/${dt.year}';
}
