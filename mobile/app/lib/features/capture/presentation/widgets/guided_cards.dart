import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../l10n/app_localizations.dart';

/// A card at the bottom of the camera view with a title, a body, an
/// optional picture and one action.
class GuidedCard extends StatelessWidget {
  const GuidedCard({
    super.key,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
    this.imagePath,
    this.note,
  });

  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  /// A stored preview to match (the re-anchor card).
  final String? imagePath;

  /// A live hint under the body (for example "Hold still…").
  final String? note;

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (path != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(path),
                        height: 140,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(height: 140),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(body, style: const TextStyle(fontSize: 15)),
                  if (note != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      note!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.accentDim,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton(onPressed: onAction, child: Text(actionLabel)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A full-screen message with up to two actions and a Back button.
class GuidedMessage extends StatelessWidget {
  const GuidedMessage({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondLabel,
    this.onSecond,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondLabel;
  final VoidCallback? onSecond;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Material(
      color: AppColors.background,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.inkDim, fontSize: 16),
                ),
                const SizedBox(height: 20),
                if (actionLabel != null)
                  FilledButton(onPressed: onAction, child: Text(actionLabel!)),
                if (secondLabel != null)
                  OutlinedButton(
                    onPressed: onSecond,
                    child: Text(secondLabel!),
                  ),
                TextButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(l.captureBack),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A black screen with a spinner and an optional line of text.
class GuidedBusy extends StatelessWidget {
  const GuidedBusy({super.key, this.text});

  final String? text;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (text != null) ...[
            const SizedBox(height: 16),
            Text(
              text!,
              style: const TextStyle(color: Colors.white70, fontSize: 15),
            ),
          ],
        ],
      ),
    ),
  );
}
