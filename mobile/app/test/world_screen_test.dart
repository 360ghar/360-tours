import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/features/assets/presentation/asset_providers.dart';
import 'package:tours360/features/worlds/presentation/world_screen.dart';

import 'support/l10n_app.dart';

void main() {
  for (final language in ['en', 'hi']) {
    testWidgets(
      'iOS distinguishes Files import from tracked recording ($language)',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(
            localizedApp(
              home: const WorldScreen(),
              locale: Locale(language),
              overrides: [activeOwnerIdProvider.overrideWith((ref) => 'owner')],
            ),
          );
          await tester.tap(find.byType(DropdownButton<String>));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Phone video').last);
          await tester.pumpAndSettle();
          final help = find.textContaining('MOV');
          expect(help, findsOneWidget);
          final text = tester.widget<Text>(help).data!;
          for (final term in [
            'MP4',
            'Files',
            'Photos',
            'ARKit',
            language == 'en' ? 'without' : 'बिना',
          ]) {
            expect(text, contains(term));
          }
          expect(find.byType(TextFormField), findsOneWidget);
          await tester.tap(find.byType(DropdownButton<String>));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Record an ARKit walkthrough').last);
          await tester.pumpAndSettle();
          expect(help, findsNothing);
          expect(find.byType(TextFormField), findsNothing);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Open camera'),
                )
                .onPressed,
            isNull,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets('changing owner clears consent and typed input before access', (
    tester,
  ) async {
    String? owner = 'owner-a';
    await tester.pumpWidget(
      localizedApp(
        home: const WorldScreen(),
        locale: const Locale('en'),
        overrides: [activeOwnerIdProvider.overrideWith((ref) => owner)],
      ),
    );
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(WorldScreen)),
      listen: false,
    );
    final action = find.widgetWithText(FilledButton, 'Choose file');
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    await tester.enterText(find.byType(TextFormField), '129');
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
    owner = 'owner-b';
    scope.invalidate(activeOwnerIdProvider);
    await tester.pumpAndSettle();
    expect(find.text('129'), findsNothing);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);
    owner = null;
    scope.invalidate(activeOwnerIdProvider);
    await tester.pumpAndSettle();
    expect(action, findsNothing);
  });

  testWidgets('a scan never opens for a different owner', (tester) async {
    await tester.pumpWidget(
      localizedApp(
        home: const WorldScreen(
          scan: (owner: 'owner-a', path: '/synthetic/room.json'),
        ),
        locale: const Locale('en'),
        overrides: [activeOwnerIdProvider.overrideWith((ref) => 'owner-b')],
      ),
    );
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Sign in as the owner.'), findsOneWidget);
  });
}
