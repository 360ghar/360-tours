import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/env.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../assets/presentation/asset_providers.dart';

/// In-app 360 viewer: the web viewer's chromeless /embed/{tourId} page in a
/// WebView — same renderer the public share link uses.
class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key, required this.assetId});

  final String assetId;

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> {
  /// Generous load budget for the SPA shell + tour fetch + panorama bytes;
  /// a dead viewer host or a stalled request must surface an error instead
  /// of an endless spinner.
  static const _loadTimeout = Duration(seconds: 45);

  WebViewController? _controller;
  bool _loading = true;
  String? _error;
  bool _loadStarted = false;
  Timer? _timeout;

  void _load(String tourId, String? sceneId) {
    // Single canonical viewer host (Env.viewerBase) — never fall back to a
    // dead domain. Verified live: https://tours.360ghar.com. Legacy /view3d
    // links reach this screen too (core/deep_links.dart), so the 360 embed
    // is the only route.
    final url =
        Uri.parse('${Env.viewerBase}/embed/${Uri.encodeComponent(tourId)}')
            .replace(
              queryParameters: {
                'minimal': '1',
                'branding': '0',
                if (sceneId != null && sceneId.isNotEmpty) 'scene': sceneId,
              },
            );
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.background)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
                _error = null;
              });
            }
            _timeout?.cancel();
            _timeout = Timer(_loadTimeout, () {
              if (!mounted) return;
              setState(() {
                _loading = false;
                _error = 'The tour is taking too long to load. Check your connection and try again.';
              });
            });
          },
          onPageFinished: (_) {
            _timeout?.cancel();
            if (mounted) setState(() => _loading = false);
          },
          onHttpError: (e) {
            final code = e.response?.statusCode;
            _fail(
              'The tour could not be loaded (HTTP ${code ?? 'error'}). '
              'Check your connection and try again.',
            );
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? true) {
              _fail(
                'Could not load the tour. Check your connection and try '
                'again.',
              );
            }
          },
        ),
      )
      ..loadRequest(url);
    _controller = controller;
  }

  void _fail(String message) {
    _timeout?.cancel();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
  }

  /// Starts loading the panorama once the remote tour id is known. Guarded so
  /// it runs at most once per available tour id; called from
  /// [didChangeDependencies] (value already present) and a provider listener
  /// (value arrives later) — never from [build], keeping build side-effect
  /// free.
  void _maybeStartLoad(ScanAsset? asset) {
    if (_loadStarted || _controller != null || _error != null) return;
    if (asset == null ||
        !asset.published ||
        ref.read(activeOwnerIdProvider) != asset.ownerId) {
      return;
    }
    final id = asset.remoteTourId;
    if (id == null || id.isEmpty) return;
    _loadStarted = true;
    _load(id, asset.remoteSceneId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeStartLoad(ref.read(assetProvider(widget.assetId)).value);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  void _retry() {
    final asset = ref.read(assetProvider(widget.assetId)).value;
    if (asset == null || !asset.published) return;
    setState(() {
      _error = null;
      _loading = true;
      _controller = null;
      _loadStarted = false;
    });
    _maybeStartLoad(asset);
  }

  @override
  Widget build(BuildContext context) {
    final assetAsync = ref.watch(assetProvider(widget.assetId));
    // Kick off the load as soon as the tour id becomes available.
    ref.listen(assetProvider(widget.assetId), (_, next) {
      _maybeStartLoad(next.value);
    });
    final owner = ref.watch(activeOwnerIdProvider);
    final asset = assetAsync.value?.ownerId == owner ? assetAsync.value : null;
    final tourId = asset?.published == true ? asset?.remoteTourId : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(asset?.name ?? '')),
      body: tourId == null
          ? _notReady(assetAsync, asset)
          : Stack(
              children: [
                if (_controller != null)
                  WebViewWidget(controller: _controller!),
                if (_loading && _error == null)
                  const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 14),
                        Text(
                          'Loading panorama…',
                          style: TextStyle(color: AppColors.inkDim),
                        ),
                      ],
                    ),
                  ),
                if (_error != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cloud_off,
                            size: 40,
                            color: AppColors.inkFaint,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.inkDim),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.tonal(
                            onPressed: _retry,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  /// Body shown while there is no remote tour id yet. Distinguishes "still
  /// uploading" (progress + message) from a genuinely unavailable tour
  /// (actionable message), and avoids flashing a final state while the asset
  /// itself is still loading.
  Widget _notReady(AsyncValue<ScanAsset?> assetAsync, ScanAsset? asset) {
    if (assetAsync.isLoading || asset == null) {
      return const Center(child: CircularProgressIndicator());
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
