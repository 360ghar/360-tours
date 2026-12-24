import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:insta360_capture/insta360_capture.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/env.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../capture/presentation/widgets/arcore_check.dart';
import '../domain/locale_preference.dart';
import '../domain/processing_preference.dart';

/// Language names in their own script, so a user can find their language
/// whatever the current UI language is. Not in the ARB files on purpose.
const _languageEndonyms = {
  AppLanguage.english: 'English',
  AppLanguage.hindi: 'हिन्दी',
};

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final pref = ref.watch(processingPreferenceProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _SectionTitle(l.settingsLanguageSection),
          const _LanguageCard(),
          const SizedBox(height: 24),
          _SectionTitle(l.settingsProcessingSection),
          _Card(
            child: RadioGroup<ProcessingPreference>(
              groupValue: pref.value,
              onChanged: (v) async {
                if (v == null) return;
                try {
                  await ref.read(processingPreferenceProvider.notifier).set(v);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l.settingsProcessingSaveFailed)),
                    );
                  }
                }
              },
              child: Column(
                children: [
                  RadioListTile<ProcessingPreference>(
                    value: ProcessingPreference.deviceFirst,
                    title: Text(l.settingsProcessingDeviceFirst),
                    subtitle: Text(
                      l.settingsProcessingDeviceFirstHint,
                      style: const TextStyle(color: AppColors.inkDim),
                    ),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  RadioListTile<ProcessingPreference>(
                    value: ProcessingPreference.cloudFirst,
                    title: Text(l.settingsProcessingCloudFirst),
                    subtitle: Text(
                      l.settingsProcessingCloudFirstHint,
                      style: const TextStyle(color: AppColors.inkDim),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _SectionTitle(l.settingsCaptureHardwareSection),
          ListTile(
            tileColor: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            leading: const Icon(Icons.sensors, color: AppColors.ink),
            title: Text(l.settingsLidarTitle),
            subtitle: Text(
              l.settingsLidarSubtitle,
              style: const TextStyle(color: AppColors.inkDim),
            ),
            trailing: const Icon(Icons.chevron_right, color: AppColors.inkDim),
            onTap: () => context.push('/lidar'),
          ),
          const SizedBox(height: 10),
          const _Insta360Tile(),
          if (defaultTargetPlatform == TargetPlatform.android &&
              const String.fromEnvironment('ARCORE_ALLOWLIST').isNotEmpty)
            const ArCoreCheck(),
          if (kDebugMode || Env.captureLab) ...[
            const SizedBox(height: 10),
            ListTile(
              tileColor: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: const Icon(Icons.science_outlined, color: AppColors.ink),
              title: Text(l.settingsCaptureLabTitle),
              subtitle: Text(
                l.settingsCaptureLabSubtitle,
                style: const TextStyle(color: AppColors.inkDim),
              ),
              trailing: const Icon(
                Icons.chevron_right,
                color: AppColors.inkDim,
              ),
              onTap: () => context.push('/capture-lab'),
            ),
          ],
          // The router shows Settings only to a signed-in user; the check
          // keeps the entry away from any other path.
          if (ref.watch(authRepositoryProvider).currentUser != null) ...[
            const SizedBox(height: 24),
            _SectionTitle(l.settingsAccountSection),
            ListTile(
              key: const Key('settings-delete-account'),
              tileColor: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: const Icon(
                Icons.person_remove_outlined,
                color: AppColors.dangerStrong,
              ),
              title: Text(
                l.accountDeleteTitle,
                style: const TextStyle(color: AppColors.dangerStrong),
              ),
              subtitle: Text(
                l.accountDeleteSubtitle,
                style: const TextStyle(color: AppColors.inkDim),
              ),
              trailing: const Icon(
                Icons.chevron_right,
                color: AppColors.inkDim,
              ),
              onTap: () => context.push('/settings/delete-account'),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        text,
        style: const TextStyle(color: AppColors.inkDim, fontSize: 13),
      ),
    );
  }
}

/// Rounded surface for a group of list tiles. A [Material], not a decorated
/// box, so the tiles' ink splashes and selection colours stay visible.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// System default, English or Hindi. The choice persists before the UI
/// changes (`LocalePreferenceNotifier.set`); `ToursApp` watches it.
class _LanguageCard extends ConsumerWidget {
  const _LanguageCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final language = ref.watch(localePreferenceProvider);
    return _Card(
      child: RadioGroup<AppLanguage>(
        groupValue: language.value,
        onChanged: (v) async {
          if (v == null) return;
          try {
            await ref.read(localePreferenceProvider.notifier).set(v);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l.settingsLanguageSaveFailed)),
              );
            }
          }
        },
        child: Column(
          children: [
            for (final option in AppLanguage.values) ...[
              if (option != AppLanguage.values.first)
                const Divider(indent: 16, endIndent: 16),
              RadioListTile<AppLanguage>(
                key: Key('language-${option.wire}'),
                value: option,
                title: Text(
                  _languageEndonyms[option] ?? l.settingsLanguageSystem,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Insta360Tile extends StatelessWidget {
  const _Insta360Tile();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Insta360CameraInfo>>(
      // Real WiFi probe: reports a camera when the phone is on an
      // Insta360 hotspot; empty otherwise.
      future: _discover(),
      builder: (context, snap) {
        final l = AppLocalizations.of(context);
        final found = snap.data ?? const [];
        return ListTile(
          tileColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: const Icon(Icons.camera_outdoor, color: AppColors.ink),
          title: Text(l.settingsInsta360Title),
          subtitle: Text(
            snap.connectionState != ConnectionState.done
                ? l.settingsInsta360Searching
                : found.isEmpty
                ? l.settingsInsta360NoneFound
                : l.settingsInsta360Detected(found.first.name),
            style: const TextStyle(color: AppColors.inkDim),
          ),
        );
      },
    );
  }

  Future<List<Insta360CameraInfo>> _discover() async {
    try {
      return await Insta360Capture.discoverCameras();
    } on Insta360NotLinkedException {
      return const [];
    } catch (_) {
      return const [];
    }
  }
}
