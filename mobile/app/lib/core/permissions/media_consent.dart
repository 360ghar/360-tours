import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// The first affirmative action is always local. A declined consent never
/// opens a camera, requests a device permission or starts an upload.
class MediaConsent extends StatelessWidget {
  const MediaConsent({
    super.key,
    required this.title,
    required this.paragraphs,
    required this.accept,
    required this.decline,
    this.acceptLabel,
    this.declineLabel,
    this.actionKey = 'capture-consent',
    this.destructive = false,
  });

  final String title;
  final List<String> paragraphs;
  final VoidCallback accept;
  final VoidCallback decline;
  final String? acceptLabel;
  final String? declineLabel;
  final String actionKey;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: text.headlineSmall),
                  for (final paragraph in paragraphs) ...[
                    const SizedBox(height: 16),
                    Text(paragraph, style: text.bodyLarge),
                  ],
                  const SizedBox(height: 28),
                  FilledButton(
                    key: Key(
                      destructive
                          ? 'capture-ownerless-remove'
                          : '$actionKey-accept',
                    ),
                    style: destructive
                        ? FilledButton.styleFrom(
                            backgroundColor: AppColors.dangerStrong,
                            foregroundColor: AppColors.surface,
                          )
                        : null,
                    onPressed: accept,
                    child: Text(acceptLabel ?? l.captureConsentAccept),
                  ),
                  TextButton(
                    key: Key(
                      destructive
                          ? 'capture-ownerless-keep'
                          : '$actionKey-decline',
                    ),
                    style: TextButton.styleFrom(foregroundColor: AppColors.ink),
                    onPressed: decline,
                    child: Text(declineLabel ?? l.permissionRationaleNotNow),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
