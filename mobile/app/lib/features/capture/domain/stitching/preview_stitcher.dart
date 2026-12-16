import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:image/image.dart' as img;

import '../camera_intrinsics.dart';
import '../guided_plan.dart';
import '../pose_conversion.dart';
import '../pose_math.dart';
import 'overlap_residual.dart';
import 'panorama_blending.dart';
import 'panorama_blending_k.dart';
import 'panorama_geometry.dart';
import 'panorama_quality.dart';

/// One accepted frame of a guided capture, for the preview stitch.
class PreviewFrameInput {
  const PreviewFrameInput({
    required this.targetIndex,
    required this.imagePath,
    required this.k,
    required this.orientation,
    this.lowQuality = false,
  });

  /// The plan target this frame answers.
  final int targetIndex;

  /// The preview JPEG (sensor-native grid). The stitch never reads the
  /// full-resolution frame.
  final String imagePath;

  /// K of the image grid. When the decoded image has another size, K is
  /// scaled to it ([CameraIntrinsics.scaledTo]), so the K of the full frame
  /// also works.
  final CameraIntrinsics k;

  /// Camera-to-world, log convention, raw yaw (see
  /// [PreviewStitchOptions.yawOriginDeg]).
  final Quat orientation;
  final bool lowQuality;
}

class PreviewStitchOptions {
  const PreviewStitchOptions({
    this.width = 4096,
    this.height = 2048,
    this.yawOriginDeg = 0,
    this.residualWidth = 512,
    this.residualThreshold = kResidualThreshold,
    this.minOverlapPx = 150,
  });

  /// Panorama size (2:1).
  final int width;
  final int height;

  /// Raw yaw of app yaw 0. Every pose turns by `rotateYaw(q, −yawOriginDeg)`
  /// so that target 0 sits at longitude 0.
  final double yawOriginDeg;
  final int residualWidth;
  final double residualThreshold;
  final int minOverlapPx;
}

/// Time per stage of one preview stitch, milliseconds.
class PreviewStitchTimings {
  const PreviewStitchTimings({
    required this.decodeMs,
    required this.blendMs,
    required this.encodeMs,
    required this.residualMs,
  });

  /// JPEG decode, RGB copy, mean luma.
  final int decodeMs;

  /// Accumulate and finalize at the panorama size.
  final int blendMs;

  /// Panorama and thumbnail JPEG encode and write, sharpness score.
  final int encodeMs;

  /// [checkOverlaps].
  final int residualMs;
}

class PreviewStitchResult {
  const PreviewStitchResult({
    required this.panoramaPath,
    required this.thumbnailPath,
    required this.report,
    required this.exposureScore,
    required this.sharpnessScore,
    required this.elapsedMs,
    required this.timings,
    required this.decodedPixels,
  });

  final String panoramaPath;
  final String thumbnailPath;
  final ResidualReport report;

  /// 0…100, [exposureScoreFromGains].
  final double exposureScore;

  /// 0…100, [sharpnessScoreOfImage] of the panorama.
  final double sharpnessScore;
  final int elapsedMs;
  final PreviewStitchTimings timings;

  /// Sum of the decoded preview sizes, pixels.
  final int decodedPixels;
}

/// The preview stitch as an injectable function (C1 tests use a fake).
typedef PreviewStitchRunner =
    Future<PreviewStitchResult> Function(
      List<PreviewFrameInput> frames,
      List<GuidedTarget> targets,
      String outDir,
      PreviewStitchOptions options,
    );

/// File names in the stitch folder.
const String kPreviewPanoramaFile = 'panorama.jpg';
const String kPreviewThumbnailFile = 'thumb.jpg';

/// Thumbnail width, pixels (never wider than the panorama).
const int kPreviewThumbnailWidth = 640;

/// Stitches [frames] into `<outDir>/panorama.jpg` (JPEG quality 90) and a
/// [kPreviewThumbnailWidth] px wide `<outDir>/thumb.jpg`, then runs [checkOverlaps] against
/// [targets]. Runs in a background isolate ([Isolate.run]).
///
/// Each preview is decoded once. Gains come from [computeFrameGains] of
/// the mean luma. Throws [StateError] when [frames] is empty or a preview
/// cannot be decoded, and [FileSystemException] when a preview is missing;
/// the caller keeps the files and can run it again.
Future<PreviewStitchResult> runPreviewStitch(
  List<PreviewFrameInput> frames,
  List<GuidedTarget> targets,
  String outDir, [
  PreviewStitchOptions options = const PreviewStitchOptions(),
]) => Isolate.run(() => _previewStitch(frames, targets, outDir, options));

