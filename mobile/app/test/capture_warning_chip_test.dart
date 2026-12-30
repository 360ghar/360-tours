import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tours360/core/theme/app_theme.dart';
import 'package:tours360/features/capture/presentation/widgets/capture_review_sheet.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  for (final positive in [true, false]) {
    testWidgets('chip text meets AA on its fill, positive: $positive', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: CaptureWarningChip(
              icon: Icons.info_outline,
              text: 'message',
              positive: positive,
            ),
          ),
        ),
      );
      final box = tester.widget<Container>(
        find.descendant(
          of: find.byType(CaptureWarningChip),
          matching: find.byType(Container),
        ),
      );
      final fill = Color.alphaBlend(
        (box.decoration! as BoxDecoration).color!,
        AppColors.background,
      );
      final text = tester.widget<Text>(find.text('message')).style!.color!;
      expect(_contrast(text, fill), greaterThanOrEqualTo(4.5));
      final icon = tester.widget<Icon>(find.byType(Icon)).color!;
      expect(_contrast(icon, fill), greaterThanOrEqualTo(3));
    });
  }
}
