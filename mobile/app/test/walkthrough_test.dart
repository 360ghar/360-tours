import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tours360/core/models/world_input.dart';
import 'package:tours360/core/permissions/permission_rationale.dart';
import 'package:tours360/core/providers.dart';
import 'package:tours360/core/upload/upload_queue.dart';
import 'package:tours360/features/assets/presentation/asset_providers.dart';
import 'package:tours360/features/worlds/data/walkthrough.dart';
import 'package:tours360/features/worlds/presentation/world_screen.dart';

import 'fakes.dart';
import 'support/l10n_app.dart';

class _Camera implements PermissionGate {
  @override
  Future<PermissionStatus> request(Permission permission) async =>
      PermissionStatus.granted;
  @override
  Future<PermissionStatus> status(Permission permission) async =>
      PermissionStatus.granted;
}

void main() {
  for (final fail in [false, true]) {
    test(
      'discard defers removal until the queued recording copy finishes (failure $fail)',
      () async {
        final root = Directory.systemTemp.createTempSync('recording');
        addTearDown(() => root.deleteSync(recursive: true));
        final file = File('${root.path}/input.mov')..writeAsBytesSync([1, 2]);
        final walk = Walkthrough()
          ..pending = (
            owner: 'me',
            file: file,
            input: WorldInput.map(2, 1, 28, 77),
          );
        final accept = Completer<String>();
        final submission = walk.submit(() => accept.future);
        final discarded = walk.discard();
        await Future<void>.delayed(Duration.zero);
        expect(walk.pending, isNull);
        expect(file.existsSync(), isTrue);
        if (fail) {
          accept.completeError(StateError('import failed'));
          await expectLater(submission, throwsStateError);
        } else {
          accept.complete('asset');
          expect(await submission, 'asset');
        }
        await discarded;
        expect(file.existsSync(), isFalse);
      },
    );
  }

  test('recording cannot silently fall back to untracked input', () {
    expect(
      () => Walkthrough.input({'duration_s': 2, 'poses': []}),
      throwsFormatException,
    );
  });
  test('only tracked phones with impossible movement bounds are blocked', () {
    bool limited(double span, double turn, {int count = 6}) =>
        Walkthrough.input({
          'duration_s': 5,
          'poses': [
            for (var i = 0; i < count; i++)
              {
                'time_s': i,
                'x': i * span / (count - 1),
                'y': 0,
                'z': 0,
                'qx': 0,
                'qy':
                    (i.isEven ? 1 : -1) *
                    math.sin(i * turn * math.pi / (360 * (count - 1))),
                'qz': 0,
                'qw':
                    (i.isEven ? 1 : -1) *
                    math.cos(i * turn * math.pi / (360 * (count - 1))),
              },
          ],
        }).insufficientMotion;
    expect(limited(2, 20, count: 3), isTrue);
    expect(limited(.24, 20), isTrue);
    expect(limited(2, 0), isTrue);
    expect(limited(2, 4), isTrue);
    expect(limited(.25, 5), isFalse);
    expect(limited(3, 60), isFalse);
  });

  for (final scenario in ['switch', 'retry', 'limited']) {
    final interrupted = scenario == 'switch';
    final limited = scenario == 'limited';
    testWidgets(
      switch (scenario) {
        'switch' => 'account change cancels the matching native recorder',
        'limited' =>
          'insufficient motion keeps video for explicit owner export only',
        _ => 'a failed local save retries the same completed recording',
      },
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          final root = Directory.systemTemp.createTempSync();
          addTearDown(() => root.deleteSync(recursive: true));
          final file = File('${root.path}/walk.mp4')
            ..writeAsBytesSync([1, 2, 3]);
          var owner = 'A';
          var attempts = 0;
          late Completer<void> refused;
          final store = InMemoryStore()
            ..refuseUpsert = (collection, item) {
              attempts++;
              refused.complete();
              return true;
            };
          final queue = UploadQueue(
            store,
            FakeBackendApi(),
            currentOwnerId: () => owner,
            capturesRoot: Directory('${root.path}/captures'),
            getAsset: (_) async => null,
            saveAsset: (_) async => fail('no asset'),
            connectivityChanges: const Stream.empty(),
          );
          addTearDown(queue.dispose);
          const channel = MethodChannel('tours360/walkthrough');
          final idle = Completer<void>();
          final requests = <MethodCall>[];
          final messenger =
              TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
          const share = MethodChannel('dev.fluttercommunity.plus/share');
          final exports = <MethodCall>[];
          messenger.setMockMethodCallHandler(share, (call) async {
            exports.add(call);
            return null;
          });
          addTearDown(() => messenger.setMockMethodCallHandler(share, null));
          messenger.setMockMethodCallHandler(channel, (call) async {
            requests.add(call);
            if (call.method == 'cancel') {
              idle.complete();
              return null;
            }
            if (interrupted) {
              await idle.future;
              return null;
            }
            return {
              'path': file.path,
              'duration_s': 5,
              'poses': [
                for (int i = 0; i < 6; i++)
                  {
                    'time_s': i,
                    'x': i,
                    'y': 0,
                    'z': 0,
                    'qx': 0,
                    'qy': limited ? 0 : math.sin(i / 10),
                    'qz': 0,
                    'qw': limited ? 1 : math.cos(i / 10),
                  },
              ],
            };
          });
          addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
          await tester.pumpWidget(
            localizedApp(
              home: const WorldScreen(),
              locale: const Locale('en'),
              overrides: [
                activeOwnerIdProvider.overrideWith((ref) => owner),
                permissionGateProvider.overrideWithValue(_Camera()),
                uploadQueueProvider.overrideWithValue(queue),
              ],
            ),
          );
          final scope = ProviderScope.containerOf(
            tester.element(find.byType(WorldScreen)),
            listen: false,
          );
          await tester.tap(find.byType(DropdownButton<String>));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Record an ARKit walkthrough').last);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(Checkbox));
          await tester.pumpAndSettle();
          Future<void> invoke(String name) async {
            final trigger = tester.widget<FilledButton>(
              find.widgetWithText(FilledButton, name),
            );
            await tester.runAsync(() async {
              refused = Completer<void>();
              trigger.onPressed!();
              await refused.future.timeout(const Duration(seconds: 5));
              await Future<void>.delayed(Duration.zero);
            });
            await tester.pumpAndSettle();
          }

          expect(find.textContaining('avoid blank walls'), findsOneWidget);
          if (limited) {
            await tester.ensureVisible(find.text('Open camera'));
            await tester.tap(find.text('Open camera'));
            await tester.pumpAndSettle();
            expect(attempts, 0);
            expect(file.existsSync(), isTrue);
            expect(find.textContaining('Nothing was uploaded'), findsOneWidget);
            expect(find.text('Retry import'), findsNothing);
            expect(exports, isEmpty);
            final button = find.text('Export unredacted video');
            await tester.ensureVisible(button);
            final previous = tester.widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Export unredacted video'),
            );
            await tester.tap(button);
            await tester.pumpAndSettle();
            expect((exports.single.arguments as Map)['paths'], [file.path]);
            expect(
              (exports.single.arguments as Map).containsKey('poses'),
              isFalse,
            );
            owner = 'B';
            scope.invalidate(activeOwnerIdProvider);
            await tester.pumpAndSettle();
            expect(button, findsNothing);
            previous.onPressed!();
            await tester.pumpAndSettle();
            expect(exports, hasLength(1));
          } else if (interrupted) {
            await tester.ensureVisible(find.text('Open camera'));
            await tester.tap(find.text('Open camera'));
            await tester.pumpAndSettle();
            expect(requests.single.method, 'record');
            owner = 'B';
            scope.invalidate(activeOwnerIdProvider);
            await tester.pumpAndSettle();
            expect(requests.last.method, 'cancel');
            expect(requests.last.arguments, requests.first.arguments);
            expect(requests.last.arguments, isNotEmpty);
            expect(attempts, 0);
            expect(
              tester.widget<Checkbox>(find.byType(Checkbox)).value,
              isFalse,
            );
          } else {
            await invoke('Open camera');
            expect(file.existsSync(), isTrue);
            await invoke('Retry import');
            expect(requests.single.method, 'record');
            expect(file.existsSync(), isTrue);
            expect(attempts, 2);
            expect(find.text('Discard recording'), findsOneWidget);
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
}