PreviewStitchResult _previewStitch(
  List<PreviewFrameInput> inputs,
  List<GuidedTarget> targets,
  String outDir,
  PreviewStitchOptions options,
) {
  if (inputs.isEmpty) throw StateError('preview stitch: no frames');
  final total = Stopwatch()..start();
  final stage = Stopwatch()..start();

  final decoded = <BlendFrameK>[];
  final means = <double>[];
  var pixels = 0;
  for (final input in inputs) {
    final bytes = File(input.imagePath).readAsBytesSync();
    img.Image? image;
    try {
      image = img.decodeJpg(bytes);
    } on Object catch (e) {
      throw StateError('preview stitch: cannot decode ${input.imagePath}: $e');
    }
    if (image == null) {
      throw StateError('preview stitch: cannot decode ${input.imagePath}');
    }
    if (image.numChannels != 3) image = image.convert(numChannels: 3);
    final rgb = frameRgbBytes(image);
    var k = input.k;
    if (k.width != image.width || k.height != image.height) {
      k = k.scaledTo(image.width, image.height);
    }
    final q = rotateYaw(input.orientation, -options.yawOriginDeg);
    decoded.add(
      BlendFrameK(
        rgb: rgb,
        width: image.width,
        height: image.height,
        k: k,
        basis: basisFromLogQuat(q),
        lowQuality: input.lowQuality,
      ),
    );
    means.add(meanLumaOfRgb(rgb));
    pixels += image.width * image.height;
  }
  final gains = computeFrameGains(means);
  final frames = [
    for (var i = 0; i < decoded.length; i++)
      BlendFrameK(
        rgb: decoded[i].rgb,
        width: decoded[i].width,
        height: decoded[i].height,
        k: decoded[i].k,
        basis: decoded[i].basis,
        gain: gains[i],
        lowQuality: decoded[i].lowQuality,
      ),
  ];
  final decodeMs = stage.elapsedMilliseconds;

  stage.reset();
  final acc = BlendAccumulator(options.width, options.height);
  final trig = equirectTrigTables(options.width, options.height);
  for (final f in frames) {
    accumulateFrameK(
      acc,
      f,
      sinLon: trig.sinLon,
      cosLon: trig.cosLon,
      sinLat: trig.sinLat,
      cosLat: trig.cosLat,
    );
  }
  final panorama = img.Image.fromBytes(
    width: options.width,
    height: options.height,
    bytes: finalizeBlendRgb(acc).buffer,
    numChannels: 3,
  );
  final blendMs = stage.elapsedMilliseconds;

  stage.reset();
  Directory(outDir).createSync(recursive: true);
  final panoramaPath = '$outDir/$kPreviewPanoramaFile';
  final thumbnailPath = '$outDir/$kPreviewThumbnailFile';
  File(panoramaPath).writeAsBytesSync(img.encodeJpg(panorama, quality: 90));
  final thumb = img.copyResize(
    panorama,
    width: min(kPreviewThumbnailWidth, options.width),
    interpolation: img.Interpolation.average,
  );
  File(thumbnailPath).writeAsBytesSync(img.encodeJpg(thumb, quality: 80));
  final sharpness = sharpnessScoreOfImage(panorama);
  final encodeMs = stage.elapsedMilliseconds;

  stage.reset();
  final report = checkOverlaps(
    frames: [
      for (var i = 0; i < frames.length; i++)
        ResidualFrame(targetIndex: inputs[i].targetIndex, frame: frames[i]),
    ],
    targets: targets,
    residualWidth: options.residualWidth,
    threshold: options.residualThreshold,
    minOverlapPx: options.minOverlapPx,
  );
  final residualMs = stage.elapsedMilliseconds;

  return PreviewStitchResult(
    panoramaPath: panoramaPath,
    thumbnailPath: thumbnailPath,
    report: report,
    exposureScore: exposureScoreFromGains(gains),
    sharpnessScore: sharpness,
    elapsedMs: total.elapsedMilliseconds,
    timings: PreviewStitchTimings(
      decodeMs: decodeMs,
      blendMs: blendMs,
      encodeMs: encodeMs,
      residualMs: residualMs,
    ),
    decodedPixels: pixels,
  );
}
