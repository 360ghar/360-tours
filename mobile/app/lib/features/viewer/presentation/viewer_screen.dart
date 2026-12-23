import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/env.dart';
import '../../../core/models/models.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/upload/upload_queue.dart';
import '../../../l10n/app_localizations.dart';
import '../../assets/presentation/asset_providers.dart';

/// Only public releases use the embed. Browser-based owner review has its
/// own authentication and never hands a private model URL to a WebView.
class ViewerScreen extends ConsumerWidget {
  const ViewerScreen({super.key, required this.assetId});
  final String assetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(assetProvider(assetId));
    final owner = ref.watch(activeOwnerIdProvider);
    final asset = snapshot.value?.ownerId == owner ? snapshot.value : null;
    final id = asset?.remoteTourId;
    final playable =
        asset != null &&
        !asset.deletePending &&
        id != null &&
        RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) &&
        (asset.type == AssetType.pano360
            ? asset.published
            : asset.status == AssetStatus.ready);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(asset?.name ?? '')),
      body: playable
          ? _Embed(
              key: ValueKey((
                owner,
                asset.id,
                id,
                asset.remoteSceneId,
                asset.type,
              )),
              asset: asset,
            )
          : _notReady(snapshot, asset),
    );
  }

  /// Body shown while there is no remote tour id yet. Distinguishes "still
  /// uploading" (progress + message) from a genuinely unavailable tour
  /// (actionable message), and avoids flashing a final state while the asset
  /// itself is still loading.
  Widget _notReady(AsyncValue<ScanAsset?> assetAsync, ScanAsset? asset) {
    if (assetAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (asset == null || asset.deletePending) {
      return const Center(child: Text('This tour is unavailable.'));
    }
    if (_isStillUploading(asset.status) || asset.cloudStitchPending) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text(
              'This tour is still uploading…',
              style: TextStyle(color: AppColors.inkDim),
            ),
          ],
        ),
      );
    }
    if (asset.status == AssetStatus.failed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'This tour could not be uploaded. Return to the scan and retry '
            'the upload.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.inkDim),
          ),
        ),
      );
    }
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Text(
          'This tour is not available to view yet. Open it again once '
          'uploading finishes.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.inkDim),
        ),
      ),
    );
  }

  bool _isStillUploading(AssetStatus status) => switch (status) {
    AssetStatus.capturing => true,
    AssetStatus.stitching => true,
    AssetStatus.uploading => true,
    AssetStatus.pendingCloudStitch => true,
    AssetStatus.processing3d => true,
    AssetStatus.ready => false,
    AssetStatus.failed => false,
  };
}

class _Embed extends ConsumerStatefulWidget {
  const _Embed({super.key, required this.asset});
  final ScanAsset asset;
  @override
  ConsumerState<_Embed> createState() => _EmbedState();
}

class _EmbedState extends ConsumerState<_Embed> {
  WebViewController? _controller;
  Timer? _deadline;
  String? _error;
  bool _loading = true;
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _deadline?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final asset = widget.asset;
    final world = asset.type != AssetType.pano360;
    final attempt = ++_attempt;
    bool current() =>
        mounted &&
        attempt == _attempt &&
        _error == null &&
        ref.read(activeOwnerIdProvider) == asset.ownerId;
    void fail(String message) {
      if (!current()) return;
      _deadline?.cancel();
      setState(() {
        _loading = false;
        _controller = null;
        _error = message;
      });
    }

    // The platform may never deliver onPageStarted when offline.
    _deadline = Timer(
      const Duration(seconds: 45),
      () => fail(
        'The tour is taking too long to load. Check your connection and try again.',
      ),
    );
    const offline =
        'Could not load the tour. Check your connection and try again.';
    try {
      if (world) {
        final release = await ref
            .read(uploadQueueProvider)
            .releasedWorld(asset);
        if (!mounted || !current()) return;
        if (release == null) {
          fail(AppLocalizations.of(context).cloudWorldUnreleased);
          return;
        }
      }
      final scene = asset.remoteSceneId;
      final url = Uri.parse('${Env.viewerBase}/embed/${asset.remoteTourId}')
          .replace(
            queryParameters: {
              'minimal': world ? '0' : '1',
              'branding': '0',
              if (!world && scene != null && scene.isNotEmpty) 'scene': scene,
            },
          );
      bool sameDocument(Uri uri) =>
          uri.isAbsolute &&
          uri.hasAuthority &&
          uri.userInfo.isEmpty &&
          uri.scheme == url.scheme &&
          uri.host == url.host &&
          uri.port == url.port &&
          uri.path == url.path;
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setBackgroundColor(AppColors.background);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            return current() &&
                    uri != null &&
                    (!request.isMainFrame || sameDocument(uri))
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageFinished: (_) {
            if (!current()) return;
            _deadline?.cancel();
            setState(() => _loading = false);
          },
          onHttpError: (error) {
            final uri = error.request?.uri ?? error.response?.uri;
            if (uri != null && !sameDocument(uri)) return;
            fail(
              'The tour could not be loaded (HTTP ${error.response?.statusCode ?? 'error'}). Check your connection and try again.',
            );
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame ?? true) fail(offline);
          },
        ),
      );
      if (!current()) return;
      setState(() => _controller = controller);
      await controller.loadRequest(url);
    } on Object {
      if (mounted && current()) {
        fail(world ? AppLocalizations.of(context).cloudWorldOffline : offline);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error case final message?) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 40, color: AppColors.inkFaint),
              const SizedBox(height: 14),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.inkDim),
              ),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: () {
                  setState(() {
                    _error = null;
                    _loading = true;
                  });
                  unawaited(_load());
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      children: [
        if (_controller case final controller?)
          WebViewWidget(
            controller: controller,
            gestureRecognizers: {
              Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
            },
          ),
        if (_loading)
          IgnorePointer(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 14),
                  Text(
                    widget.asset.type == AssetType.pano360
                        ? 'Loading panorama…'
                        : AppLocalizations.of(context).cloudWorldLoading,
                    style: const TextStyle(color: AppColors.inkDim),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
