import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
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
  test('recording cannot silently fall back to untracked input', () {
    expect(
      () => Walkthrough.input({'duration_s': 2, 'poses': []}),
      throwsFormatException,
    );
  });
  for (final interrupted in [true, false]) {
    testWidgets(
      interrupted
          ? 'account change cancels the matching native recorder'
          : 'a failed local save retries the same completed recording',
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
              'duration_s': 2,
              'poses': [
                for (int i = 0; i < 3; i++)
                  {
                    'time_s': i,
                    'x': i,
                    'y': 0,
                    'z': 0,
                    'qx': 0,
                    'qy': 0,
                    'qz': 0,
                    'qw': 1,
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

          if (interrupted) {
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
