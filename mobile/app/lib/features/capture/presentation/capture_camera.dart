import 'package:camera/camera.dart';

/// Opens the capture camera at the documented resolution and falls back to a
/// lower preset when the device cannot initialize the preferred one.
Future<CameraController> createCaptureCamera(CameraDescription back) async {
  try {
    final controller = CameraController(
      back,
      ResolutionPreset.veryHigh,
      enableAudio: false,
    );
    await controller.initialize();
    return controller;
  } on CameraException {
    final controller = CameraController(
      back,
      ResolutionPreset.high,
      enableAudio: false,
    );
    await controller.initialize();
    return controller;
  }
}
