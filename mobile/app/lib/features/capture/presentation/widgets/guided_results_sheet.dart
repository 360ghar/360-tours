import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/guided_plan.dart';
import '../../domain/stitching/overlap_residual.dart';

/// The targets of [reshootTargets] that only the overlap residual flags
/// ([WeakReason.residual]), ascending.
///
/// The residual can miss a photo that is 4° off and can flag a good photo
/// in a high-contrast room (TD-024), so these targets are advice. Skipped,
/// `coverage` and `isolated` targets are not in this list.
List<int> residualAdviceTargets(
  ResidualReport report,
  List<int> reshootTargets,
) => [
  for (final t in reshootTargets)
    if (report.weakReasons[t] == WeakReason.residual) t,
];

/// The result of the on-device preview stitch (ExecPlan
/// `ws1-m1-1-capture-ux.md`, U1 and review fix F4): the coverage map, the
/// coverage percent, the weak and skipped counts, and the choice to
/// re-shoot the [reshootTargets] or to keep the result.
///
/// Weak (`coverage`, `isolated`) and skipped targets make "Re-shoot" the
/// main action. When only the residual flags targets
/// ([residualAdviceTargets]), the text says they "may" not line up,
/// "Continue" is the main action and "Re-shoot" is optional.
class GuidedResultsSheet extends StatelessWidget {
  const GuidedResultsSheet({
    super.key,
    required this.report,
    required this.plan,
    required this.skippedTargets,
    required this.reshootTargets,
    required this.onReshoot,
    required this.onAccept,
  });

  final ResidualReport report;
  final GuidedPlan plan;

  /// Targets with no frame (skipped, or open at an early finish).
  final Set<int> skippedTargets;

  /// Weak and skipped targets, ascending.
  final List<int> reshootTargets;
  final VoidCallback onReshoot;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final percent = (report.coverageFraction * 100).floor();
    final reshoot = reshootTargets.length;
    final advice = residualAdviceTargets(report, reshootTargets);
    // Targets that need a re-shoot: weak for a gap or no overlap, or skipped.
    final needed = reshoot - advice.length;
    // A skipped target leaves a coverage gap: count it once, as skipped.
    final weak = report.weakReasons.entries
        .where(
          (e) =>
              e.value != WeakReason.residual &&
              !skippedTargets.contains(e.key),
        )
        .length;
    final skippedCount = skippedTargets.length;
    final adviceSet = advice.toSet();
    return Material(
      color: AppColors.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The report scrolls (large text, long Hindi lines); the
              // actions stay at the bottom.
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l.guidedResultsTitle,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 16),
                      AspectRatio(
                        aspectRatio: 2,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CustomPaint(
                            key: const Key('guided-coverage-map'),
                            painter: _CoverageMapPainter(
                              report,
                              needed: [
                                for (final t in reshootTargets)
                                  if (!adviceSet.contains(t)) plan.targets[t],
                              ],
                              advice: [for (final t in advice) plan.targets[t]],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l.guidedResultsCoverage(percent),
                        style: const TextStyle(fontSize: 17),
                      ),
                      // "No weak photos" only when there is no advice either.
                      if (weak > 0 || advice.isEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          l.guidedResultsWeak(weak),
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppColors.inkDim,
                          ),
                        ),
                      ],
                      if (skippedCount > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          l.guidedResultsSkipped(skippedCount),
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppColors.inkDim,
                          ),
                        ),
                      ],
                      if (weak > 0) ...[
                        const SizedBox(height: 10),
                        Text(
                          l.guidedResultsHint,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.inkDim,
                          ),
                        ),
                      ],
                      if (advice.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          l.guidedResultsAdvice(advice.length),
                          key: const Key('guided-results-advice'),
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.inkDim,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (needed > 0) ...[
                FilledButton(
                  key: const Key('guided-results-reshoot'),
                  onPressed: onReshoot,
                  child: Text(l.guidedResultsReshoot(reshoot)),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const Key('guided-results-accept'),
                  onPressed: onAccept,
                  child: Text(l.guidedResultsUseAnyway),
                ),
              ] else ...[
                FilledButton(
                  key: const Key('guided-results-accept'),
                  onPressed: onAccept,
                  child: Text(l.guidedResultsContinue),
                ),
                if (reshoot > 0) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const Key('guided-results-reshoot'),
                    onPressed: onReshoot,
                    child: Text(l.guidedResultsReshoot(reshoot)),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The equirect coverage mask (holes in red) with a marker on each target
/// to re-shoot: white for [needed], dim for [advice]. Row 0 is the top;
/// column 0 is longitude −180 (app yaw).
class _CoverageMapPainter extends CustomPainter {
  _CoverageMapPainter(
    this.report, {
    required this.needed,
    required this.advice,
  });

  final ResidualReport report;
  final List<GuidedTarget> needed;
  final List<GuidedTarget> advice;

  @override
  void paint(Canvas canvas, Size size) {
    final w = report.maskWidth, h = report.maskHeight;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.danger.withValues(alpha: 0.55),
    );
    if (w > 0 && h > 0) {
      final cw = size.width / w, ch = size.height / h;
      final covered = Paint()..color = AppColors.success;
      for (var y = 0; y < h; y++) {
        // One rectangle per covered run, so the map draws fast.
        var x = 0;
        while (x < w) {
          if (report.coverageMask[y * w + x] == 0) {
            x++;
            continue;
          }
          final start = x;
          while (x < w && report.coverageMask[y * w + x] != 0) {
            x++;
          }
          canvas.drawRect(
            Rect.fromLTWH(start * cw, y * ch, (x - start) * cw + 0.5, ch + 0.5),
            covered,
          );
        }
      }
    }
    void markAll(List<GuidedTarget> targets, Color color) {
      final mark = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = color;
      for (final t in targets) {
        final x = ((t.yawDeg + 180) % 360) / 360 * size.width;
        final y = (90 - t.pitchDeg) / 180 * size.height;
        canvas.drawCircle(Offset(x, y.clamp(6, size.height - 6)), 6, mark);
      }
    }

    markAll(advice, Colors.white.withValues(alpha: 0.5));
    markAll(needed, Colors.white);
  }

  @override
  bool shouldRepaint(_CoverageMapPainter old) =>
      !identical(old.report, report) ||
      old.needed.length != needed.length ||
      old.advice.length != advice.length;
}
