import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pano_capture/pano_capture.dart';
import 'package:tours360/features/capture/domain/frame_quality.dart';

import 'support/fake_pano_capture.dart';

/// The shared plugin fake behaves like the native plugin where later tasks
/// depend on it: preview size, file layout, lock state, errors.

void main() {
  late Directory dir;
  late FakePanoHostApi api;
  late FakePoseFeed feed;
  late PanoCapture capture;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('fake_pano');
    api = FakePanoHostApi();
    feed = FakePoseFeed();
    capture = fakePanoCapture(api, feed);
  });

  tearDown(() async {
    await feed.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> start() => capture.start(
    SessionConfigMsg(
      poseSource: PoseSourceMsg.arkit,
      lens: LensMsg.wide,
      outputDir: dir.path,
    ),
  );

  test('preview: requested long side, K aspect, passes the gate', () async {
    await start();
    final frame = await capture.capture(2, previewLongSide: 960);

    expect(frame.filePath, '${dir.path}/frames/0002.jpg');
    expect(frame.previewPath, '${dir.path}/preview/0002.jpg');
    expect(frame.previewWidth, 960);
    expect(frame.previewHeight, 720);
    final decoded = img.decodeJpg(File(frame.previewPath!).readAsBytesSync())!;
    expect([decoded.width, decoded.height], [960, 720]);
    final q = const FrameQualityGate().evaluate(frame.previewPath!);
    expect(q.sharpness, greaterThan(FrameQualityGate.kMinSharpness));
    expect(q.brightness, inInclusiveRange(0.3, 0.7));
    expect(api.captureCalls.single.previewLongSide, 960);
  });

  test('no preview for 0; no upscale past K', () async {
    await start();
    final plain = await capture.capture(0);
    expect(plain.previewPath, isNull);
    expect(Directory('${dir.path}/preview').existsSync(), isFalse);

    final big = await capture.capture(1, previewLongSide: 9000);
    expect([big.previewWidth, big.previewHeight], [4032, 3024]);
  });

  test('frames carry the latest pose and the lock state', () async {
    await start();
    feed.add(fakeArkitPose(12.5, px: 0.01));
    final before = await capture.capture(0);
    expect(before.pose.timestampS, 12.5);
    expect(before.exposureLocked, isFalse);

    final lock = await capture.lock();
    expect(lock.antibanding50Hz, isTrue);
    expect(api.lockCalls.single.antibanding50Hz, isTrue);
    final after = await capture.capture(1);
    expect(after.exposureLocked, isTrue);
    expect(after.wbLocked, isTrue);

    await capture.stop();
    expect(api.running, isFalse);
  });

  test(
    'calls before start fail like the plugin; queued errors fire once',
    () async {
      await expectLater(
        capture.capture(0),
        throwsA(
          isA<PanoCaptureException>().having(
            (e) => e.code,
            'code',
            PanoCaptureException.sessionNotRunning,
          ),
        ),
      );
      await start();
      api.queueError(
        FakePanoCall.capture,
        PlatformException(code: PanoCaptureException.captureFailed),
      );
      await expectLater(
        capture.capture(0),
        throwsA(isA<PanoCaptureException>()),
      );
      expect((await capture.capture(0)).index, 0);
    },
  );
}
