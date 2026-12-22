// Smoke test: the app-level theme builds and renders.
// Full app boot needs Supabase env; behavior is covered by the unit tests
// in this folder.

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/theme/app_theme.dart';

void main() {
  testWidgets('light theme renders a scaffold', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: Text('360 Tours')),
    ));
    expect(find.text('360 Tours'), findsOneWidget);
  });
}
