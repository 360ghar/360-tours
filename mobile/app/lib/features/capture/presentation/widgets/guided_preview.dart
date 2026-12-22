import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pano_capture/pano_capture.dart';

/// Builds the live camera preview of the guided capture.
typedef GuidedPreviewBuilder = Widget Function(BuildContext context);

/// The preview of the guided capture: [PanoCapturePreview] (the plugin's
/// own session, a platform view on iOS). Widget tests inject a
/// placeholder.
final guidedPreviewBuilderProvider = Provider<GuidedPreviewBuilder>(
  (ref) =>
      (_) => const PanoCapturePreview(),
);
