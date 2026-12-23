import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/providers.dart';
import '../../../../core/upload/upload_queue.dart';
import '../../../../l10n/app_localizations.dart';

class WorldStatus extends ConsumerWidget {
  const WorldStatus({super.key, required this.job});
  final Map<String, dynamic> job;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = job['step'];
    final id = job['assetId'] as String;
    final queue = ref.read(uploadQueueProvider);
    final issue = job['lastError'];
    final review = step == 'worldReview';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(switch (step) {
          'worldReview' =>
            'Check the room shapes and orientation before building.',
          'worldConfirm' => 'Confirming the reviewed floor…',
          'worldBuild' || 'worldPoll' => 'Building your model…',
          'worldParse' => 'Reading room measurements…',
          'failed' when issue == 'PLAN_MODEL_CHANGED' => 'The plan changed. Review the latest plan in the Tours web editor before building.',
          'failed' when issue == 'WORLD_INPUT_INCOMPLETE' =>
            'Import interrupted. Start a new import with the original file.',
          'failed' => 'Could not finish this model. Your draft stays private.',
          'waiting-auth' => 'Sign in again to continue.',
          'done' => AppLocalizations.of(context).cloudWorldReady,
          _ => 'Preparing private upload…',
        }),
        if (job['mode'] == 'map') const Text('© OpenStreetMap contributors'),
        if (job['mode'] == 'floor_plan')
          const Text('AI visualisation — artist’s impression'),
        if (review) ...[
          CustomPaint(
            size: const Size(double.infinity, 240),
            painter: _Outline(job['polygons'] as List),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await queue.approveRoomPlan(id, job['version'] as String);
              } on Object {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Review the current plan again.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Confirm plan and build'),
          ),
        ] else if (step == 'failed' &&
            !const {
              'WORLD_BUILD_FAILED',
              'PLAN_MODEL_CHANGED',
              'WORLD_INPUT_INCOMPLETE',
            }.contains(issue))
          OutlinedButton(
            onPressed: () => queue.retry(id),
            child: const Text('Retry'),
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
        ..color = const Color(0xff008888)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 / k,
    );
  }

  @override
  bool shouldRepaint(_Outline oldDelegate) => oldDelegate.rooms != rooms;
}
