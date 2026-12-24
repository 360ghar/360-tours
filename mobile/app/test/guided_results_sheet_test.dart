import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/features/capture/domain/guided_plan.dart';
import 'package:tours360/features/capture/domain/stitching/overlap_residual.dart';
import 'package:tours360/features/capture/presentation/widgets/guided_results_sheet.dart';

import 'support/l10n_app.dart';
import 'support/pose_replay.dart';

/// `GuidedResultsSheet` (ExecPlan `ws1-m1-1-capture-ux.md`, review fix
/// F4): a target that only the overlap residual flags is advice. Weak
/// (`coverage`, `isolated`) and skipped targets keep "Re-shoot" as the
/// main action.
void main() {
  final plan = planFor(kMainLensK);

  ResidualReport report(Map<int, WeakReason> reasons) {
    final weak = reasons.keys.toList()..sort();
    return ResidualReport(
      frames: const [],
      coverageFraction: 0.98,
      coverageMask: Uint8List(8 * 4),
      maskWidth: 8,
      maskHeight: 4,
      weakTargets: weak,
      weakReasons: {for (final t in weak) t: reasons[t]!},
    );
  }

  late List<String> taps;

  Future<void> pump(
    WidgetTester tester,
    Map<int, WeakReason> reasons, {
    List<int> skipped = const [],
    Locale locale = const Locale('en'),
  }) async {
    taps = [];
    // A phone in portrait, as on the device (390 × 844 points).
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final r = report(reasons);
    await tester.pumpWidget(
      localizedApp(
        locale: locale,
        home: GuidedResultsSheet(
          report: r,
          plan: plan,
          skippedTargets: skipped.toSet(),
          reshootTargets: {...r.weakTargets, ...skipped}.toList()..sort(),
          onReshoot: () => taps.add('reshoot'),
          onAccept: () => taps.add('accept'),
        ),
      ),
    );
    await tester.pump();
  }

  /// The button with [key], and whether it is the main (filled) action.
  bool isMain(WidgetTester tester, String key) {
    final button = find.byKey(Key(key));
    expect(button, findsOneWidget);
    return tester.widget(button) is FilledButton;
  }

  test('residualAdviceTargets keeps only the residual reason', () {
    final r = report({
      1: WeakReason.residual,
      2: WeakReason.coverage,
      3: WeakReason.isolated,
      4: WeakReason.residual,
    });
    expect(residualAdviceTargets(r, [1, 2, 3, 4, 7]), [1, 4]);
    expect(residualAdviceTargets(r, const []), isEmpty);
  });

  testWidgets('residual only: "may" text, Continue is the main action, '
      're-shoot is optional', (tester) async {
    await pump(tester, {1: WeakReason.residual, 5: WeakReason.residual});
    expect(
      find.text(
        '2 photos may not line up exactly with the photos next to them. '
        'You can re-shoot them while you are still in the room, or continue.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('weak photo'), findsNothing);
    expect(find.text('Use anyway'), findsNothing);
    expect(isMain(tester, 'guided-results-accept'), isTrue);
    expect(find.text('Continue'), findsOneWidget);
    expect(isMain(tester, 'guided-results-reshoot'), isFalse);
    expect(find.text('Re-shoot 2 photos'), findsOneWidget);

    await tester.tap(find.byKey(const Key('guided-results-reshoot')));
    await tester.tap(find.byKey(const Key('guided-results-accept')));
    expect(taps, ['reshoot', 'accept']);
  });

  testWidgets('one residual photo uses the singular text', (tester) async {
    await pump(tester, {3: WeakReason.residual});
    expect(
      find.text(
        '1 photo may not line up exactly with the photos next to it. '
        'You can re-shoot it while you are still in the room, or continue.',
      ),
      findsOneWidget,
    );
    expect(find.text('Re-shoot 1 photo'), findsOneWidget);
  });

  testWidgets('a coverage target: weak text, Re-shoot is the main action '
      'and includes the residual target', (tester) async {
    await pump(tester, {2: WeakReason.coverage, 6: WeakReason.residual});
    expect(find.text('1 weak photo'), findsOneWidget);
    expect(
      find.text(
        'Weak photos leave a gap or do not overlap the photos next to them. '
        'Re-shoot them while you are still in the room.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('guided-results-advice')), findsOneWidget);
    expect(isMain(tester, 'guided-results-reshoot'), isTrue);
    expect(find.text('Re-shoot 2 photos'), findsOneWidget);
    expect(isMain(tester, 'guided-results-accept'), isFalse);
    expect(find.text('Use anyway'), findsOneWidget);
  });

  testWidgets('an isolated target is weak, not advice', (tester) async {
    await pump(tester, {4: WeakReason.isolated});
    expect(find.text('1 weak photo'), findsOneWidget);
    expect(find.byKey(const Key('guided-results-advice')), findsNothing);
    expect(isMain(tester, 'guided-results-reshoot'), isTrue);
  });

  testWidgets('a skipped target with a residual target: Re-shoot is the '
      'main action', (tester) async {
    await pump(tester, {1: WeakReason.residual}, skipped: [9]);
    expect(find.text('1 photo was skipped'), findsOneWidget);
    expect(find.textContaining('weak photo'), findsNothing);
    expect(find.byKey(const Key('guided-results-advice')), findsOneWidget);
    expect(isMain(tester, 'guided-results-reshoot'), isTrue);
    expect(find.text('Re-shoot 2 photos'), findsOneWidget);
  });

  testWidgets('nothing flagged: no weak photos, Continue only', (tester) async {
    await pump(tester, const {});
    expect(find.text('No weak photos'), findsOneWidget);
    expect(find.byKey(const Key('guided-results-advice')), findsNothing);
    expect(find.byKey(const Key('guided-results-reshoot')), findsNothing);
    expect(isMain(tester, 'guided-results-accept'), isTrue);
  });

  testWidgets('Hindi: the advice text and Continue', (tester) async {
    await pump(tester, {1: WeakReason.residual}, locale: const Locale('hi'));
    expect(
      find.text(
        '1 फ़ोटो शायद पास की फ़ोटो से ठीक से न मिले। कमरे में रहते हुए इसे '
        'फिर से ले सकते हैं, या जारी रखें।',
      ),
      findsOneWidget,
    );
    expect(find.text('जारी रखें'), findsOneWidget);
    expect(isMain(tester, 'guided-results-accept'), isTrue);
  });

  testWidgets('large text on a small screen scrolls the report and keeps '
      'the actions', (tester) async {
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final r = report({2: WeakReason.coverage, 6: WeakReason.residual});
    await tester.pumpWidget(
      localizedApp(
        locale: const Locale('hi'),
        home: GuidedResultsSheet(
          report: r,
          plan: plan,
          skippedTargets: const {9},
          reshootTargets: const [2, 6, 9],
          onReshoot: () {},
          onAccept: () {},
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('guided-results-reshoot')), findsOneWidget);
    expect(find.byKey(const Key('guided-results-accept')), findsOneWidget);
  });

  testWidgets('a skipped target with a coverage gap counts once, as '
      'skipped (review F22)', (tester) async {
    await pump(
      tester,
      {2: WeakReason.coverage, 5: WeakReason.coverage},
      skipped: [5],
    );
    expect(find.text('1 weak photo'), findsOneWidget);
    expect(find.text('1 photo was skipped'), findsOneWidget);
  });

  test('the plan has the targets that the cases use', () {
    expect(plan.targets.length, greaterThan(9));
    expect(plan, isA<GuidedPlan>());
  });
}
