import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/features/capture/domain/arcore_gate.dart';
import 'package:tours360/features/capture/presentation/widgets/arcore_check.dart';

void main() {
  testWidgets(
    'pausing invalidates a pending ARCore device lookup before measurement',
    (tester) async {
      final device = Completer<String>();
      final calls = <String>[];
      const channel = MethodChannel('tours360/arcore');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'device' ? await device.future : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ArCoreCheck())),
      );
      await tester.tap(find.byType(ArCoreCheck));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      device.complete('test:model');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls, ['device']);
      expect(find.text('Check interrupted. Tap to try again.'), findsOneWidget);
    },
  );

  const sample = {'samples': 40, 'angle': 60.0, 'drift': .10, 'seconds': 3.0};
  test('empty allowlist, exact device and ten centimetre boundary', () {
    expect(ArCoreGate('').accepts('test:model', sample), isFalse);
    final gate = ArCoreGate(' Test:Model, other:device');
    expect(gate.accepts('test:model', sample), isTrue);
    expect(gate.accepts('test:model2', sample), isFalse);
    for (final change in [
      {'drift': .10001},
      {'drift': double.nan},
      {'angle': 10},
      {'samples': 2},
      {'seconds': 2.999},
      {'drift': -1},
    ]) {
      expect(gate.accepts('test:model', {...sample, ...change}), isFalse);
    }
  });
}
