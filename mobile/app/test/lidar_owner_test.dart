import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lidar_scanner/lidar_scanner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/features/assets/presentation/asset_providers.dart';
import 'package:tours360/features/lidar/presentation/lidar_scan_screen.dart';

import 'support/l10n_app.dart';
import 'support/roomplan.dart';

void main() {
  for (final next in ['B', null]) {
    testWidgets('owner change to $next removes the room and measurements', (
      tester,
    ) async {
      String? owner = 'A';
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/room.json')
        ..writeAsStringSync(
          jsonEncode(
            next == null ? nativeRoom : {'walls': nativeRoom['walls']},
          ),
        );
      var starts = 0;
      const channel = MethodChannel('tours360/lidar');
      const events = MethodChannel('tours360/lidar/events');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(events, (call) async => null);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'startScan') starts++;
        return call.method == 'stopScan'
            ? {'roomJsonPath': file.path, 'usdzPath': '${dir.path}/room.usdz'}
            : null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(events, null);
        messenger.setMockMethodCallHandler(channel, null);
      });
      await tester.pumpWidget(
        localizedApp(
          home: const LidarScanScreen(),
          locale: const Locale('en'),
          overrides: [
            activeOwnerIdProvider.overrideWith((ref) => owner),
            lidarCapabilityProvider.overrideWith(
              (ref) async => const LidarCapability(
                supported: true,
                roomPlanAvailable: true,
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(LidarScanScreen)),
        listen: false,
      );
      final start = find.widgetWithText(FilledButton, 'Start scanning');
      expect(tester.widget<FilledButton>(start).onPressed, isNull);
      expect(
        find.text('I have permission to scan this space.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Start scanning'));
      await tester.pumpAndSettle();
      expect(starts, 0);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
      await tester.tap(find.text('Start scanning'));
      expect(starts, 1);
      await tester.pumpAndSettle();
      // Run the native completion and local measurement parser with real file IO.
      final finish = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Finish scan'),
      );
      await tester.runAsync(
        () async => await (finish.onPressed! as Future<void> Function())(),
      );
      await tester.pumpAndSettle();
      expect(find.text('2.78 m'), findsOneWidget);
      expect(find.text('Share 3D scan'), findsOneWidget);
      expect(
        find.text('Build from this RoomPlan scan'),
        next == null ? findsOneWidget : findsNothing,
      );
      expect(
        find.textContaining('rescan the full floor'),
        next == null ? findsNothing : findsOneWidget,
      );
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      owner = next;
      scope.invalidate(activeOwnerIdProvider);
      await tester.pumpAndSettle();
      if (next != null) {
        expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
        expect(tester.widget<FilledButton>(start).onPressed, isNull);
      }
      expect(find.text('2.78 m'), findsNothing);
      expect(find.text('Share 3D scan'), findsNothing);
      expect(find.text('Build from this RoomPlan scan'), findsNothing);
      expect(
        find.text(next == null ? 'Sign in to scan.' : 'Start scanning'),
        findsOneWidget,
      );
    });
  }
}
