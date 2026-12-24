import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../l10n/app_localizations.dart';
import '../data/walkthrough.dart';

/// Recovery for a local recording that cannot support a tracked build.
/// Export is opt-in and only the video goes to the system share sheet.
class RecordingReview extends StatelessWidget {
  const RecordingReview({
    super.key,
    required this.walk,
    required this.owner,
    required this.current,
  });

  final Walkthrough walk;
  final String owner;
  final bool Function() current;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Column(
      children: [
        Text(strings.captureWalkLimited),
        OutlinedButton(
          onPressed: () async {
            final saved = walk.pending;
            if (!current() || saved == null || saved.owner != owner) return;
            final box = context.findRenderObject() as RenderBox;
            try {
              await SharePlus.instance.share(
                ShareParams(
                  files: [XFile(saved.file.path, mimeType: 'video/mp4')],
                  sharePositionOrigin:
                      box.localToGlobal(Offset.zero) & box.size,
                ),
              );
            } on Exception {
              if (context.mounted && current()) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(strings.captureWalkExportFailed)),
                );
              }
            }
          },
          child: Text(strings.captureWalkExport),
        ),
      ],
    );
  }
}
