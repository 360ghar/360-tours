import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/upload/upload_queue.dart';
import '../../../../l10n/app_localizations.dart';

class WorldStatus extends ConsumerWidget {
  const WorldStatus({super.key, required this.job});
  final Map<String, dynamic> job;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final step = job['step'];
    final id = job['assetId'] as String;
    final queue = ref.read(uploadQueueProvider);
    final issue = job['lastError'];
    final review = step == 'worldReview';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(switch (step) {
          'worldReview' => l.cloudWorldCheckRooms,
          'worldConfirm' => l.cloudWorldConfirming,
          'worldBuild' || 'worldPoll' => l.cloudWorldBuilding,
          'worldParse' => l.cloudWorldParsing,
          'failed' when issue == 'PLAN_MODEL_CHANGED' => l.cloudWorldChanged,
          'failed' when issue == 'WORLD_INPUT_INCOMPLETE' =>
            l.cloudWorldIncomplete,
          'failed' => l.cloudWorldFailed,
          'waiting-auth' => l.cloudSignIn,
          'done' => l.cloudWorldReady,
          _ => l.cloudWorldPreparing,
        }),
        if (job['mode'] == 'map') Text(l.cloudWorldMapCredit),
        if (job['mode'] == 'floor_plan') Text(l.cloudWorldIllustrated),
        if (review) ...[
          const SizedBox(height: 14),
          CustomPaint(
            size: const Size(double.infinity, 240),
            painter: _Outline(job['polygons'] as List),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () async {
              try {
                await queue.approveRoomPlan(id, job['version'] as String);
              } on Object {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l.cloudWorldReviewAgain)),
                  );
                }
              }
            },
            child: Text(l.cloudWorldConfirmPlan),
          ),
        ] else if (step == 'failed' &&
            !const {
              'WORLD_BUILD_FAILED',
              'PLAN_MODEL_CHANGED',
              'WORLD_INPUT_INCOMPLETE',
            }.contains(issue))
          OutlinedButton(
            onPressed: () async {
              try {
                await queue.retry(id);
              } on Object {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(l.cloudActionFailed)));
                }
              }
            },
            child: Text(l.captureRetry),
          ),
      ],
    );
  }
}

class _Outline extends CustomPainter {
  _Outline(this.rooms);
  final List rooms;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (final room in rooms) {
      path.addPolygon([
        for (final p in room)
          Offset((p[0] as num).toDouble(), (p[1] as num).toDouble()),
      ], true);
    }
    final box = path.getBounds();
    if (box.isEmpty) return;
    final k = math.min(size.width / box.width, size.height / box.height) * .88;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(k);
    canvas.translate(-box.center.dx, -box.center.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 / k,
    );
  }

  @override
  bool shouldRepaint(_Outline oldDelegate) => oldDelegate.rooms != rooms;
}
