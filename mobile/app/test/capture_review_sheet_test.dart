import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/theme/app_theme.dart';
import 'package:tours360/features/capture/presentation/widgets/capture_review_sheet.dart';
import 'package:tours360/features/capture/presentation/widgets/property_picker.dart';

import 'support/l10n_app.dart';

const _frames = ['/missing/0001.jpg', '/missing/0002.jpg', '/missing/0003.jpg'];
const _owned = [
  PropertySummaryDto(id: 42, title: 'Flat 42'),
  PropertySummaryDto(id: 7, title: 'Villa 7'),
];

/// One `onSave` call.
typedef _Saved = ({String name, int? propertyId});

void main() {
  late List<_Saved> saved;
  late int propertyLoads;

  setUp(() {
    saved = [];
    propertyLoads = 0;
  });

  Future<void> pumpSheet(
    WidgetTester tester, {
    FutureOr<List<PropertySummaryDto>> Function()? properties,
    Locale locale = const Locale('en'),
    int missing = 0,
    int lowQuality = 0,
    String? intoAssetId,
    int? initialPropertyId,
    VoidCallback? onRetakeMissing,
    Future<void> Function()? saveGate,
    Color? pageColor,
  }) async {
    await tester.pumpWidget(
      localizedApp(
        locale: locale,
        overrides: [
          myPropertiesProvider.overrideWith((ref) {
            propertyLoads++;
            return (properties ?? () => const <PropertySummaryDto>[])();
          }),
        ],
        home: Scaffold(
          backgroundColor: pageColor,
          body: CaptureReviewSheet(
            framePaths: _frames,
            missingCount: missing,
            lowQualityCount: lowQuality,
            intoAssetId: intoAssetId,
            initialPropertyId: initialPropertyId,
            onRetakeMissing: onRetakeMissing,
            onSave: (name, propertyId) async {
              saved.add((name: name, propertyId: propertyId));
              await saveGate?.call();
            },
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder saveButton() => find.byKey(const Key('capture-review-save'));

  bool saveEnabled(WidgetTester tester) =>
      tester.widget<FilledButton>(saveButton()).onPressed != null;

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(saveButton());
    await tester.pump();
  }

  testWidgets('the sheet paints its own light surface on the black capture '
      'page (review N13)', (tester) async {
    await pumpSheet(tester, pageColor: Colors.black);
    // The nearest surface behind the dark heading and the dark Save button.
    final surface = find
        .ancestor(of: saveButton(), matching: find.byType(Material))
        .first;
    expect(tester.widget<Material>(surface).color, AppColors.background);
    // It covers the whole page, so no black band shows.
    expect(tester.getRect(surface), tester.getRect(find.byType(Scaffold)));
  });

  group('text', () {
    testWidgets('English: counts, warnings and the retake action', (
      tester,
    ) async {
      var retakes = 0;
      await pumpSheet(
        tester,
        missing: 1,
        lowQuality: 2,
        onRetakeMissing: () => retakes++,
      );
      expect(find.text('3 shots captured'), findsOneWidget);
      expect(
        find.text('1 angle was skipped — the tour may have gaps.'),
        findsOneWidget,
      );
      expect(find.text('2 shots were low quality.'), findsOneWidget);
      await tester.tap(find.text('Retake missing angle'));
      expect(retakes, 1);
      expect(find.text('Save scan'), findsOneWidget);
    });

    testWidgets('English: all angles captured', (tester) async {
      await pumpSheet(tester);
      expect(
        find.text('All 3 angles captured — looks good to stitch.'),
        findsOneWidget,
      );
      expect(find.textContaining('skipped'), findsNothing);
    });

    testWidgets('Hindi: the sheet renders Hindi text', (tester) async {
      await pumpSheet(
        tester,
        locale: const Locale('hi'),
        missing: 2,
        onRetakeMissing: () {},
      );
      expect(find.text('3 फ़ोटो ली गईं'), findsOneWidget);
      expect(
        find.text('2 कोण छोड़े गए — टूर में खाली जगह रह सकती है।'),
        findsOneWidget,
      );
      expect(find.text('छूटे हुए कोण फिर से लें'), findsOneWidget);
      expect(find.text('स्कैन सेव करें'), findsOneWidget);
      expect(find.text('Save scan'), findsNothing);
    });
  });

  group('save', () {
    testWidgets('onSave gets the typed name and the picked property', (
      tester,
    ) async {
      await pumpSheet(tester, properties: () => _owned);
      await tester.enterText(find.byType(TextField), 'Kitchen');
      await tester.tap(find.byKey(const Key('property-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Villa 7').last);
      await tester.pumpAndSettle();

      await tapSave(tester);
      expect(saved, [(name: 'Kitchen', propertyId: 7)]);
    });

    testWidgets('a screen reader hears what the property dropdown sets', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpSheet(tester, properties: () => _owned);
      expect(
        tester.getSemantics(find.text('Unlinked')),
        isSemantics(label: 'Linked property\nUnlinked', hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('Save shows a saving state while onSave runs', (tester) async {
      final gate = Completer<void>();
      await pumpSheet(tester, saveGate: () => gate.future);
      await tapSave(tester);
      expect(find.text('Saving…'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      gate.complete();
      await tester.pump();
      expect(find.text('Save scan'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);
    });

    testWidgets('a room shows no picker, never loads properties, links none', (
      tester,
    ) async {
      final never = Completer<List<PropertySummaryDto>>();
      await pumpSheet(
        tester,
        intoAssetId: 'a1',
        initialPropertyId: 42,
        properties: () => never.future,
      );
      expect(find.byKey(const Key('property-picker')), findsNothing);
      expect(saveEnabled(tester), isTrue);
      expect(propertyLoads, 0);
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: null)]);
    });
  });

  group('property preselect', () {
    testWidgets('an id in the list stays selected', (tester) async {
      await pumpSheet(tester, initialPropertyId: 42, properties: () => _owned);
      await tester.pump();
      // The closed dropdown shows only its selected item.
      expect(find.text('Flat 42'), findsOneWidget);
      expect(find.text('Unlinked'), findsNothing);
      expect(
        find.text(
          'This property is not in your list. The tour stays unlinked.',
        ),
        findsNothing,
      );
      expect(saveEnabled(tester), isTrue);
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: 42)]);
    });

    testWidgets('a failed refresh after a good load links nothing '
        '(review F37)', (tester) async {
      var calls = 0;
      await pumpSheet(
        tester,
        initialPropertyId: 42,
        properties: () =>
            calls++ == 0 ? _owned : Future.error(StateError('offline')),
      );
      await tester.pump();
      expect(find.text('Flat 42'), findsOneWidget);
      // The list loads again and fails; Riverpod keeps the old list.
      ProviderScope.containerOf(tester.element(find.byType(CaptureReviewSheet)))
          .invalidate(myPropertiesProvider);
      await tester.pump();
      await tester.pump();
      expect(calls, 2);
      expect(
        find.text(
          'This property is not in your list. The tour stays unlinked.',
        ),
        findsOneWidget,
      );
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: null)]);
    });

    testWidgets('an id not in the list links nothing and shows the note', (
      tester,
    ) async {
      await pumpSheet(tester, initialPropertyId: 99, properties: () => _owned);
      await tester.pump();
      expect(
        find.text(
          'This property is not in your list. The tour stays unlinked.',
        ),
        findsOneWidget,
      );
      expect(find.text('Unlinked'), findsOneWidget);
      expect(find.text('Flat 42'), findsNothing);
      expect(saveEnabled(tester), isTrue);
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: null)]);
    });

    testWidgets('Hindi note for an id not in the list', (tester) async {
      await pumpSheet(
        tester,
        locale: const Locale('hi'),
        initialPropertyId: 99,
        properties: () => _owned,
      );
      await tester.pump();
      expect(
        find.text(
          'यह प्रॉपर्टी आपकी सूची में नहीं है। टूर किसी प्रॉपर्टी से नहीं जुड़ेगा।',
        ),
        findsOneWidget,
      );
    });

    testWidgets('loading with a preselected id disables Save until loaded', (
      tester,
    ) async {
      final load = Completer<List<PropertySummaryDto>>();
      await pumpSheet(
        tester,
        initialPropertyId: 42,
        properties: () => load.future,
      );
      expect(find.text('Loading properties…'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      await tester.tap(saveButton());
      expect(saved, isEmpty);

      load.complete(_owned);
      await tester.pump();
      await tester.pump();
      expect(saveEnabled(tester), isTrue);
      expect(find.text('Flat 42'), findsOneWidget);
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: 42)]);
    });

    testWidgets('loading without a preselected id keeps Save enabled', (
      tester,
    ) async {
      final load = Completer<List<PropertySummaryDto>>();
      await pumpSheet(tester, properties: () => load.future);
      expect(find.text('Loading properties…'), findsOneWidget);
      expect(saveEnabled(tester), isTrue);
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: null)]);
    });

    testWidgets('a load error links nothing and shows the note', (
      tester,
    ) async {
      await pumpSheet(
        tester,
        initialPropertyId: 42,
        properties: () => Future.error(StateError('offline')),
      );
      await tester.pump();
      expect(
        find.text('Could not load your properties. The tour stays unlinked.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'This property is not in your list. The tour stays unlinked.',
        ),
        findsOneWidget,
      );
      expect(saveEnabled(tester), isTrue);
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: null)]);
    });

    testWidgets(
      'a network-style load error (retried by Riverpod) does not hold Save',
      (tester) async {
        // getMyProperties fails with an Exception (Dio, ApiException).
        // Riverpod retries an Exception with back-off, and the provider is
        // "loading" again during each retry. Save must not wait for that.
        await pumpSheet(
          tester,
          initialPropertyId: 42,
          properties: () => Future.error(Exception('offline')),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 500));
          expect(saveEnabled(tester), isTrue, reason: 'after ${i + 1} ticks');
          expect(
            find.text(
              'This property is not in your list. The tour stays unlinked.',
            ),
            findsOneWidget,
          );
        }
        expect(propertyLoads, greaterThan(1), reason: 'Riverpod retried');
        await tapSave(tester);
        expect(saved, [(name: '', propertyId: null)]);
      },
    );

    testWidgets('a retry that loads the id selects it again', (tester) async {
      var calls = 0;
      await pumpSheet(
        tester,
        initialPropertyId: 42,
        properties: () =>
            calls++ == 0 ? Future.error(Exception('offline')) : _owned,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Flat 42'), findsOneWidget);
      expect(
        find.text(
          'This property is not in your list. The tour stays unlinked.',
        ),
        findsNothing,
      );
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: 42)]);
    });

    testWidgets('picking another property hides the note', (tester) async {
      await pumpSheet(tester, initialPropertyId: 99, properties: () => _owned);
      await tester.pump();
      await tester.tap(find.byKey(const Key('property-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Flat 42').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This property is not in your list. The tour stays unlinked.',
        ),
        findsNothing,
      );
      await tapSave(tester);
      expect(saved, [(name: '', propertyId: 42)]);
    });
  });
}
