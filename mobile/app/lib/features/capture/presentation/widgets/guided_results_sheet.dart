import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/guided_plan.dart';
import '../../domain/stitching/overlap_residual.dart';

/// The result of the on-device preview stitch (ExecPlan
/// `ws1-m1-1-capture-ux.md`, U1): the coverage map, the coverage percent,
/// the weak and skipped counts, and the choice to re-shoot the
/// [reshootCount] targets (weak and skipped) or to keep the result.
class GuidedResultsSheet extends StatelessWidget {
  const GuidedResultsSheet({
    super.key,
    required this.report,
    required this.plan,
    required this.skippedCount,
    required this.reshootTargets,
    required this.onReshoot,
    required this.onAccept,
  });

  final ResidualReport report;
  final GuidedPlan plan;

  /// Targets with no frame (skipped, or open at an early finish).
  final int skippedCount;

  /// Weak and skipped targets, ascending.
  final List<int> reshootTargets;
  final VoidCallback onReshoot;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final percent = (report.coverageFraction * 100).floor();
    final reshoot = reshootTargets.length;
    return Material(
      color: AppColors.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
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
                    painter: _CoverageMapPainter(report, [
                      for (final t in reshootTargets) plan.targets[t],
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l.guidedResultsCoverage(percent),
                style: const TextStyle(fontSize: 17),
              ),
              const SizedBox(height: 6),
              Text(
                l.guidedResultsWeak(report.weakTargets.length),
                style: const TextStyle(fontSize: 15, color: AppColors.inkDim),
              ),
              if (skippedCount > 0) ...[
                const SizedBox(height: 4),
                Text(
                  l.guidedResultsSkipped(skippedCount),
                  style: const TextStyle(fontSize: 15, color: AppColors.inkDim),
                ),
              ],
              if (report.weakTargets.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  l.guidedResultsHint,
                  style: const TextStyle(fontSize: 14, color: AppColors.inkDim),
                ),
              ],
              const Spacer(),
              if (reshoot > 0) ...[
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
              ] else
                FilledButton(
                  key: const Key('guided-results-accept'),
                  onPressed: onAccept,
                  child: Text(l.guidedResultsContinue),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The equirect coverage mask (holes in red) with a marker on each target
/// to re-shoot. Row 0 is the top; column 0 is longitude −180 (app yaw).
class _CoverageMapPainter extends CustomPainter {
  _CoverageMapPainter(this.report, this.marked);

  final ResidualReport report;
  final List<GuidedTarget> marked;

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
    final mark = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Colors.white;
    for (final t in marked) {
      final x = ((t.yawDeg + 180) % 360) / 360 * size.width;
      final y = (90 - t.pitchDeg) / 180 * size.height;
      canvas.drawCircle(Offset(x, y.clamp(6, size.height - 6)), 6, mark);
    }
  }

  @override
  bool shouldRepaint(_CoverageMapPainter old) =>
      !identical(old.report, report) || old.marked.length != marked.length;
}
