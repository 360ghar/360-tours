import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../guided_capture_controller.dart';

/// The bottom row of the guided camera view: Finish (at least
/// [kMinGuidedFrames] photos), the manual shutter and Skip.
class GuidedControls extends StatelessWidget {
  const GuidedControls({
    super.key,
    required this.state,
    required this.controller,
  });

  final GuidedCaptureState state;
  final GuidedCaptureController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          SizedBox(
            width: 96,
            child: state.canFinish
                ? TextButton(
                    key: const Key('guided-finish'),
                    onPressed: controller.finish,
                    child: Text(l.guidedFinish, style: guidedShadowed(15)),
                  )
                : null,
          ),
          Semantics(
            button: true,
            label: l.guidedShutter,
            child: GestureDetector(
              key: const Key('guided-shutter'),
              onTap: controller.takePhotoNow,
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                ),
                padding: const EdgeInsets.all(6),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 96,
            child: TextButton(
              key: const Key('guided-skip'),
              onPressed: controller.skipTarget,
              child: Text(l.captureSkip, style: guidedShadowed(15)),
            ),
          ),
        ],
      ),
    );
  }
}

/// White text with a shadow, readable on the camera preview.
TextStyle guidedShadowed(double size, [FontWeight weight = FontWeight.w500]) =>
    TextStyle(
      color: Colors.white,
      fontSize: size,
      fontWeight: weight,
      fontFeatures: const [FontFeature.tabularFigures()],
      shadows: const [Shadow(blurRadius: 8)],
    );
